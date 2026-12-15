#ifndef AIKATSU_MPVPREVIEW_H
#define AIKATSU_MPVPREVIEW_H

#include <QtGui/QImage>
#include <QtQml/qqmlregistration.h>
#include <QtQuick/QQuickPaintedItem>
#include <chrono>
#include <mpv/client.h>

class MpvPreview : public QQuickPaintedItem {
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(int frameSecond READ frameSecond NOTIFY frameSecondChanged)

public:
    explicit MpvPreview(QQuickItem *parent = nullptr);
    ~MpvPreview() override;
    void paint(QPainter *painter) override;
    int frameSecond() const { return m_frameSecond; }

    Q_INVOKABLE void requestFrame(const QString &url, const QString &referer, bool hls, int second);
    Q_INVOKABLE void clear();

signals:
    void frameSecondChanged();
    void wakeup();

private:
    enum class Stage { Idle, Seeking, Capturing };

    void drainEvents();
    void seekIfNeeded();
    void capture();
    void failDecoder();
    void closeDecoder();
    void setFrame(QImage frame, int second);

    mpv_handle *m_decoder = nullptr;
    QString m_url;
    Stage m_stage = Stage::Idle;
    int m_requestedSecond = 0;
    int m_captureSecond = 0;
    int m_frameSecond = -1;
    std::chrono::steady_clock::time_point m_retryAfter;
    bool m_retried = false;
    QImage m_frame;
};

#endif
