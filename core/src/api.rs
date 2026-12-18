//! Method table behind each app's `call` (async) and `get` (sync).
//! Arguments and results are JSON, so both UIs see plain objects.

use crate::plugins::{self, Plugin};
use crate::push;
use crate::sources;
use crate::{anime4k, db, download, local, meta, party, proxy, releases, sync, tracker, update};
use anyhow::{Context, Result, bail};
use serde_json::{Value, json};
use std::collections::{HashMap, HashSet};
use std::sync::Mutex;
use std::time::Duration;

fn s<'a>(args: &'a Value, key: &str) -> &'a str {
    args[key].as_str().unwrap_or_default()
}

fn i(args: &Value, key: &str) -> i64 {
    args[key].as_i64().unwrap_or(0)
}

/// The page's refresh button: bypass caches.
fn refresh(args: &Value) -> bool {
    args["refresh"].as_bool().unwrap_or(false)
}

const DAY: std::time::Duration = std::time::Duration::from_secs(86400);


/// Defaults for every setting the UI exposes; stored values override them.
pub const SETTING_DEFAULTS: &[(&str, &str)] = &[
    ("autoplay", "true"),
    ("autoSkip", "false"),
    ("theme", "system"),
    ("quality", "best"),
    ("disabledSources", ""),
    ("autoCheckPluginUpdates", "true"),
    ("autoCheckAppUpdates", "true"),
    ("downloadDir", ""),
    ("tmdbKey", ""),
    ("discord", "true"),
    ("developerMode", "false"),
    ("debug", "false"),
    ("anime4k", "off"),
    ("volume", "100"),
    ("subtitleScale", "1"),
    ("airingAlerts", "true"),
    (releases::SETTING, "true"),
    ("closeAction", "quit"),
    (crate::lan::SETTING, "false"),
    ("onboarded", "false"),
    ("recentSearches", ""),
];

pub fn setting(key: &str) -> String {
    db::setting(key).unwrap_or_else(|| SETTING_DEFAULTS.iter().find(|(k, _)| *k == key).map(|(_, v)| v.to_string()).unwrap_or_default())
}

pub fn enabled_sources() -> Vec<std::sync::Arc<Plugin>> {
    let disabled = setting("disabledSources");
    plugins::installed().into_iter().filter(|p| !disabled.split(',').any(|d| d.trim() == p.id)).collect()
}

/// Watching and planned shows with their airings over the next two weeks.
pub(crate) async fn airing_soon() -> Result<(Vec<db::WatchEntry>, Vec<meta::Upcoming>)> {
    let shows: Vec<db::WatchEntry> =
        db::watchlist()?.into_iter().filter(|w| w.anilist_id > 0 && matches!(w.status.as_str(), "watching" | "planning")).collect();
    let mut ids: Vec<i64> = shows.iter().map(|w| w.anilist_id).collect();
    ids.sort();
    ids.dedup();
    if ids.is_empty() {
        return Ok((shows, Vec::new()));
    }
    let key = format!("airing:{}", ids.iter().map(i64::to_string).collect::<Vec<_>>().join(","));
    let airing = db::cached(&key, std::time::Duration::from_secs(6 * 3600), false, meta::upcoming(&ids)).await?;
    Ok((shows, airing))
}

