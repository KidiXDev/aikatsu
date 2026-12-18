# Tasks

## 1. Core lookup

- [x] 1.1 Add `map_episode(want, first_failed, alt, same_numbers)` in `core/src/sources.rs` (design §5) with unit tests for equal numbering, 13–24 vs 1–12 offset, an episode not yet listed, and `same_numbers` refusing an offset; verify with `cargo test -p aikatsu-core --lib map_episode`
- [x] 1.2 Add the candidate match check (manual `anilistLink:` setting first, then `enrich`; require the same known AniList id) as a function that takes the resolved ids, so it can be tested without network; verify with unit tests for the link override, the season-2-vs-season-1 mismatch and a candidate with no AniList id
- [x] 1.3 Add the `fallback` call in `core/src/api.rs` (design §1, §2, §4): eligible sources = enabled minus `skip` and the failed source; `search_all` with romaji, then english; top 3 results per source verified in enabled order; `episodes` capped at 20s; whole call under a 45s deadline; matched series cached as `fallback:<anilistId>:<source>` for 7 days; error "No other source has episode N". Return `{anime, episodes, index}`. Verify with `cargo test -p aikatsu-core --lib` and `cargo clippy --workspace --all-targets`
- [x] 1.4 Add an ignored live test `live_fallback` (pattern of `meta.rs` live tests) that runs `fallback` for a show from `LIVE_Q` with its first source skipped; verify with `LIVE_Q=<title> cargo test -p aikatsu-core live_fallback -- --ignored --nocapture` returning a series from another source

## 2. Desktop player

- [x] 2.1 In `desktop/qml/pages/PlayerPage.qml` add the `fallback` override and `triedSources` (design §6); bind `anime` and `episodes` through the override; make `start()` able to keep `triedSources` and the resume position for a fallback start; verify `cargo build` succeeds and normal playback from the show page is unchanged (`--search <q> --open --play`, headless screenshot)
- [x] 2.2 Route `fail()` to the fallback lookup once qualities or reconnects run out, only when the show has an AniList id and the source isn't `local`; show the lookup and switch status text naming the sources; on error, show the error card listing the sources tried; verify with a test plugin repo whose `stream()` always throws, installed alongside a working source: playback continues on the working source and the status names it
- [x] 2.3 Turn the slow-source hint into a **Try another source** button that drops the pending request and starts the lookup; verify the button appears only while `root.slow` before the first frame and starts the lookup (test plugin with a slow `stream()`)
- [x] 2.4 During watch together pass `sameNumbers: true` and don't republish the party's show after a fallback; verify by joining a party on the desktop with the failing test plugin: the member falls back and keeps following the party's episode and position
- [x] 2.5 Update `docs/guide/player.md` (line 11 quality/fallback paragraph, plus the slow-source button), `docs/guide/troubleshooting.md` (step 4) and `docs/guide/getting-started.md` (line 63) to describe automatic fallback; verify with `cd docs && npm run build` (no dead links)

## 3. Android player

- [x] 3.1 In `mobile/lib/pages/player.dart` add `_fallback`, `_triedSources` and `_anime`/`_episodes` getters, replacing direct `d.anime` and `d.episodes` reads in the player; keep the show page's source and episode list intact; verify `cd mobile && flutter analyze` is clean and `flutter test` passes
- [x] 3.2 Port the `_fail()` fallback branch, status text and error-card wording from desktop, skipping fallback when `_isLocal` or the show has no AniList id; pass `sameNumbers` during watch together; verify `flutter analyze` and test on the Android emulator with the failing test plugin installed
- [x] 3.3 Port the **Try another source** action on the slow loading screen; verify it shows only while slow before the first frame, then check the guide pages from 2.5 match the Android wording

## 4. Offset numbering in history

- [x] 4.1 Preserve the history episode number and key when either player switches to an offset source. Store the source numbering offset and first history episode with progress, preserve source and episode URLs, and cover migration and older sync records with core tests.
- [x] 4.2 Map history progress to the selected source's episode numbers on both show pages. Translate Continue watching to the working source's episode number, including when resuming after closing the player. Verify the 13–24 vs 1–12 case for both unfinished and watched episodes.

## 5. Integration check

- [x] 5.1 Run `cargo test -p aikatsu-core --lib`, `cargo clippy --workspace --all-targets`, `cargo check -p aikatsu -p aikatsu_mobile` and `cd mobile && flutter analyze && flutter test`; all pass
- [x] 5.2 With a failing source on desktop, finish an episode on the fallback source and confirm the show's history marks it watched under the same show, and that Continue watching reopens the fallback source while the show page from search still lists the original source. Repeat with different source numbering.

## Workflow follow-up

- Archive the change after review and release.
