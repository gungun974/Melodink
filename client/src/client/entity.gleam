import gleam/option.{type Option}
import gleam/time/duration.{type Duration}
import gleam/time/timestamp.{type Timestamp}

pub type User {
  User(id: String, name: String, email: String)
}

pub type Track {
  Track(
    id: String,
    title: String,
    duration: Duration,
    albums: List(Album),
    artists: List(Artist),
    track_number: Int,
    disc_number: Int,
    year: Option(Int),
    lyrics: String,
    comment: String,
    added_at: Timestamp,
    score: Float,
    file_type: String,
    audio_hash: String,
    sample_rate: Int,
    bit_rate: Option(Int),
    bits_per_raw_sample: Option(Int),
  )
}

pub type Album {
  Album(id: String, name: String, tracks: List(Track), artists: List(Artist))
}

pub type Artist {
  Artist(id: String, name: String, tracks: List(Track), albums: List(Album))
}

pub type Playlist {
  Playlist(id: String, name: String, description: String, tracks: List(Track))
}

pub type PlayedTrack {
  PlayedTrack(
    internal_id: String,
    server_id: Option(String),
    track_id: String,
    started_at: Timestamp,
    finished_at: Timestamp,
    begined_at: Duration,
    ended_at: Duration,
    shuffle: Bool,
    track_ended: Bool,
    track_duration: Duration,
  )
}