pub async fn call(method: &str, args: Value) -> Result<Value> {
    match method {
        "exportLog" => {
            let path = s(&args, "path");
            anyhow::ensure!(!path.is_empty(), "choose a file for the exported log");
            tokio::fs::write(path, crate::log_report()?).await.with_context(|| format!("couldn't export log to {path}"))?;
            Ok(Value::Null)
        }
        "search" => {
            let query = s(&args, "query").to_owned();
            sources::search_all(&query, &enabled_sources(), |p, res| {
                push(
                    "searchResult",
                    &match res {
                        Ok(items) => json!({ "requestId": args["requestId"], "source": p.id, "name": p.label, "items": items }),
                        Err(e) => json!({ "requestId": args["requestId"], "source": p.id, "name": p.label, "error": format!("{e:#}") }),
                    },
                )
            })
            .await;
            Ok(json!({ "done": true }))
        }
        // Third-party repos: shown with a trust warning before `addRepo`.
        "previewRepo" => plugins::preview(s(&args, "url")).await,
        "checkPluginUpdates" => Ok(plugins::check_updates().await),
        "checkAppUpdate" => update::check().await,
        // Progress arrives as `appUpdate` pushes.
        "installAppUpdate" => update::install().await,
        "addRepo" => {
            plugins::add(s(&args, "url")).await?;
            Ok(plugins::repos())
        }
        "removeRepo" => {
            plugins::remove(s(&args, "url")).await?;
            Ok(plugins::repos())
        }
        "syncPlugins" => {
            let updated = plugins::sync_all().await;
            Ok(json!({ "repos": plugins::repos(), "updated": updated }))
        }
        "enrich" => {
            let url = s(&args, "url");
            let id = manual_anilist_id(url).unwrap_or(i(&args, "anilistId"));
            Ok(serde_json::to_value(enrich(id, s(&args, "name"), url, refresh(&args)).await?)?)
        }
        "episodes" => {
            if refresh(&args) {
                crate::http::clear_pages();
            }
            Ok(serde_json::to_value(sources::episodes(s(&args, "source"), s(&args, "url")).await?)?)
        }
        "episodeInfo" => {
            let (mal, al) = (i(&args, "malId"), i(&args, "anilistId"));
            // Up to 30 Jikan pages, so it's worth keeping; a day lets airing shows catch up.
            let list = db::cached(&format!("epinfo:{mal}:{al}"), DAY, refresh(&args), async {
                let list = meta::episode_info(mal, al).await;
                anyhow::ensure!(!list.is_empty(), "no episode info");
                Ok(list)
            })
            .await
            .unwrap_or_default();
            Ok(serde_json::to_value(list)?)
        }
        "qualities" => Ok(serde_json::to_value(sources::qualities(s(&args, "source"), s(&args, "url")).await?)?),
        "resolve" => resolve(s(&args, "source"), s(&args, "url"), s(&args, "quality")).await,
        "fallback" => {
            let episode = i(&args, "episode");
            match tokio::time::timeout(Duration::from_secs(45), fallback(&args)).await {
                Ok(Some(found)) => Ok(found),
                _ => bail!("No other source has episode {episode}"),
            }
        }
        "shaders" => {
            let paths = anime4k::shaders(s(&args, "mode")).await?;
            Ok(json!({ "list": anime4k::path_list(&paths) }))
        }
        "installShaders" => {
            anime4k::install(args["gan"].as_bool().unwrap_or(false)).await?;
            Ok(json!({ "dir": anime4k::shader_dir() }))
        }
        "discover" => {
            // Short-lived: the schedule moves. Stale copies still show when AniList is down.
            let d = db::cached("discover", std::time::Duration::from_secs(30 * 60), refresh(&args), meta::discover()).await?;
            Ok(serde_json::to_value(d)?)
        }
        // `from`: the UI's local week start, in unix seconds.
        "schedule" => {
            let key = format!("schedule:{}", i(&args, "from"));
            let week = db::cached(&key, std::time::Duration::from_secs(30 * 60), refresh(&args), meta::schedule(i(&args, "from"))).await?;
            Ok(serde_json::to_value(week)?)
        }
        // Downloads yt-dlp the first time it's missing.
        "ytdlp" => Ok(json!(download::ensure_ytdlp().await?)),
        // syncNow never fails; errors are in its status.
        "syncSetServer" => sync::set_server(s(&args, "server")),
        "syncSignIn" => sync::sign_in(s(&args, "username"), s(&args, "password"), args["create"].as_bool().unwrap_or(false)).await,
        "syncSignOut" => Ok(sync::sign_out().await),
        // Watch together: args are {anime?, episode, position, paused, speed}.
        "partyCreate" => party::create(&args).await.map_err(party::plain),
        "partyJoin" => party::join(s(&args, "link")).await.map_err(party::plain),
        "partyUpdate" => party::update(&args).await.map(|_| Value::Null),
        "trackerLogin" => tracker::login(s(&args, "service")).await,
        // Watching and planned shows' next two weeks, for Android's notifications.
        "upcomingEpisodes" => {
            let (shows, airing) = airing_soon().await?;
            let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH)?.as_secs() as i64;
            let episodes = airing.iter().filter(|a| a.airing_at > now).filter_map(|a| {
                let w = shows.iter().find(|w| w.anilist_id == a.anilist_id)?;
                Some(json!({ "key": w.series_key, "title": w.title, "episode": a.episode, "airing_at": a.airing_at }))
            });
            Ok(json!(episodes.collect::<Vec<_>>()))
        }
        "checkReleases" => Ok(json!(releases::check().await?)),
        "syncNow" => Ok(sync::sync().await),
        "syncChangePassword" => {
            sync::change_password(s(&args, "current"), s(&args, "password")).await?;
            Ok(Value::Null)
        }
        "syncDeleteAccount" => sync::delete_account(s(&args, "password")).await,
        "skipTimes" => {
            let (mal, ep) = (i(&args, "malId"), i(&args, "episode") as u32);
            let skip = db::cached(&format!("skip:{mal}:{ep}"), DAY * 7, false, meta::skip_times(mal, ep)).await?;
            Ok(serde_json::to_value(skip)?)
        }
        "localLibrary" => {
            let mut lib = serde_json::to_value(tokio::task::spawn_blocking(local::library).await?)?;
            if args["lan"].as_bool() != Some(false) {
                let (shared, unreachable) = crate::lan::library().await;
                if let Some(series) = lib["series"].as_array_mut() {
                    series.extend(shared);
                }
                lib["unreachable"] = json!(unreachable);
            }
            Ok(lib)
        }
        "checkLanDevices" => Ok(crate::lan::check_devices().await),
        "matchLocal" => Ok(json!(local::match_all().await?)),
        "linkAnime" => Ok(serde_json::to_value(link(s(&args, "source"), s(&args, "url"), i(&args, "anilistId")).await?)?),
        "searchAnime" => Ok(serde_json::to_value(meta::search(s(&args, "query")).await?)?),
        _ => bail!("unknown method {method}"),
    }
}

