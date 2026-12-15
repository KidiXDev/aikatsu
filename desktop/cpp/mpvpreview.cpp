#include "mpvpreview.h"

#include <QtCore/QThreadPool>
#include <QtGui/QPainter>
#include <cstring>
#include <utility>

namespace {

constexpr uint64_t CaptureReply = 1;

QImage previewImage(const mpv_node &result) {
    if (result.format != MPV_FORMAT_NODE_MAP) return {};
    const auto &map = *result.u.list;
    int64_t width = 0, height = 0, stride = 0;
    const mpv_byte_array *pixels = nullptr;
    for (int i = 0; i < map.num; ++i) {
        const auto &value = map.values[i];
        const auto *key = map.keys[i];
        if (value.format == MPV_FORMAT_INT64) {
            if (std::strcmp(key, "w") == 0) width = value.u.int64;
            else if (std::strcmp(key, "h") == 0) height = value.u.int64;
            else if (std::strcmp(key, "stride") == 0) stride = value.u.int64;
        } else if (value.format == MPV_FORMAT_BYTE_ARRAY && std::strcmp(key, "data") == 0) {
            pixels = value.u.ba;
        }
    }
    if (!pixels || !pixels->data || width <= 0 || width > 1024 || height <= 0 || height > 1024) return {};
    const auto rowBytes = static_cast<size_t>(width) * 4;
    if (stride < width * 4 || pixels->size < rowBytes ||
        (height > 1 && static_cast<uint64_t>(stride) > (pixels->size - rowBytes) / (height - 1))) return {};

    QImage image(static_cast<int>(width), static_cast<int>(height), QImage::Format_RGB32);
    if (image.isNull()) return {};
    const auto *data = static_cast<const uchar *>(pixels->data);
    for (int y = 0; y < image.height(); ++y) {
        const auto *src = data + y * stride;
        auto *dst = reinterpret_cast<QRgb *>(image.scanLine(y));
        for (int x = 0; x < image.width(); ++x, src += 4) {
            dst[x] = qRgb(src[2], src[1], src[0]);
        }
    }
    return image;
}

} // namespace

MpvPreview::MpvPreview(QQuickItem *parent) : QQuickPaintedItem(parent) {
    connect(this, &MpvPreview::wakeup, this, &MpvPreview::drainEvents, Qt::QueuedConnection);
}

MpvPreview::~MpvPreview() { closeDecoder(); }

void MpvPreview::paint(QPainter *painter) {
    if (m_frame.isNull()) return;
    const auto size = QSizeF(m_frame.size()).scaled(boundingRect().size(), Qt::KeepAspectRatio);
    const QRectF target((width() - size.width()) / 2, (height() - size.height()) / 2, size.width(), size.height());
    painter->setRenderHint(QPainter::SmoothPixmapTransform);
    painter->drawImage(target, m_frame);
}

