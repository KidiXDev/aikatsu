# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

## Users

Anime viewers watching shows with Indonesian subtitles across desktop (Linux, Windows, macOS) and Android, including users who maintain local video folders or watch together with friends. Their core jobs are picking up where they left off, searching multiple streaming sources at once, tracking progress with AniList or MyAnimeList, watching with reliable playback and upscaling, and downloading episodes for offline viewing.

## Product Purpose

Aikatsu is a cross-platform, ad-free anime streaming and local-library app powered by one shared Rust core (`aikatsu-core`) with native UIs on desktop (Qt Quick via cxx-qt) and Android (Flutter via flutter_rust_bridge). It exists to deliver fast, native anime discovery, playback, tracking, and offline viewing without browser clutter or third-party ads. Success means a user can find an episode, play or download it cleanly, and keep progress consistent across devices with zero friction.

## Positioning

True desktop and Android parity from a single shared Rust core — pairing native libmpv playback, optional Anime4K GPU upscaling, and synced watch progress/settings across Linux, Windows, macOS, and Android in one cohesive product.

## Operating Context

- **Discovery & search:** AniList-powered Home shelves (airing today, up next, trending, coming soon), weekly airing calendar, and parallel multi-source search querying enabled plugins at once (preferring romaji titles for source queries).
- **Playback:** Native `libmpv` playback (`MpvItem` on desktop, `media_kit` on Android) with remembered position, quality preference, audio/subtitle track switching, playback speed, manual/auto intro & outro skip, Anime4K shader presets, desktop keyboard shortcuts, Picture-in-Picture, and optional Discord Rich Presence.
- **Library & offline use:** Watchlist and watch history stored locally in SQLite (`progress.db`), local video folders matched to AniList metadata, LAN folder sharing, and single/range/series downloads saved with Plex/Jellyfin-compatible filenames (using `ffmpeg` for HLS remuxing).
- **Multi-device & social:** Optional cloud sync (`aikatsu-sync`, official or self-hosted via Docker) and real-time Watch Together parties via deep links (`aikatsu://party?...` or server URLs).
- **Documentation:** User and plugin-developer guides live in `docs/` (VitePress).

## Capabilities and Constraints

- **External plugin sources only:** Site scrapers are Rhai scripts loaded from external plugin repositories (Kyoko is the official repo); the sole built-in source is `local` (user video folders). Aikatsu does not host, upload, or bundle streaming sites in core.
- **Offline-first, optional self-hostable sync:** No account is required to use Aikatsu. Cloud sync and Watch Together work with either the configured default server or any self-hosted `aikatsu-sync` instance; local changes queue in `sync_dirty` with newest-change-wins resolution.
- **Shared core contract:** Both UIs talk to `aikatsu-core` exclusively through `init`, `api::call` (async JSON), `api::get` (sync JSON), and `push(kind, json)` events. Cross-platform features start in `core/src/api.rs`.
- **Distribution constraints:** Desktop auto-updates match GitHub release asset suffixes; Android release APKs must use `--split-per-abi` so each ABI bundles only its matching native libraries. Licensed under GPL-3.0.
- **Undecided:** UI localization beyond English interface copy (Indonesian subtitles are content from sources, not UI i18n) is not established as a requirement.

## Brand Commitments

- **Name:** Aikatsu (independent open-source project with no official connection to or endorsement from any other company, organization, or media franchise).
- **Mark:** 5-petal sakura blossom emblem (`desktop/assets/icon.svg`, `desktop/assets/sakura.svg`).
- **Voice & copy:** Short, direct UI text paired with warm kaomoji faces for empty and error states.
- **Visual authority:** Palettes, typography, shapes, elevation, and motion live in `DESIGN.md` rather than this file.

## Evidence on Hand

- **Product & architecture docs:** `README.md`, `CLAUDE.md`, `DESIGN.md`, and `docs/guide/*.md`.
- **Brand assets:** `desktop/assets/icon.svg`, `desktop/assets/sakura.svg`, `docs/public/icon.svg`, and bundled fonts in `desktop/assets/fonts/` (`GoogleSansFlex.ttf`, `MaterialSymbolsRounded.ttf`).
- **Official plugin repo:** Kyoko (`https://github.com/KidiXDev/kyoko`).
- **Absences (do not fabricate):** No published user testimonials, telemetry/adoption numbers, performance benchmarks, commercial pricing, or third-party endorsements exist in the repository.

## Product Principles

1. **One core, native everywhere:** Keep business logic, storage, networking, and plugin execution in `aikatsu-core`, while letting desktop (Qt Quick) and Android (Flutter) feel native to their own platform idioms.
2. **Offline-first and user-owned:** Every core workflow—local folders, watch history, downloads, and playback—works without an account; cloud sync and Watch Together remain optional and self-hostable.
3. **Clean separation from content sources:** Keep scrapers strictly in external Rhai plugin repositories with explicit user consent for plugin updates and third-party repos.
4. **Fast, focused viewing:** Favor low-latency native playback, concise UI copy, and direct access to episodes over clutter, ads, or unnecessary chrome.
