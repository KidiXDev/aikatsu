pub mod api;
mod frb_generated;

use crate::api::Event;
use crate::frb_generated::StreamSink;
use jni::EnvUnowned;
use jni::objects::{JObject, JString};
use std::path::PathBuf;
use std::sync::{Mutex, OnceLock};

static EVENTS: Mutex<Option<StreamSink<Event>>> = Mutex::new(None);
static CORE: OnceLock<Result<aikatsu_core::WorkerGuard, String>> = OnceLock::new();

/// Once per process, by the app or by a background check that started it.
fn start_core(data_dir: String, videos_dir: String) -> &'static Result<aikatsu_core::WorkerGuard, String> {
    CORE.get_or_init(|| {
        let data = PathBuf::from(data_dir);
        let dirs = aikatsu_core::Dirs { config: data.clone(), data, videos: PathBuf::from(videos_dir) };
        aikatsu_core::init(dirs, false, |kind, value| {
            if let Some(sink) = EVENTS.lock().unwrap().as_ref() {
                let _ = sink.add(Event { kind: kind.to_owned(), json: value.to_string() });
            }
        })
        .map_err(|e| format!("{e:#}"))
    })
}

/// ReleaseWorker.check (MainActivity.kt): new episodes on followed shows' sources, as JSON.
#[unsafe(no_mangle)]
pub extern "system" fn Java_io_github_kidixdev_aikatsu_ReleaseWorker_check<'caller>(
    mut env: EnvUnowned<'caller>,
    _this: JObject<'caller>,
    data_dir: JString<'caller>,
    videos_dir: JString<'caller>,
) -> JString<'caller> {
    env.with_env(|env| -> Result<_, jni::errors::Error> {
        let found = match start_core(data_dir.to_string(), videos_dir.to_string()) {
            Ok(_) => aikatsu_core::RT.block_on(aikatsu_core::api::call("checkReleases", serde_json::Value::Null)).map_err(|e| format!("{e:#}")),
            Err(e) => Err(e.clone()),
        };
        let json = found.unwrap_or_else(|e| {
            tracing::warn!("release check failed: {e}");
            serde_json::json!([])
        });
        JString::from_str(env, json.to_string())
    })
    .resolve::<jni::errors::ThrowRuntimeExAndDefault>()
}