/// Settings key prefix + a streaming series' URL → the AniList id the user chose for it.
pub const LINK: &str = "anilistLink:";

fn manual_anilist_id(url: &str) -> Option<i64> {
    db::setting(&format!("{LINK}{url}")).and_then(|v| v.parse().ok())
}

fn fallback_match(want: i64, manual: Option<i64>, resolved: i64) -> bool {
    want > 0 && want == manual.unwrap_or(resolved)
}

/// Local folders keep their own link, with details for the offline library.
async fn link(source: &str, url: &str, id: i64) -> Result<meta::Meta> {
    let m = if source == local::SOURCE {
        local::link(url, id).await?
    } else {
        let m = enrich(id, "", "", false).await?;
        anyhow::ensure!(m.anilist_id > 0, "No AniList entry {id}");
        db::set_setting(&format!("{LINK}{url}"), &id.to_string())?;
        m
    };
    db::relink(source, url, &m)?;
    Ok(m)
}

pub(crate) async fn enrich(id: i64, name: &str, url: &str, refresh: bool) -> Result<meta::Meta> {
    let key = if id > 0 { format!("meta:v2:anilist:{id}") } else { format!("meta:v2:{}", meta::clean_title(name).to_lowercase()) };
    db::cached(&key, DAY * 3, refresh, async {
        let mut m = if id > 0 { meta::by_anilist_id(id).await? } else { meta::enrich(name, url).await? };
        let tmdb = setting("tmdbKey");
        if m.season_map.is_empty() && m.episodes > 13 && m.mal_id > 0 && !tmdb.is_empty() {
            m.season_map = meta::tmdb_season_map(m.mal_id, &tmdb).await;
        }
        Ok(m)
    })
    .await
}

