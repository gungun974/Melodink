import client/auth
import client/context.{type Context}
import client/database
import client/entity.{
  type Album, type Artist, type PlayedTrack, type Playlist, type Track, Album,
  Artist, PlayedTrack, Playlist, Track,
}
import gleam/dynamic/decode
import gleam/fetch
import gleam/http
import gleam/http/request
import gleam/int
import gleam/javascript/promise.{type Promise}
import gleam/list
import gleam/option.{None, Some}
import gleam/result
import gleam/time/calendar
import gleam/time/duration.{type Duration}
import gleam/time/timestamp.{type Timestamp}
import gleam/uri
import glindex.{type Database}
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/element/svg
import rsvp
import t

//! MAIN ------------------------------------------------------------------------

type Full {
  Full(
    tracks: List(Track),
    albums: List(Album),
    artists: List(Artist),
    playlists: List(Playlist),
    played_tracks: List(PlayedTrack),
    date: Timestamp,
  )
}

type Partial {
  Partial(
    new_tracks: List(Track),
    new_albums: List(Album),
    new_artists: List(Artist),
    new_playlists: List(Playlist),
    new_played_tracks: List(PlayedTrack),
    deleted_tracks: List(String),
    deleted_albums: List(String),
    deleted_artists: List(String),
    deleted_playlists: List(String),
    deleted_played_tracks: List(String),
    date: Timestamp,
  )
}

fn to_uri(uri_string: String) -> Result(uri.Uri, Nil) {
  case uri_string {
    "./" <> _ | "/" <> _ -> rsvp.parse_relative_uri(uri_string)
    _ -> uri.parse(uri_string)
  }
  |> result.replace_error(Nil)
}

fn get(url: String, decoder: decode.Decoder(a)) -> Promise(Result(a, Nil)) {
  case to_uri(url) {
    Ok(uri) ->
      case request.from_uri(uri) {
        Ok(request) -> {
          case auth.fetch_logged_auth() {
            Ok(auth) -> {
              let request =
                request
                |> request.set_method(http.Get)
                |> request.set_header("content-type", "application/json")

              let request = case auth {
                auth.Cookie -> request
                auth.LocalStorage(session_token:, ..) ->
                  request
                  |> request.set_header(
                    "authorization",
                    "Bearer " <> session_token,
                  )
              }

              request
              |> fetch.send()
              |> promise.try_await(fetch.read_json_body)
              |> promise.map(fn(res) {
                case res {
                  Ok(res) ->
                    case decode.run(res.body, decoder) {
                      Ok(res) -> Ok(res)
                      Error(_) -> Error(Nil)
                    }
                  Error(_) -> Error(Nil)
                }
              })
            }
            Error(_) -> promise.resolve(Error(Nil))
          }
        }
        Error(_) -> promise.resolve(Error(Nil))
      }
    Error(_) -> promise.resolve(Error(Nil))
  }
}

fn timestamp_decoder() -> decode.Decoder(Timestamp) {
  use date <- decode.then(decode.string)
  case timestamp.parse_rfc3339(date) {
    Ok(timestamp) -> decode.success(timestamp)
    Error(_) -> decode.failure(timestamp.system_time(), "Timestamp")
  }
}

fn duration_decoder() -> decode.Decoder(Duration) {
  decode.map(decode.int, duration.milliseconds)
}

fn track_decoder() -> decode.Decoder(Track) {
  use id <- decode.field("id", decode.map(decode.int, int.to_string))
  use title <- decode.field("title", decode.string)
  use duration <- decode.field("duration", duration_decoder())
  use albums <- decode.field("albums", decode.list(decode.int))
  use artists <- decode.field("artists", decode.list(decode.int))
  use track_number <- decode.field("track_number", decode.int)
  use disc_number <- decode.field("disc_number", decode.int)
  use year <- decode.subfield(["metadata", "year"], decode.int)
  use lyrics <- decode.subfield(["metadata", "lyrics"], decode.string)
  use comment <- decode.subfield(["metadata", "comment"], decode.string)
  use added_at <- decode.field("date_added", timestamp_decoder())
  use score <- decode.field("score", decode.float)
  use file_type <- decode.field("file_type", decode.string)
  use audio_hash <- decode.field("file_signature", decode.string)
  use sample_rate <- decode.field("sample_rate", decode.int)
  use bit_rate <- decode.field("bit_rate", decode.optional(decode.int))
  use bits_per_raw_sample <- decode.field(
    "bits_per_raw_sample",
    decode.optional(decode.int),
  )

  decode.success(Track(
    id:,
    title:,
    duration:,
    albums: list.map(albums, fn(id) { database.dummy_album(int.to_string(id)) }),
    artists: list.map(artists, fn(id) {
      database.dummy_artist(int.to_string(id))
    }),
    track_number:,
    disc_number:,
    year: case year {
      0 -> None
      year -> Some(year)
    },
    lyrics:,
    comment:,
    added_at:,
    score:,
    file_type:,
    audio_hash:,
    sample_rate:,
    bit_rate:,
    bits_per_raw_sample:,
  ))
}

