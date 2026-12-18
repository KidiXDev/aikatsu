# Design

## Context

See proposal.md for motivation and specs/playback-source-fallback/spec.md for the behaviour.

Today:

- **Desktop player** (`desktop/qml/pages/PlayerPage.qml`). It takes `anime` and `episodes` as read-only bindings to its `AnimePage`. `start(i)` resets all per-episode state and asks `qualities`. `resolve(q)` asks `resolve`. `fail(err)` tries each untried quality before the first frame, or reconnects up to twice mid-episode, then sets `phase = "error"`. The slow hint (`root.slow`) is text only.
- **Mobile player** (`mobile/lib/pages/player.dart`). It mirrors this with `_start`, `_resolve`, `_fail` and `_retry`, reading `d.anime` and `d.episodes` from `AnimeData`. `_isLocal` marks downloaded files.
- **Core.** `sources::search_all` searches plugins in parallel with per-source timeouts and circuit breakers. `api::enrich(0, name, url)` resolves a source title to AniList (cached 3 days), with Jikan as a fallback. Manual links live in settings under `anilistLink:<url>`. `sources::episodes` returns a sorted list.
- **History keys.** `db::series_key` is `anilist:<id>` whenever the id is known, and `db::series_episodes` matches on series key *or* URL. Rows written from another source's URL therefore still belong to the same show.

## Goals / Non-Goals

**Goals:**
- One core call does the whole lookup, so desktop and Android behave the same and the matching logic is unit-testable.
- The player's existing retry, quality and resume logic is reused. Fallback is just "the same flow, on another series".
- Bounded time. A lookup must not keep the loading screen up for minutes.

**Non-Goals:**
- Prefetching or ranking alternate sources before a failure.
- Remembering a fallback across player sessions, or changing the show page's source.
- Plugin API changes. Plugins keep their current `search`, `episodes` and `stream` contract.

## Decisions

### 1. The core finds the candidate; the UI plays it

New async call `fallback`:

```
args:    { anilistId, source, episode, first, skip: [source ids], sameNumbers: bool }
returns: { anime: { name, url, image, source }, episodes: [...], index }
error:   "No other source has episode N"
```

- `source` is the failed source.
- `skip` lists the sources already tried for this episode; the core adds `source` to it.
- `first` is the failed list's first episode number, used for offset numbering.
- `sameNumbers` is set during watch together.

It returns **one** candidate. If that one also fails to play, the UI calls again with it added to `skip`.

*Alternatives:* (a) Orchestrate in each UI with the existing `search`, `enrich` and `episodes` calls. That duplicates the matching in QML and Dart, takes many round trips, and `search` streams results as push events, which is awkward to await. (b) Return every candidate ranked. That does verification and episode-list work for sources that are never needed.

### 2. Candidate search reuses `search_all`

```
eligible = enabled_sources() - skip - failed source
query    = romaji || english            (romaji searches better: bd31df6)
search_all(query, eligible, collect)    (parallel, 12s/source, breakers respected)
for each source, in enabled order:
    for its top 3 results:
        id = anilistLink:<url> setting, else enrich(0, name, url)
        if same AniList id:
            eps = episodes(source, url)        (bounded, see 5)
            if map_episode(...) -> index: return
retry with the english title if it differs and nothing matched
```

Using `search_all` gets the timeouts and circuit breakers ("skip sources whose search is paused") for free. Results are verified in enabled-source order, so the outcome is predictable and matches the user's source ordering.

*Alternative:* return the first source to verify in a race. That's faster on average but nondeterministic, and every source's `enrich` and `episodes` run even after a winner is found.

### 3. Match on AniList id

Matching on id rather than title keeps season 1 and season 2 apart: `meta::variations` tries the full title, including "Season 2", before shortening it. The playing show and the candidate must both have the same AniList id. The manual `anilistLink:` setting is checked first, as the `enrich` handler already does.

### 4. Cache the found series per show and source

`db::cached("fallback:<anilistId>:<source>", 7 days)` stores the matched `{name, url, image}`. The next failure for this show skips search and verification. Only successes are cached (`db::cached` stores `Ok` values only), so a source that adds the show later is still found. The episode list is not cached here; `sources::episodes` already shares the page cache.

### 5. Episode mapping is a pure function

`map_episode(want, first_failed, alt: &[Episode], same_numbers) -> Option<usize>`:

