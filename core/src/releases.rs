//! New episodes on the sources of shows being watched, for "Episode 8 is on
//! Otakudesu" alerts. Once AniList says an episode aired, its show's source is
//! checked every half hour until it lists something new; otherwise twice a day.
//! Most runs make no requests at all.

use crate::db::{self, SourceState};
use crate::{api, meta, sources};
use anyhow::Result;
use futures_util::{StreamExt, stream};
use serde_json::{Value, json};

pub const SETTING: &str = "releaseAlerts";

const RETRY: i64 = 30 * 60;
const IDLE: i64 = 12 * 3600;
/// Some episodes never reach a source; after this it is only checked like any other show.
const GIVE_UP: i64 = 3 * 86400;

/// The last episode AniList says has aired: one in the cached schedule that is
/// already past, else the one before the next.
fn aired(airing: &[meta::Upcoming], anilist_id: i64, now: i64) -> Option<i64> {
    let show = || airing.iter().filter(|a| a.anilist_id == anilist_id);
    show().filter(|a| a.airing_at <= now).map(|a| a.episode).max().or_else(|| show().map(|a| a.episode).min().map(|e| e - 1))
}

/// AniList's and the source's episode numbers can differ (a second season
/// numbered on from the first), so a show waits on AniList moving past
/// `aired`, not on the source reaching AniList's number.
fn due(state: Option<&SourceState>, aired: Option<i64>, now: i64) -> bool {
    let Some(s) = state else { return true };
    let waiting = aired.is_some_and(|ep| ep > s.aired) && (s.behind_since == 0 || now - s.behind_since < GIVE_UP);
    now - s.checked >= if waiting { RETRY } else { IDLE }
}

/// The state after a check that found `newest` (None: it failed), and the
/// episode to announce. The first check only learns what the source has.
fn after_check(old: Option<SourceState>, fresh: SourceState, newest: Option<i64>, aired: Option<i64>, now: i64) -> (Option<SourceState>, Option<i64>) {
    let caught_up = |s: SourceState, latest| SourceState { latest, aired: aired.unwrap_or(0), checked: now, behind_since: 0, ..s };
    match (old, newest) {
        (None, None) => (None, None),
        (None, Some(n)) => (Some(caught_up(fresh, n)), None),
        (Some(s), Some(n)) if n > s.latest => (Some(caught_up(s, n)), Some(n)),
        (Some(mut s), _) => {
            s.checked = now;
            if aired.is_some_and(|ep| ep > s.aired) && s.behind_since == 0 {
                s.behind_since = now;
            }
            (Some(s), None)
        }
    }
}

/// `[{ key, title, episode, source }]` for each show whose source has a new episode.
pub async fn check() -> Result<Vec<Value>> {
    if api::setting(SETTING) != "true" {
        return Ok(Vec::new());
    }
    let now = db::now();
    // Without AniList every show gets the twice-a-day check.
    let airing = api::airing_soon().await.map(|a| a.1).unwrap_or_default();
    let sources = api::enabled_sources();
    let mut checks = Vec::new();
    for w in db::watchlist()?.into_iter().filter(|w| w.status == "watching" && !w.series_url.is_empty()) {
        let Some(p) = sources.iter().find(|p| p.id == w.source).cloned() else { continue };
        let state = db::source_state(&w.series_key)?.filter(|s| s.source == w.source && s.series_url == w.series_url);
        let aired = (w.anilist_id > 0).then(|| aired(&airing, w.anilist_id, now)).flatten();
        if due(state.as_ref(), aired, now) {
            checks.push((p, w, state, aired));
        }
    }
    let results: Vec<_> = stream::iter(checks)
        .map(|(p, w, state, aired)| async move {
            let newest = sources::episodes(&w.source, &w.series_url).await;
            if let Err(e) = &newest {
                tracing::info!("release check for {}: {e:#}", w.title);
            }
            (p, w, state, aired, newest.ok().and_then(|eps| eps.last().map(|e| e.num as i64)))
        })
        .buffer_unordered(4)
        .collect()
        .await;
    let mut found = Vec::new();
    for (p, w, state, aired, newest) in results {
        let fresh = SourceState { source: w.source.clone(), series_url: w.series_url.clone(), ..Default::default() };
        let (state, new) = after_check(state, fresh, newest, aired, now);
        if let Some(s) = state {
            db::set_source_state(&w.series_key, &s)?;
        }
        if let Some(episode) = new {
            found.push(json!({ "key": w.series_key, "title": w.title, "episode": episode, "source": p.label }));
        }
    }
    Ok(found)
}

#[cfg(test)]
mod tests {
    use super::*;

    const H: i64 = 3600;

    fn state(latest: i64, aired: i64, checked: i64, behind_since: i64) -> SourceState {
        SourceState { source: "kyoko/a".into(), series_url: "u".into(), latest, aired, checked, behind_since }
    }

    #[test]
    fn aired_episode_from_the_schedule() {
        let up = |episode, airing_at| meta::Upcoming { anilist_id: 1, episode, airing_at };
        let airing = [up(7, 100), up(8, 200), meta::Upcoming { anilist_id: 2, episode: 3, airing_at: 50 }];
        assert_eq!(aired(&airing, 1, 150), Some(7), "7 is past");
        assert_eq!(aired(&airing, 1, 90), Some(6), "before the next one");
        assert_eq!(aired(&airing, 3, 90), None);
    }

    #[test]
    fn checks_often_only_while_an_aired_episode_is_missing() {
        let now = 100 * H;
        assert!(due(None, None, now), "first look");
        assert!(!due(Some(&state(6, 6, now - H, 0)), Some(6), now), "caught up");
        assert!(due(Some(&state(6, 6, now - 13 * H, 0)), Some(6), now), "twice a day anyway");
        assert!(due(Some(&state(6, 6, now - H, 0)), Some(7), now), "7 aired");
        assert!(!due(Some(&state(6, 6, now - 10 * 60, now - H)), Some(7), now), "checked 10 minutes ago");
        assert!(!due(Some(&state(6, 6, now - H, now - 4 * 24 * H)), Some(7), now), "given up");
        assert!(due(Some(&state(18, 6, now - H, 0)), Some(7), now), "the source numbers on from season one");
    }

    #[test]
    fn announces_only_what_a_known_source_newly_lists() {
        let now = 100 * H;
        let fresh = state(0, 0, 0, 0);
        assert_eq!(after_check(None, fresh.clone(), Some(6), Some(6), now), (Some(state(6, 6, now, 0)), None), "first look is silent");
        assert_eq!(after_check(None, fresh.clone(), None, Some(6), now), (None, None));
        let old = state(6, 6, now - H, 0);
        assert_eq!(after_check(Some(old.clone()), fresh.clone(), Some(7), Some(7), now), (Some(state(7, 7, now, 0)), Some(7)));
        assert_eq!(after_check(Some(old.clone()), fresh.clone(), Some(6), Some(7), now), (Some(state(6, 6, now, now)), None), "behind from now");
        let behind = state(6, 6, now - H, now - 5 * H);
        assert_eq!(after_check(Some(behind), fresh.clone(), None, Some(7), now), (Some(state(6, 6, now, now - 5 * H)), None), "failure keeps the rest");
        assert_eq!(after_check(Some(old), fresh, Some(5), None, now), (Some(state(6, 6, now, 0)), None), "an episode taken down");
    }
}