async fn fallback(args: &Value) -> Option<Value> {
    let id = i(args, "anilistId");
    let failed = s(args, "source");
    let episode = u32::try_from(i(args, "episode")).ok()?;
    let first = u32::try_from(i(args, "first")).ok()?;
    let same_numbers = args["sameNumbers"].as_bool().unwrap_or(false);
    if id <= 0 || failed.is_empty() || failed == local::SOURCE {
        return None;
    }
    let skip: HashSet<_> = args["skip"].as_array().into_iter().flatten().filter_map(Value::as_str).collect();
    let eligible: Vec<_> = enabled_sources()
        .into_iter()
        .filter(|p| p.id != failed && !skip.contains(p.id.as_str()) && !sources::breaker_open(&p.id))
        .collect();
    if eligible.is_empty() {
        return None;
    }

    let mut tried = HashSet::new();
    for p in &eligible {
        let key = format!("fallback:{id}:{}", p.id);
        if let Some(anime) = db::fresh_cache::<sources::Anime>(&key)
            && fallback_match(id, manual_anilist_id(&anime.url), id)
        {
            tried.insert((p.id.clone(), anime.url.clone()));
            if let Some(found) = fallback_episode(&anime, episode, first, same_numbers).await {
                return Some(found);
            }
        }
    }

    let show = enrich(id, "", "", false).await.ok()?;
    for (n, title) in [&show.title_romaji, &show.title_english].into_iter().enumerate() {
        if title.is_empty() || (n == 1 && title == &show.title_romaji) {
            continue;
        }
        let found = Mutex::new(HashMap::new());
        sources::search_all(title, &eligible, |p, result| {
            if let Ok(items) = result {
                found.lock().unwrap().insert(p.id.clone(), items);
            }
        })
        .await;
        let mut found = found.into_inner().unwrap();
        for p in &eligible {
            for anime in found.remove(&p.id).into_iter().flatten().take(3) {
                if !tried.insert((p.id.clone(), anime.url.clone())) {
                    continue;
                }
                let manual = manual_anilist_id(&anime.url);
                let resolved = if manual.is_none() {
                    enrich(0, &anime.name, &anime.url, false).await.map_or(0, |m| m.anilist_id)
                } else {
                    0
                };
                if fallback_match(id, manual, resolved) {
                    let key = format!("fallback:{id}:{}", p.id);
                    let matched = fallback_episode(&anime, episode, first, same_numbers).await;
                    let _ = db::cached(&key, DAY * 7, true, async { Ok(anime) }).await;
                    if matched.is_some() {
                        return matched;
                    }
                }
            }
        }
    }
    None
}

async fn fallback_episode(anime: &sources::Anime, episode: u32, first: u32, same_numbers: bool) -> Option<Value> {
    let eps = tokio::time::timeout(Duration::from_secs(20), sources::episodes(&anime.source, &anime.url)).await.ok()?.ok()?;
    let index = sources::map_episode(episode, first, &eps, same_numbers)?;
    Some(json!({ "anime": anime, "episodes": eps, "index": index }))
}

/// Source stream → something mpv can open. Blogger/Google video and Wibufile go through
/// the local proxy (Chrome TLS / HTTP/3); everything else plays directly.
async fn resolve(src: &str, episode_url: &str, quality: &str) -> Result<Value> {
    let stream = sources::stream(src, episode_url, quality).await?;
    let mut url = stream.url.clone();
    if crate::blogger::is_blogger(&url) {
        url = proxy::blogger(&url).await?;
    } else if proxy::is_googlevideo(&url) {
        url = proxy::googlevideo(&url).await?;
    } else if proxy::is_wibufile(&url) {
        match proxy::wibufile(&url, &stream.referer).await {
            Ok(p) => url = p,
            Err(e) => tracing::warn!("wibufile HTTP/3 proxy unavailable ({e}); playing directly"),
        }
    }
    let hls = stream.url.to_lowercase().contains(".m3u8");
    Ok(json!({ "url": url, "original": stream.url, "referer": stream.referer, "hls": hls }))
}