- offset = `first_failed - alt[0].num`
- target = `want - offset`
- returns the index of `target` in `alt`, or `None`
- when `same_numbers` is set and offset is not 0, returns `None`

This gives the spec's 13–24 vs 1–12 case. Equal first numbers degrade to "same number". Unit tests cover equal, offset, missing and party cases.

Time bound: the whole `fallback` call runs under a 45s deadline, and each candidate's `episodes` call is capped at 20s instead of the 60s resolve timeout. When the deadline hits, the call returns the "No other source" error.

*Alternative:* always use the same number. That's simpler, but it plays the wrong episode, or none, for sources that number a later season on from the first, which `releases.rs` already notes is common.

### 6. The player gets a per-session show override

Desktop: add `property var fallback: null` (`{ anime, episodes }`). Change the bindings to `anime: fallback?.anime ?? page.anime` and `episodes: fallback?.episodes ?? page.episodes`. Everything downstream (`save`, `keysFor`, `sourceName`, warm-up `qualities`, next/previous) then follows the override automatically. `page.seriesKey` and `meta` stay the page's: same AniList entry, same history key.

Add `property var triedSources: []`. `start(i)` resets it, but a fallback-initiated start keeps it and the resume position. Implement this by splitting `start(i)` into a reset part and a "begin lookup" part, or by giving it a `keep` argument. Either keeps `start()`'s existing callers unchanged.

The flow in `fail()`:

```
next quality / reconnect available? --yes--> resolve(next)        (unchanged)
          | no
          v
canFallback? (AniList id, streamed show) --no--> error card
          | yes
          v
status "Episode N isn't working on X, looking on other sources..."
call fallback {..., skip: triedSources}
   ok   --> fallback = {anime, episodes}; triedSources += source
            startAt = started ? lastPos : -1; begin lookup at index
            status "Playing episode N from Y..."
   err  --> error card: original errorText + "Tried X, Y."
```

The slow hint becomes a `TextButton` ("Try another source") that runs `Api.forget(request)` and then the fallback branch.

Mobile ports the same thing: `Map? _fallback`, getters `_anime` and `_episodes` that replace direct `d.anime` and `d.episodes` reads in the player, and `_triedSources`. `_isLocal` blocks fallback. `AnimeData` is not touched, so the show page keeps its source.

*Alternative:* write the fallback series into `AnimeData` or the `AnimePage`. That leaks into the show page, which the spec forbids.

### 7. No setting

Fallback runs only where the user would otherwise get an error card, so nobody has a reason to turn it off. Leaving out the setting keeps `SETTING_DEFAULTS`, Settings UI and docs smaller. It can be added later without changing the call.

### 8. Preserve episode numbering in history

Keep the original episode number and episode key for progress. Record the working source and URLs alongside the offset from the source's episode number to the history number, and the first episode in the history numbering. When switching again, add the new numbering difference to the previous offset. Use the raw source number for playback and party messages.

Continue watching still chooses an episode in history numbering. Translate it to the latest working source's numbering before opening the player. Project saved progress to the episode numbers on the page's selected source so either source can show the same watched state. Existing rows use their saved number directly. New fields travel with the existing synced progress record, with no sync server change.

## Risks / Trade-offs

- **[Lookup latency]** Search (≤15s), verification and an episode list can add up to tens of seconds before the error card. → The 45s deadline, cached matches, and status text, so the wait is visible. The slow-hint button lets impatient users start sooner.
- **[AniList rate limits]** Each candidate's `enrich` may hit AniList. → At most 3 candidates per source, `enrich`'s 3-day cache keyed by cleaned title, and the per-show match cache.
- **[Wrong episode from offset]** A source missing its first episode shifts the offset by one. → It affects only sources with an incomplete start. The status names the source and episode played, and the episodes drawer lets the user pick another. Accepted.
- **[Different release on the new source]** Subtitles or encode may differ (another fansub, a different cut), so a mid-episode resume can land a few seconds off. → Accepted. The user can seek.
- **[History shows the fallback source]** Continue watching opens the fallback source afterwards. → Intended by the spec, since that source worked. The show page opened from search still uses whichever source the user picks.
- **[Watch together offset]** Offset sources are refused during a party, so a party member may get the error card where a solo viewer wouldn't. → Correct sync matters more than coverage there.

## Migration Plan

Add progress columns with defaults compatible with existing rows and sync records. It ships with the next release. To disable fallback, revert the UI branch in `fail()`. Keep reading the progress columns for history already saved after a switch.