void MpvPreview::requestFrame(const QString &url, const QString &referer, bool hls, int second) {
    if (m_url != url) {
        clear();
        m_url = url;
    }
    if (m_decoder) {
        m_requestedSecond = second;
        seekIfNeeded();
        return;
    }
    // Give a transient failure one retry at the same position, with a delay between connections.
    using Clock = std::chrono::steady_clock;
    if (m_retryAfter != Clock::time_point{}) {
        if (Clock::now() < m_retryAfter || (second == m_captureSecond && m_retried)) return;
        m_retried = second == m_captureSecond;
    }

    m_requestedSecond = m_captureSecond = second;
    m_decoder = mpv_create();
    if (!m_decoder) {
        failDecoder();
        return;
    }
    auto *decoder = m_decoder;
    mpv_set_option_string(decoder, "vo", "null");
    mpv_set_option_string(decoder, "idle", "yes");
    mpv_set_option_string(decoder, "pause", "yes");
    mpv_set_option_string(decoder, "keep-open", "yes");
    mpv_set_option_string(decoder, "audio", "no");
    mpv_set_option_string(decoder, "sub", "no");
    mpv_set_option_string(decoder, "load-scripts", "no");
    mpv_set_option_string(decoder, "osd-level", "0");
    mpv_set_option_string(decoder, "demuxer-max-bytes", "8MiB");
    mpv_set_option_string(decoder, "demuxer-max-back-bytes", "4MiB");
    mpv_set_option_string(decoder, "demuxer-readahead-secs", "1");
    mpv_set_option_string(decoder, "network-timeout", "5");
    mpv_set_option_string(decoder, "vf", "lavfi=[scale=240:136:force_original_aspect_ratio=decrease:force_divisible_by=2]");
    const auto time = QByteArray::number(second);
    mpv_set_option_string(decoder, "start", time.constData());
    if (!referer.isEmpty()) mpv_set_option_string(decoder, "referrer", referer.toUtf8().constData());
    if (hls) mpv_set_option_string(decoder, "demuxer-lavf-o", "allowed_extensions=ALL");
    if (mpv_initialize(decoder) < 0) {
        failDecoder();
        return;
    }

    m_stage = Stage::Seeking;
    mpv_set_wakeup_callback(decoder, [](void *ctx) { emit static_cast<MpvPreview *>(ctx)->wakeup(); }, this);
    const auto path = url.toUtf8();
    const char *args[]{"loadfile", path.constData(), nullptr};
    if (mpv_command_async(decoder, 0, args) < 0) failDecoder();
}

void MpvPreview::seekIfNeeded() {
    if (!m_decoder || m_stage != Stage::Idle || m_requestedSecond == m_frameSecond) return;
    m_captureSecond = m_requestedSecond;
    m_stage = Stage::Seeking;
    const auto time = QByteArray::number(m_captureSecond);
    const char *args[]{"seek", time.constData(), "absolute+exact", nullptr};
    if (mpv_command_async(m_decoder, 0, args) < 0) failDecoder();
}

void MpvPreview::capture() {
    m_stage = Stage::Capturing;
    const char *args[]{"screenshot-raw", "video", nullptr};
    if (mpv_command_async(m_decoder, CaptureReply, args) < 0) failDecoder();
}

void MpvPreview::drainEvents() {
    while (m_decoder) {
        const auto *event = mpv_wait_event(m_decoder, 0);
        switch (event->event_id) {
        case MPV_EVENT_NONE:
            return;
        case MPV_EVENT_END_FILE:
        case MPV_EVENT_SHUTDOWN:
            failDecoder();
            return;
        case MPV_EVENT_PLAYBACK_RESTART:
            if (m_stage == Stage::Seeking) capture();
            break;
        case MPV_EVENT_COMMAND_REPLY:
            if (event->error < 0) {
                failDecoder();
            } else if (event->reply_userdata == CaptureReply) {
                const auto *reply = static_cast<const mpv_event_command *>(event->data);
                auto frame = reply ? previewImage(reply->result) : QImage{};
                if (frame.isNull()) {
                    failDecoder();
                } else {
                    m_stage = Stage::Idle;
                    m_retried = false;
                    setFrame(std::move(frame), m_captureSecond);
                    seekIfNeeded();
                }
            }
            break;
        default:
            break;
        }
    }
}

void MpvPreview::setFrame(QImage frame, int second) {
    if (m_frameSecond == second) return;
    m_frame = std::move(frame);
    m_frameSecond = second;
    update();
    emit frameSecondChanged();
}

void MpvPreview::failDecoder() {
    m_retryAfter = std::chrono::steady_clock::now() + std::chrono::seconds(1);
    closeDecoder();
    setFrame({}, -1);
}

void MpvPreview::closeDecoder() {
    if (auto *decoder = std::exchange(m_decoder, nullptr)) {
        mpv_set_wakeup_callback(decoder, nullptr, nullptr);
        // Interrupting network reads can take time. Let the player UI keep running.
        QThreadPool::globalInstance()->start([decoder] { mpv_terminate_destroy(decoder); });
    }
}

void MpvPreview::clear() {
    m_url.clear();
    m_retryAfter = {};
    m_retried = false;
    closeDecoder();
    setFrame({}, -1);
}