pub fn get(method: &str, args: Value) -> Result<Value> {
    match method {
        "history" => Ok(serde_json::to_value(db::group_series(&db::all()?))?),
        "seriesProgress" => Ok(serde_json::to_value(db::series_episodes(s(&args, "key"), s(&args, "url"))?)?),
        // `meta_episodes`: AniList's episode count, 0 when unknown.
        "saveProgress" => {
            let total = i(&args, "meta_episodes");
            let p = serde_json::from_value(args)?;
            if db::upsert(&p)? {
                tracker::watched(&p, total)?;
            }
            Ok(Value::Null)
        }
        // `progress`: a list of rows, all from one series.
        "setCompleted" => {
            let list: Vec<db::Progress> = serde_json::from_value(args["progress"].clone())?;
            if db::set_completed(&list, args["completed"].as_bool().unwrap_or(true))?
                && let Some(last) = list.last()
            {
                tracker::watched(last, i(&args["progress"][0], "meta_episodes"))?;
            }
            Ok(Value::Null)
        }
        "watchlist" => Ok(serde_json::to_value(db::watchlist()?)?),
        "watchEntry" => Ok(serde_json::to_value(db::watch_entry(&serde_json::from_value(args)?)?)?),
        // An empty status takes the show off the list, here only: trackers keep it.
        "setWatchStatus" => {
            let e: db::WatchEntry = serde_json::from_value(args["entry"].clone())?;
            match s(&args, "status") {
                "" => db::remove_watch(&e)?,
                status => {
                    anyhow::ensure!(tracker::is_status(status), "unknown status {status}");
                    tracker::set_status(db::set_watch(&db::WatchEntry { status: status.into(), ..e })?);
                }
            }
            Ok(Value::Null)
        }
        "trackers" => Ok(tracker::status()),
        "trackerLogout" => tracker::logout(s(&args, "service")),
        "deleteSeries" => {
            db::delete_series(s(&args, "key"))?;
            Ok(Value::Null)
        }
        "clearHistory" => {
            db::clear_history()?;
            Ok(Value::Null)
        }
        "keys" => {
            let series = db::series_key(i(&args, "anilistId"), s(&args, "source"), s(&args, "url"));
            Ok(json!({ "series": series, "episode": db::episode_key(&series, i(&args, "episode")) }))
        }
        "syncStatus" => Ok(sync::status()),
        "party" => Ok(party::status()),
        "partyLeave" => {
            party::leave();
            Ok(Value::Null)
        }
        "lanStatus" => Ok(crate::lan::state()),
        "lanDevices" => Ok(crate::lan::devices(&[])),
        "forgetLanDevice" => {
            crate::lan::forget_device(s(&args, "id"))?;
            Ok(Value::Null)
        }
        "settings" => Ok(Value::Object(SETTING_DEFAULTS.iter().map(|(k, _)| (k.to_string(), Value::String(setting(k)))).collect())),
        "setSetting" => {
            db::set_setting(s(&args, "key"), s(&args, "value"))?;
            if s(&args, "key") == crate::lan::SETTING {
                crate::RT.spawn(async {
                    crate::lan::refresh().await;
                    sync::sync().await;
                });
            }
            Ok(Value::Null)
        }
        "sources" => Ok(plugins::list()),
        "repos" => Ok(plugins::repos()),
        "officialRepo" => Ok(json!(plugins::OFFICIAL_REPO)),
        "stopStreams" => {
            proxy::clear();
            Ok(Value::Null)
        }
        "download" => {
            let ids = download::enqueue(serde_json::from_value(args)?, download::base_dir(&setting("downloadDir")))?;
            Ok(json!(ids))
        }
        "downloads" => Ok(serde_json::to_value(download::jobs())?),
        // Finished downloads still on disk, grouped by series.
        "library" => Ok(serde_json::to_value(db::library()?)?),
        // Episode URL → file for one series, so those episodes play offline.
        "localEpisodes" => Ok(serde_json::to_value(db::local_episodes(s(&args, "source"), s(&args, "url"))?)?),
        "addLocalFolder" => {
            local::add_root(s(&args, "path"))?;
            Ok(Value::Null)
        }
        "removeLocalFolder" => {
            local::remove_root(s(&args, "path"))?;
            Ok(Value::Null)
        }
        "deleteDownloads" => {
            download::delete(&serde_json::from_value::<Vec<String>>(args["paths"].clone())?)?;
            Ok(Value::Null)
        }
        "cancelDownload" => {
            download::cancel(i(&args, "id") as u64);
            Ok(Value::Null)
        }
        "clearDownloads" => {
            download::clear_finished();
            Ok(Value::Null)
        }
        "downloadDir" => Ok(json!(download::base_dir(&setting("downloadDir")))),
        "tools" => Ok(json!({
            "ffmpeg": download::which("ffmpeg").is_some(),
            "ytdlp": download::which("yt-dlp").is_some(),
            "ytdlpFetched": download::ytdlp_local().is_file(),
        })),
        "presence" => {
            #[cfg(feature = "desktop")]
            crate::discord::update(serde_json::from_value(args)?);
            Ok(Value::Null)
        }
        "cacheSize" => Ok(json!(db::cache_size()?)),
        "clearCache" => {
            db::clear_cache()?;
            crate::http::clear_pages();
            Ok(Value::Null)
        }
        "anime4kModes" => Ok(serde_json::to_value(anime4k::MODES)?),
        "anime4kInstalled" => Ok(json!(anime4k::installed())),
        // The label `resolve` should ask for: `want` if offered, else the nearest higher, else lower.
        "pickQuality" => {
            let mut list: Vec<String> = serde_json::from_value(args["list"].clone())?;
            sources::sort_by_height(&mut list, sources::height_of(s(&args, "want")), |q| sources::height_of(q));
            Ok(json!(list.first()))
        }
        // File URLs/paths built in Rust so Windows drive letters come out right.
        "fileUrl" => {
            let path = std::path::PathBuf::from(s(&args, "path"));
            let target = if args["parent"].as_bool().unwrap_or(false) { path.parent().map(|p| p.to_path_buf()).unwrap_or(path) } else { path };
            Ok(json!(url::Url::from_file_path(&target).map(String::from).unwrap_or_default()))
        }
        "localPath" => Ok(json!(url::Url::parse(s(&args, "url")).ok().and_then(|u| u.to_file_path().ok()).map(|p| p.display().to_string()).unwrap_or_default())),
        "logTail" => Ok(Value::String(crate::log_tail(400)?)),
        "logReport" => Ok(Value::String(crate::log_report()?)),
        "version" => Ok(json!(env!("CARGO_PKG_VERSION"))),
        _ => bail!("unknown method {method}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn fallback_match_uses_only_the_known_anilist_id() {
        assert!(fallback_match(123, Some(123), 456));
        assert!(!fallback_match(123, Some(456), 123));
        assert!(!fallback_match(123, None, 456));
        assert!(!fallback_match(123, None, 0));
        assert!(!fallback_match(0, None, 0));
        assert!(fallback_match(123, None, 123));
    }

    /// `LIVE_Q=Naruto cargo test -p aikatsu-core live_fallback -- --ignored --nocapture`
    #[tokio::test]
    #[ignore]
    async fn live_fallback() -> Result<()> {
        let dir = std::env::temp_dir().join(format!("aikatsu-fallback-test-{}", std::process::id()));
        std::fs::create_dir(&dir)?;
        let result = async {
            let _log = crate::init(crate::Dirs { data: dir.clone(), config: dir.clone(), videos: dir.join("downloads") }, false, |_, _| {})?;
            let query = std::env::var("LIVE_Q").unwrap_or_else(|_| "Naruto".into());
            let show = enrich(0, &query, "", false).await?;
            anyhow::ensure!(show.anilist_id > 0, "{query} did not resolve to an AniList entry");
            plugins::sync_all().await;
            let sources = enabled_sources();
            anyhow::ensure!(sources.len() >= 2, "the live test needs at least two installed sources");
            let failed = &sources[0].id;
            let found = call("fallback", json!({ "anilistId": show.anilist_id, "source": failed, "episode": 1, "first": 1, "skip": [failed] })).await?;
            let anime: sources::Anime = serde_json::from_value(found["anime"].clone())?;
            let eps: Vec<sources::Episode> = serde_json::from_value(found["episodes"].clone())?;
            let index: usize = serde_json::from_value(found["index"].clone())?;
            println!("{}: {failed} -> {} ({})", show.title(), anime.source, anime.url);
            assert_ne!(anime.source, *failed);
            assert_eq!(eps[index].num, eps[0].num);
            Ok(())
        }.await;
        let _ = std::fs::remove_dir_all(&dir);
        result
    }

    #[tokio::test]
    async fn export_log_report_and_write_errors() {
        let dir = std::env::temp_dir().join(format!("aikatsu-export-test-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join("aikatsu-log.txt");
        let report = get("logReport", Value::Null).unwrap();
        call("exportLog", json!({"path": path})).await.unwrap();
        let contents = std::fs::read_to_string(&path).unwrap();
        assert_eq!(contents, report.as_str().unwrap());
        assert!(contents.starts_with(&format!("Aikatsu {}\nPlatform: ", env!("CARGO_PKG_VERSION"))));
        assert!(call("exportLog", json!({"path": ""})).await.is_err());
        assert!(call("exportLog", json!({"path": dir})).await.unwrap_err().to_string().contains("couldn't export log"));
        std::fs::remove_dir_all(dir).unwrap();
    }
}
