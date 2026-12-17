import adwaita_lustre
import lustre/attribute.{type Attribute}
import lustre/element.{type Element}

pub fn arrow_left(attributes: List(Attribute(message))) -> Element(message) {
  element.unsafe_raw_html(
    "http://www.w3.org/2000/svg",
    "svg",
    [
      attribute.attribute("fill", "currentColor"),
      attribute.attribute("viewBox", "0 0 16 16"),
      ..attributes
    ],
    "<path d=\"M8.172 12.7514C7.75699 13.1158 7.12515 13.0748 6.76075 12.6598L2.66922 8L6.76075 3.3402C7.12515 2.92519 7.75699 2.88416 8.172 3.24856C8.58701 3.61296 8.62803 4.24479 8.26364 4.6598L6.20883 7L14 7V9H6.20883L8.26364 11.3402C8.62803 11.7552 8.58701 12.387 8.172 12.7514Z\"/>",
  )
}

pub fn dialog_warning(
  attributes: List(Attribute(message)),
) -> Element(message) {
  adwaita_lustre.dialog_warning(attributes)
}

pub fn system_search(attributes: List(Attribute(message))) -> Element(message) {
  adwaita_lustre.system_search(attributes)
}

pub fn window_close(attributes: List(Attribute(message))) -> Element(message) {
  adwaita_lustre.window_close(attributes)
}

pub fn media_playlist_shuffle(
  attributes: List(Attribute(message)),
) -> Element(message) {
  adwaita_lustre.media_playlist_shuffle(attributes)
}

pub fn media_skip_backward(
  attributes: List(Attribute(message)),
) -> Element(message) {
  adwaita_lustre.media_skip_backward(attributes)
}

pub fn media_playback_pause(
  attributes: List(Attribute(message)),
) -> Element(message) {
  adwaita_lustre.media_playback_pause(attributes)
}

pub fn media_playback_start(
  attributes: List(Attribute(message)),
) -> Element(message) {
  adwaita_lustre.media_playback_start(attributes)
}

pub fn media_skip_forward(
  attributes: List(Attribute(message)),
) -> Element(message) {
  adwaita_lustre.media_skip_forward(attributes)
}

pub fn media_playlist_repeat_song(
  attributes: List(Attribute(message)),
) -> Element(message) {
  adwaita_lustre.media_playlist_repeat_song(attributes)
}

pub fn media_playlist_repeat(
  attributes: List(Attribute(message)),
) -> Element(message) {
  adwaita_lustre.media_playlist_repeat(attributes)
}

pub fn music_queue(attributes: List(Attribute(message))) -> Element(message) {
  adwaita_lustre.music_queue(attributes)
}

pub fn audio_volume_muted(
  attributes: List(Attribute(message)),
) -> Element(message) {
  adwaita_lustre.audio_volume_muted(attributes)
}

pub fn audio_volume_low(
  attributes: List(Attribute(message)),
) -> Element(message) {
  adwaita_lustre.audio_volume_low(attributes)
}

pub fn audio_volume_medium(
  attributes: List(Attribute(message)),
) -> Element(message) {
  adwaita_lustre.audio_volume_medium(attributes)
}

pub fn audio_volume_high(
  attributes: List(Attribute(message)),
) -> Element(message) {
  adwaita_lustre.audio_volume_high(attributes)
}
