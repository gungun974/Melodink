import {
  Option$isSome,
  Option$Some$0,
} from "../../gleam_stdlib/gleam/option.mjs";

import {
  Quality$isLow,
  Quality$isMedium,
  Quality$isHigh,
  Quality$isLossless,
  PlayerProcessingState$Idle,
  PlayerProcessingState$Loading,
  PlayerProcessingState$Buffering,
  PlayerProcessingState$Ready,
  PlayerProcessingState$Completed,
  PlayerState$PlayerState,
  Audio$Audio$id,
  Audio$Audio$audio_hash,
} from "./native.mjs";

let player_event_listener = null;
let player_state_listener = null;

function send(command) {
  if (typeof window.player !== "function") {
    return Promise.resolve();
  }

  return window
    .player(command)
    .then((response) => {
      if (response && response.error) {
        console.error(`player ${command.command} failed:`, response.error);
      }
    })
    .catch((error) => {
      console.error(`player ${command.command} failed:`, error);
    });
}

function state_from_json(json) {
  const processing_state =
    [
      PlayerProcessingState$Idle,
      PlayerProcessingState$Loading,
      PlayerProcessingState$Buffering,
      PlayerProcessingState$Ready,
      PlayerProcessingState$Completed,
    ][json.status] || PlayerProcessingState$Idle;

  return PlayerState$PlayerState(
    json.playing,
    processing_state(),
    json.position,
    json.buffered_position,
    json.loop,
    json.volume,
  );
}

function audio_to_json(audio) {
  return { id: Audio$Audio$id(audio), audio_hash: Audio$Audio$audio_hash(audio) };
}

function option_to_json(option, map) {
  return Option$isSome(option) ? map(Option$Some$0(option)) : null;
}

export function player_on_next_track(callback) {
  if (player_event_listener !== null) {
    window.removeEventListener("player", player_event_listener);
  }

  player_event_listener = (event) => {
    if (event.detail && event.detail.event === "audioChanged") {
      callback();
    }
  };

  window.addEventListener("player", player_event_listener);
}

export function player_on_changed_state(callback) {
  if (player_state_listener !== null) {
    window.removeEventListener("player", player_state_listener);
  }

  player_state_listener = (event) => {
    if (event.detail && event.detail.event === "updateState") {
      callback(state_from_json(event.detail.state));
    }
  };

  window.addEventListener("player", player_state_listener);
}

export function player_get_state() {
  if (typeof window.player !== "function") {
    return Promise.resolve(
      state_from_json({
        status: 0,
        playing: false,
        position: 0,
        buffered_position: 0,
        loop: false,
        volume: 1,
      }),
    );
  }

  return window.player({ command: "get_state" }).then(state_from_json);
}

export function player_play() {
  return send({ command: "play" });
}

export function player_pause() {
  return send({ command: "pause" });
}

export function player_seek(position) {
  return send({ command: "seek", position });
}

export function player_set_loop(loop) {
  return send({ command: "set_loop", loop });
}

export function player_set_quality(quality) {
  let name = "lossless";

  if (Quality$isLow(quality)) {
    name = "low";
  } else if (Quality$isMedium(quality)) {
    name = "medium";
  } else if (Quality$isHigh(quality)) {
    name = "high";
  } else if (Quality$isLossless(quality)) {
    name = "lossless";
  }

  return send({ command: "set_quality", quality: name });
}

export function player_set_volume(volume) {
  return send({ command: "set_volume", volume });
}

export function player_skip_to_previous() {
  return send({ command: "skip_to_previous" });
}

export function player_skip_to_next() {
  return send({ command: "skip_to_next" });
}

export function player_set_audios(
  server_url,
  media_token,
  cache_directory,
  previous_audio,
  current_audio,
  next_audios,
) {
  return send({
    command: "set_audios",
    server_url,
    media_token,
    cache_directory: option_to_json(cache_directory, (directory) => directory),
    previous: option_to_json(previous_audio, audio_to_json),
    current: option_to_json(current_audio, audio_to_json),
    nexts: next_audios.toArray().map(audio_to_json),
  });
}