fn artist_decoder() -> decode.Decoder(Artist) {
  use id <- decode.field("id", decode.map(decode.int, int.to_string))
  use name <- decode.field("name", decode.string)

  decode.success(Artist(id:, name:, tracks: [], albums: []))
}

fn album_decoder() -> decode.Decoder(Album) {
  use id <- decode.field("id", decode.map(decode.int, int.to_string))
  use name <- decode.field("name", decode.string)
  use artists <- decode.field("artists", decode.list(decode.int))

  decode.success(Album(
    id:,
    name:,
    tracks: [],
    artists: list.map(artists, fn(id) {
      database.dummy_artist(int.to_string(id))
    }),
  ))
}

fn playlist_decoder() -> decode.Decoder(Playlist) {
  use id <- decode.field("id", decode.map(decode.int, int.to_string))
  use name <- decode.field("name", decode.string)
  use description <- decode.field("description", decode.string)
  use tracks <- decode.field("tracks", decode.list(decode.int))

  decode.success(Playlist(
    id:,
    name:,
    description:,
    tracks: list.map(tracks, fn(id) { database.dummy_track(int.to_string(id)) }),
  ))
}

fn played_track_decoder() -> decode.Decoder(PlayedTrack) {
  use server_id <- decode.field(
    "id",
    decode.map(decode.int, int.to_string) |> decode.map(Some),
  )
  use internal_id <- decode.field(
    "internal_device_id",
    decode.map(decode.int, int.to_string),
  )
  use track_id <- decode.field(
    "track_id",
    decode.map(decode.int, int.to_string),
  )
  use started_at <- decode.field("start_at", timestamp_decoder())
  use finished_at <- decode.field("finish_at", timestamp_decoder())
  use begined_at <- decode.field("begin_at", duration_decoder())
  use ended_at <- decode.field("ended_at", duration_decoder())
  use shuffle <- decode.field("shuffle", decode.bool)
  use track_ended <- decode.field("track_ended", decode.bool)
  use track_duration <- decode.field("track_duration", duration_decoder())

  decode.success(PlayedTrack(
    internal_id:,
    server_id:,
    track_id:,
    started_at:,
    finished_at:,
    begined_at:,
    ended_at:,
    shuffle:,
    track_ended:,
    track_duration:,
  ))
}

fn full_decoder() -> decode.Decoder(Full) {
  use tracks <- decode.field("tracks", decode.list(track_decoder()))
  use albums <- decode.field("albums", decode.list(album_decoder()))
  use artists <- decode.field("artists", decode.list(artist_decoder()))
  use playlists <- decode.field("playlists", decode.list(playlist_decoder()))
  use played_tracks <- decode.field(
    "shared_played_tracks",
    decode.list(played_track_decoder()),
  )

  use date <- decode.field("date", timestamp_decoder())

  decode.success(Full(
    tracks:,
    albums:,
    artists:,
    playlists:,
    played_tracks:,
    date:,
  ))
}

fn partial_decoder() -> decode.Decoder(Partial) {
  use new_tracks <- decode.subfield(
    ["new", "tracks"],
    decode.list(track_decoder()),
  )
  use new_albums <- decode.subfield(
    ["new", "albums"],
    decode.list(album_decoder()),
  )
  use new_artists <- decode.subfield(
    ["new", "artists"],
    decode.list(artist_decoder()),
  )
  use new_playlists <- decode.subfield(
    ["new", "playlists"],
    decode.list(playlist_decoder()),
  )
  use new_played_tracks <- decode.subfield(
    ["new", "shared_played_tracks"],
    decode.list(played_track_decoder()),
  )

  use deleted_tracks <- decode.subfield(
    ["del", "tracks"],
    decode.list(decode.map(decode.int, int.to_string)),
  )
  use deleted_albums <- decode.subfield(
    ["del", "albums"],
    decode.list(decode.map(decode.int, int.to_string)),
  )
  use deleted_artists <- decode.subfield(
    ["del", "artists"],
    decode.list(decode.map(decode.int, int.to_string)),
  )
  use deleted_playlists <- decode.subfield(
    ["del", "playlists"],
    decode.list(decode.map(decode.int, int.to_string)),
  )
  use deleted_played_tracks <- decode.subfield(
    ["del", "shared_played_tracks"],
    decode.list(decode.map(decode.int, int.to_string)),
  )

  use date <- decode.field("date", timestamp_decoder())

  decode.success(Partial(
    new_tracks:,
    new_albums:,
    new_artists:,
    new_playlists:,
    new_played_tracks:,
    deleted_tracks:,
    deleted_albums:,
    deleted_artists:,
    deleted_playlists:,
    deleted_played_tracks:,
    date:,
  ))
}

pub fn sync(server_url: String, db: Database) -> Promise(Result(Nil, Nil)) {
  use last_sync <- promise.await(database.get_last_sync(db))

  case last_sync {
    None -> full_sync(server_url, db)
    Some(last_sync) -> partial_sync(server_url, db, last_sync)
  }
}

