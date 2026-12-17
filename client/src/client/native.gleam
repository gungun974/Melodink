import gleam/javascript/promise.{type Promise}
import gleam/option.{type Option}

pub type Quality {
  Low
  Medium
  High
  Lossless
}

pub type PlayerProcessingState {
  Idle
  Loading
  Buffering
  Ready
  Completed
}

pub type PlayerState {
  PlayerState(
    playing: Bool,
    processing_state: PlayerProcessingState,
    position: Float,
    buffered_position: Float,
    loop: Bool,
    volume: Float,
  )
}

pub type Audio {
  Audio(id: String, audio_hash: String)
}

@external(javascript, "./native_ffi.mjs", "player_on_next_track")
pub fn player_on_next_track(callback: fn() -> Nil) -> Nil

@external(javascript, "./native_ffi.mjs", "player_on_changed_state")
pub fn player_on_changed_state(callback: fn(PlayerState) -> Nil) -> Nil

@external(javascript, "./native_ffi.mjs", "player_get_state")
pub fn player_get_state() -> Promise(PlayerState)

@external(javascript, "./native_ffi.mjs", "player_play")
pub fn player_play() -> Promise(Nil)

@external(javascript, "./native_ffi.mjs", "player_pause")
pub fn player_pause() -> Promise(Nil)

@external(javascript, "./native_ffi.mjs", "player_seek")
pub fn player_seek(position: Float) -> Promise(Nil)

@external(javascript, "./native_ffi.mjs", "player_set_loop")
pub fn player_set_loop(loop: Bool) -> Promise(Nil)

@external(javascript, "./native_ffi.mjs", "player_set_quality")
pub fn player_set_quality(quality: Quality) -> Promise(Nil)

@external(javascript, "./native_ffi.mjs", "player_set_volume")
pub fn player_set_volume(volume: Float) -> Promise(Nil)

@external(javascript, "./native_ffi.mjs", "player_skip_to_previous")
pub fn player_skip_to_previous() -> Promise(Nil)

@external(javascript, "./native_ffi.mjs", "player_skip_to_next")
pub fn player_skip_to_next() -> Promise(Nil)

@external(javascript, "./native_ffi.mjs", "player_set_audios")
pub fn player_set_audios(
  server_url server_url: String,
  media_token media_token: String,
  cache_directory cache_directory: Option(String),
  previous_audio previous_audio: Option(Audio),
  current_audio current_audio: Option(Audio),
  next_audios next_audios: List(Audio),
) -> Promise(Nil)
