# Proposal

## Why

When a source can't play an episode, the player tries the source's other qualities and then stops on an error card that tells the user to "choose another source". To do that, the user has to leave the player, search again, pick the same show on another site, find the episode and seek back. Most shows are carried by several installed sources, and the core already knows each show's AniList id. That is enough to find the same episode elsewhere and keep playing without the user doing anything.

## What Changes

- When every quality of an episode fails before the first frame, or reconnects run out mid-episode, the player looks for the same episode on the other enabled sources. If it finds one, it plays from there, at the same position when the episode had already started.
- A candidate counts as the same show only when it resolves to the same AniList entry. A user's manual AniList link for that source page is respected.
- After a switch, the player stays on the new source for the rest of the session, so the next episode doesn't fail again on the old one. The show page and its chosen source stay as they were.
- The loading screen's "is slow" hint becomes a **Try another source** button that starts the same lookup on demand.
- The error card names the sources tried when every source fails.
- Applies to desktop (Qt Quick) and Android (Flutter). User docs that say "choose another source" are updated.
- Not included: a setting to turn fallback off, ranking sources by quality or speed, and fallback for shows without an AniList id, local folders, LAN-shared folders or downloaded files.

## Capabilities

### New Capabilities

- `playback-source-fallback`: finding the episode being played on another enabled source when its own source fails, and continuing playback there.

### Modified Capabilities

None. The project has no specs yet.

## Impact

- **Core** (`core/src/api.rs`, `core/src/sources.rs`): a new `fallback` call that searches the other enabled sources, checks each candidate's AniList id and returns the matching series, its episode list and the episode to play. Matches are cached per show and source. Search circuit breakers are respected.
- **Desktop** (`desktop/qml/pages/PlayerPage.qml`): the player's show and episode list can be switched from inside the player. `fail()` turns to fallback once qualities and reconnects are used up. New status text, the slow-hint button, and error-card wording.
- **Mobile** (`mobile/lib/pages/player.dart`): the same flow, ported.
- **History**: progress continues under the same `anilist:<id>` series key and original episode number. Rows saved after a switch record the new source, URLs, and numbering difference so **Continue watching** reopens the same episode on the working source.
- **Watch together**: fallback is per device. The party's shared show isn't republished. Members stay in step by episode number and position.
- **Docs**: `docs/guide/player.md`, `docs/guide/troubleshooting.md`, `docs/guide/getting-started.md`.
- Progress rows gain numbering fields. There are no new dependencies, settings or sync server changes.