pub fn full_sync(
  server_url: String,
  db: Database,
) -> Promise(Result(Nil, Nil)) {
  use res <- promise.await(get(server_url <> "/sync", full_decoder()))

  case res {
    Error(_) -> promise.resolve(Error(Nil))
    Ok(data) ->
      database.store_full_sync(
        db,
        tracks: data.tracks,
        albums: data.albums,
        artists: data.artists,
        playlists: data.playlists,
        played_tracks: data.played_tracks,
        date: data.date,
      )
  }
}

pub fn partial_sync(
  server_url: String,
  db: Database,
  last_sync: Timestamp,
) -> Promise(Result(Nil, Nil)) {
  let last_sync_date = timestamp.to_rfc3339(last_sync, calendar.utc_offset)

  use res <- promise.await(get(
    server_url <> "/sync/" <> last_sync_date,
    partial_decoder(),
  ))

  case res {
    Error(_) -> promise.resolve(Error(Nil))
    Ok(data) ->
      database.store_partial_sync(
        db,
        last_sync:,
        new_tracks: data.new_tracks,
        new_albums: data.new_albums,
        new_artists: data.new_artists,
        new_playlists: data.new_playlists,
        new_played_tracks: data.new_played_tracks,
        deleted_tracks: data.deleted_tracks,
        deleted_albums: data.deleted_albums,
        deleted_artists: data.deleted_artists,
        deleted_playlists: data.deleted_playlists,
        deleted_played_tracks: data.deleted_played_tracks,
        date: data.date,
      )
  }
}

//! MODEL -----------------------------------------------------------------------

pub opaque type Model {
  Model(server_url: String, db: Database, is_syncing: Bool)
}

pub fn init(server_url: String, db: Database) -> #(Model, Effect(Msg)) {
  #(
    Model(server_url:, db:, is_syncing: True),
    effect.batch([sync_effect(server_url, db), schedule_tick()]),
  )
}

const sync_interval_ms = 120_000

@external(javascript, "./sync_ffi.mjs", "set_timeout")
fn set_timeout(callback: fn() -> Nil, delay: Int) -> Nil

fn schedule_tick() -> Effect(Msg) {
  use dispatch <- effect.from
  set_timeout(fn() { dispatch(SyncTick) }, sync_interval_ms)
}

pub fn sync_effect(server_url: String, db: Database) -> Effect(Msg) {
  use dispatch <- effect.from
  sync(server_url, db)
  |> promise.tap(fn(res) { dispatch(SyncFinished(res)) })
  Nil
}

//! UPDATE ----------------------------------------------------------------------

pub opaque type Msg {
  SyncFinished(Result(Nil, Nil))
  SyncTick
}

pub fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    SyncFinished(_) -> #(Model(..model, is_syncing: False), effect.none())
    SyncTick ->
      case model.is_syncing {
        True -> #(model, schedule_tick())
        False -> #(
          Model(..model, is_syncing: True),
          effect.batch([
            sync_effect(model.server_url, model.db),
            schedule_tick(),
          ]),
        )
      }
  }
}

//! VIEW ------------------------------------------------------------------------

pub fn view(ctx: Context, model: Model) -> Element(Msg) {
  case model.is_syncing {
    False -> element.none()
    True ->
      html.div(
        [
          attribute.class(
            "sync-widget absolute right-0 bottom-0 p-2 max-[599.98px]:left-0",
          ),
        ],
        [
          html.div(
            [
              attribute.class(
                "flex h-14 min-w-62.5 items-center rounded-lg bg-black px-3 py-2 text-white",
              ),
            ],
            [
              html.div([attribute.class("size-10 shrink-0 p-1")], [
                svg.svg(
                  [
                    attribute.attribute("viewBox", "0 0 32 32"),
                    attribute.class("md-spinner size-full"),
                  ],
                  [
                    svg.g([attribute.class("md-spinner-offset")], [
                      svg.circle([
                        attribute.class("md-spinner-arc"),
                        attribute.attribute("cx", "16"),
                        attribute.attribute("cy", "16"),
                        attribute.attribute("r", "16"),
                        attribute.attribute("pathLength", "100"),
                        attribute.attribute("fill", "none"),
                      ]),
                    ]),
                  ],
                ),
              ]),
              html.div(
                [attribute.class("ml-3 flex min-w-0 flex-col items-start")],
                [
                  html.span(
                    [
                      attribute.class(
                        "text-sm-medium leading-[normal] whitespace-nowrap",
                      ),
                    ],
                    [html.text(t.sync__title(ctx.locale))],
                  ),
                  html.span(
                    [
                      attribute.class(
                        "mt-1 max-w-full truncate text-xs leading-[normal] tracking-[0.035em] text-[#d6d6d6]",
                      ),
                    ],
                    [html.text(t.sync__description(ctx.locale))],
                  ),
                ],
              ),
            ],
          ),
        ],
      )
  }
}
