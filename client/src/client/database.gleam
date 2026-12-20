import client/entity.{
  type Album, type Artist, type PlayedTrack, type Playlist, type Track, Album,
  Artist, PlayedTrack, Playlist, Track,
}
import gleam/dict
import gleam/dynamic/decode
import gleam/javascript/promise.{type Promise}
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/order
import gleam/result
import gleam/time/calendar
import gleam/time/duration.{type Duration}
import gleam/time/timestamp.{type Timestamp}
import glindex.{
  type Action, type Index, type InlineKey, type ReadWrite, type Store,
  type Value,
}
import glindex/database
import glindex/index
import glindex/store
import glindex/transaction.{
  type Transaction, type TransactionError, type TransactionStore,
}
import glindex/upgrade
import lustre/effect.{type Effect}

pub fn connect(server_id: String, user_id: String) {
  database.new("Melodink#" <> server_id <> "#" <> user_id, 1)
  |> database.add_version(1, fn(tx) {
    let assert Ok(_) =
      upgrade.create_store(
        tx,
        "meta",
        upgrade.StoreOptions(
          key_path: upgrade.KeyPath("key"),
          auto_increment: False,
        ),
      )

    let assert Ok(tracks) =
      upgrade.create_store(
        tx,
        "tracks",
        upgrade.StoreOptions(
          key_path: upgrade.KeyPath("id"),
          auto_increment: False,
        ),
      )
    let assert Ok(_) =
      upgrade.create_index(
        tx,
        upgrade.index(tracks, "added_at"),
        upgrade.KeyPath("added_at"),
        upgrade.index_options(),
      )
    let assert Ok(_) =
      upgrade.create_index(
        tx,
        upgrade.index(tracks, "albums"),
        upgrade.KeyPath("albums"),
        upgrade.IndexOptions(unique: False, multi_entry: True),
      )

    let assert Ok(_) =
      upgrade.create_store(
        tx,
        "albums",
        upgrade.StoreOptions(
          key_path: upgrade.KeyPath("id"),
          auto_increment: False,
        ),
      )

    let assert Ok(_) =
      upgrade.create_store(
        tx,
        "artists",
        upgrade.StoreOptions(
          key_path: upgrade.KeyPath("id"),
          auto_increment: False,
        ),
      )

    let assert Ok(_) =
      upgrade.create_store(
        tx,
        "playlists",
        upgrade.StoreOptions(
          key_path: upgrade.KeyPath("id"),
          auto_increment: False,
        ),
      )

    let assert Ok(played_tracks) =
      upgrade.create_store(
        tx,
        "played_tracks",
        upgrade.StoreOptions(
          key_path: upgrade.CompositeKeyPath(["internal_id", "server_id"]),
          auto_increment: False,
        ),
      )
    let assert Ok(_) =
      upgrade.create_index(
        tx,
        upgrade.index(played_tracks, "server_id"),
        upgrade.KeyPath("server_id"),
        upgrade.index_options(),
      )

    Nil
  })
  |> database.open()
}

fn duration(duration: Duration) -> Value {
  let #(seconds, nanoseconds) = duration.to_seconds_and_nanoseconds(duration)
  glindex.int(seconds * 1_000_000 + nanoseconds / 1000)
}

fn duration_decoder() -> decode.Decoder(Duration) {
  use microseconds <- decode.map(decode.int)
  let seconds = microseconds / 1_000_000
  let nanoseconds = { microseconds % 1_000_000 } * 1000
  duration.nanoseconds(nanoseconds) |> duration.add(duration.seconds(seconds))
}

//! META ------------------------------------------------------------------------

pub type Meta {
  Meta(key: String, value: String)
}

type MetaStore

fn meta_store() -> Store(MetaStore, _, _, _) {
  glindex.store(
    name: "meta",
    to_value: fn(meta: Meta, _: Action) {
      glindex.object([
        #("key", glindex.string(meta.key)),
        #("value", glindex.string(meta.value)),
      ])
    },
    decoder: {
      use key <- decode.field("key", decode.string)
      use value <- decode.field("value", decode.string)
      decode.success(Meta(key:, value:))
    },
    to_key: fn(key: String) { glindex.string(key) },
    key_decoder: decode.string,
  )
}

//! TRACK -----------------------------------------------------------------------

pub fn dummy_track(id: String) -> Track {
  Track(
    id:,
    title: "",
    duration: duration.seconds(0),
    albums: [],
    artists: [],
    track_number: 0,
    disc_number: 0,
    year: None,
    lyrics: "",
    comment: "",
    added_at: timestamp.unix_epoch,
    score: 0.0,
    file_type: "",
    audio_hash: "",
    sample_rate: 0,
    bit_rate: None,
    bits_per_raw_sample: None,
  )
}

type TrackStore

fn track_store() -> Store(TrackStore, _, _, _) {
  glindex.store(
    name: "tracks",
    to_value: fn(track: Track, _: Action) {
      glindex.object([
        #("id", glindex.string(track.id)),
        #("title", glindex.string(track.title)),
        #("duration", duration(track.duration)),
        #(
          "albums",
          glindex.array(
            list.map(track.albums, fn(album) { glindex.string(album.id) }),
          ),
        ),
        #(
          "artists",
          glindex.array(
            list.map(track.artists, fn(artist) { glindex.string(artist.id) }),
          ),
        ),

        #("track_number", glindex.int(track.track_number)),
        #("disc_number", glindex.int(track.disc_number)),
        #("year", case track.year {
          Some(year) -> glindex.int(year)
          None -> glindex.null()
        }),
        #("lyrics", glindex.string(track.lyrics)),
        #("comment", glindex.string(track.comment)),
        #("added_at", glindex.timestamp(track.added_at)),
        #("score", glindex.float(track.score)),
        #("file_type", glindex.string(track.file_type)),
        #("audio_hash", glindex.string(track.audio_hash)),
        #("sample_rate", glindex.int(track.sample_rate)),
        #("bit_rate", case track.bit_rate {
          Some(bit_rate) -> glindex.int(bit_rate)
          None -> glindex.null()
        }),
        #("bits_per_raw_sample", case track.bits_per_raw_sample {
          Some(bits) -> glindex.int(bits)
          None -> glindex.null()
        }),
      ])
    },
    decoder: {
      use id <- decode.field("id", decode.string)
      use title <- decode.field("title", decode.string)
      use duration <- decode.field("duration", duration_decoder())
      use albums <- decode.field("albums", decode.list(decode.string))
      use artists <- decode.field("artists", decode.list(decode.string))
      use track_number <- decode.field("track_number", decode.int)
      use disc_number <- decode.field("disc_number", decode.int)
      use year <- decode.optional_field(
        "year",
        None,
        decode.optional(decode.int),
      )
      use lyrics <- decode.optional_field("lyrics", "", decode.string)
      use comment <- decode.optional_field("comment", "", decode.string)
      use added_at <- decode.field("added_at", glindex.timestamp_decoder())
      use score <- decode.optional_field("score", 0.0, decode.float)
      use file_type <- decode.field("file_type", decode.string)
      use audio_hash <- decode.optional_field("audio_hash", "", decode.string)
      use sample_rate <- decode.field("sample_rate", decode.int)
      use bit_rate <- decode.optional_field(
        "bit_rate",
        None,
        decode.optional(decode.int),
      )
      use bits_per_raw_sample <- decode.optional_field(
        "bits_per_raw_sample",
        None,
        decode.optional(decode.int),
      )
      decode.success(Track(
        id:,
        title:,
        duration:,
        albums: list.map(albums, dummy_album),
        artists: list.map(artists, dummy_artist),
        track_number:,
        disc_number:,
        year:,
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
    },
    to_key: fn(key: String) { glindex.string(key) },
    key_decoder: decode.string,
  )
}

fn track_added_at_index() -> Index(TrackStore, _, _, _) {
  glindex.index(
    name: "added_at",
    to_index_key: glindex.timestamp,
    index_key_decoder: glindex.timestamp_decoder(),
  )
}

fn track_albums_index() -> Index(TrackStore, _, _, _) {
  glindex.index(
    name: "albums",
    to_index_key: fn(album_id) { glindex.string(album_id) },
    index_key_decoder: decode.string,
  )
}

pub fn load_tracks_from_playlist(
  tx: Transaction(rw, upgrade),
  track_store: TransactionStore(any, key_mode, Track, String),
  playlist: Playlist,
) -> Promise(Result(Playlist, TransactionError)) {
  promise.await_list(
    list.map(playlist.tracks, fn(track) {
      store.get(tx, track_store, glindex.Only(track.id))
      |> promise.map(fn(result) {
        case result {
          Ok(artist) -> Ok(Some(artist))
          Error(transaction.NotFoundError) -> Ok(None)
          Error(error) -> Error(error)
        }
      })
    }),
  )
  |> promise.map(result.all)
  |> promise.map(
    result.map(_, fn(tracks) {
      Playlist(
        ..playlist,
        tracks: list.filter_map(tracks, fn(track) {
          case track {
            Some(track) -> Ok(track)
            None -> Error(Nil)
          }
        }),
      )
    }),
  )
}

pub fn list_all_tracks(
  db: glindex.Database,
  to_msg: fn(Result(List(Track), TransactionError)) -> msg,
) -> Effect(msg) {
  use dispatch <- effect.from

  let tx = transaction.prepare(db, transaction.read_only)
  let #(tx, track_store) = transaction.store(tx, track_store())
  let #(tx, album_store) = transaction.store(tx, album_store())
  let #(tx, artist_store) = transaction.store(tx, artist_store())

  let track_added_at_index =
    transaction.index(track_store, track_added_at_index())

  {
    use tx <- promise.await(transaction.begin(tx))
    case tx {
      Error(error) -> promise.resolve(Error(error))
      Ok(tx) -> {
        use tracks <- promise.try_await(index.get_all(
          tx,
          track_added_at_index,
          glindex.All,
          None,
        ))
        use tracks <- promise.try_await(load_albums_from_tracks(
          tx,
          album_store,
          list.reverse(tracks),
        ))
        load_artists_from_tracks(tx, artist_store, tracks)
      }
    }
  }
  |> promise.tap(fn(result) { dispatch(to_msg(result)) })

  Nil
}

//! ALBUM -----------------------------------------------------------------------

pub fn dummy_album(id: String) -> Album {
  Album(id:, name: "", tracks: [], artists: [])
}

type AlbumStore

fn album_store() -> Store(AlbumStore, _, _, _) {
  glindex.store(
    name: "albums",
    to_value: fn(album: Album, _: Action) {
      glindex.object([
        #("id", glindex.string(album.id)),
        #("name", glindex.string(album.name)),
        #(
          "tracks",
          glindex.array(
            list.map(album.tracks, fn(track) { glindex.string(track.id) }),
          ),
        ),
        #(
          "artists",
          glindex.array(
            list.map(album.artists, fn(artist) { glindex.string(artist.id) }),
          ),
        ),
      ])
    },
    decoder: {
      use id <- decode.field("id", decode.string)
      use name <- decode.field("name", decode.string)
      use tracks <- decode.field("tracks", decode.list(decode.string))
      use artists <- decode.field("artists", decode.list(decode.string))
      decode.success(Album(
        id:,
        name:,
        tracks: list.map(tracks, dummy_track),
        artists: list.map(artists, dummy_artist),
      ))
    },
    to_key: fn(key: String) { glindex.string(key) },
    key_decoder: decode.string,
  )
}

pub fn load_albums_from_tracks(
  tx: Transaction(rw, upgrade),
  album_store: TransactionStore(any, key_mode, Album, String),
  tracks: List(Track),
) -> Promise(Result(List(Track), TransactionError)) {
  let album_ids =
    tracks
    |> list.flat_map(fn(track) {
      list.map(track.albums, fn(album) { album.id })
    })
    |> list.unique

  promise.await_list(
    list.map(album_ids, fn(id) {
      store.get(tx, album_store, glindex.Only(id))
      |> promise.map(fn(result) {
        case result {
          Ok(album) -> Ok(Some(album))
          Error(transaction.NotFoundError) -> Ok(None)
          Error(error) -> Error(error)
        }
      })
    }),
  )
  |> promise.map(result.all)
  |> promise.map(
    result.map(_, fn(albums) {
      let albums_by_id =
        albums
        |> option.values
        |> list.map(fn(album) { #(album.id, album) })
        |> dict.from_list

      list.map(tracks, fn(track) {
        Track(
          ..track,
          albums: list.map(track.albums, fn(album) {
            dict.get(albums_by_id, album.id) |> result.unwrap(album)
          }),
        )
      })
    }),
  )
}

pub fn list_all_albums(
  db: glindex.Database,
  to_msg: fn(Result(List(Album), TransactionError)) -> msg,
) -> Effect(msg) {
  use dispatch <- effect.from

  let tx = transaction.prepare(db, transaction.read_only)
  let #(tx, track_store) = transaction.store(tx, track_store())
  let #(tx, album_store) = transaction.store(tx, album_store())
  let #(tx, artist_store) = transaction.store(tx, artist_store())

  let track_added_at_index =
    transaction.index(track_store, track_added_at_index())

  {
    use tx <- promise.await(transaction.begin(tx))
    case tx {
      Error(error) -> promise.resolve(Error(error))
      Ok(tx) -> {
        use albums <- promise.try_await(store.get_all(
          tx,
          album_store,
          glindex.All,
          None,
        ))
        use tracks <- promise.try_await(index.get_all(
          tx,
          track_added_at_index,
          glindex.All,
          None,
        ))
        load_artists_from_albums(
          tx,
          artist_store,
          sort_albums_by_newest(albums, tracks),
        )
      }
    }
    |> promise.tap(fn(result) { dispatch(to_msg(result)) })
  }

  Nil
}

pub fn show_album(
  db: glindex.Database,
  album_id: String,
  to_msg: fn(Result(Album, TransactionError)) -> msg,
) -> Effect(msg) {
  use dispatch <- effect.from

  let tx = transaction.prepare(db, transaction.read_only)
  let #(tx, track_store) = transaction.store(tx, track_store())
  let #(tx, album_store) = transaction.store(tx, album_store())
  let #(tx, artist_store) = transaction.store(tx, artist_store())

  let track_albums_index = transaction.index(track_store, track_albums_index())

  {
    use tx <- promise.await(transaction.begin(tx))
    case tx {
      Error(error) -> promise.resolve(Error(error))
      Ok(tx) -> {
        use album <- promise.try_await(store.get(
          tx,
          album_store,
          glindex.Only(album_id),
        ))

        use tracks <- promise.try_await(index.get_all(
          tx,
          track_albums_index,
          glindex.Only(album_id),
          None,
        ))

        use tracks <- promise.try_await(load_albums_from_tracks(
          tx,
          album_store,
          tracks,
        ))

        use tracks <- promise.try_await(load_artists_from_tracks(
          tx,
          artist_store,
          tracks,
        ))

        load_artists_from_album(tx, artist_store, Album(..album, tracks:))
      }
    }
    |> promise.tap(fn(result) { dispatch(to_msg(result)) })
  }

  Nil
}

fn sort_albums_by_newest(
  albums: List(Album),
  tracks: List(Track),
) -> List(Album) {
  let latest_by_album =
    list.fold(tracks, dict.new(), fn(acc, track) {
      list.fold(track.albums, acc, fn(acc, album) {
        case dict.get(acc, album.id) {
          Ok(latest) ->
            case timestamp.compare(track.added_at, latest) {
              order.Gt -> dict.insert(acc, album.id, track.added_at)
              _ -> acc
            }
          Error(_) -> dict.insert(acc, album.id, track.added_at)
        }
      })
    })

  list.sort(albums, fn(a, b) {
    case dict.get(latest_by_album, a.id), dict.get(latest_by_album, b.id) {
      Error(_), Error(_) -> order.Eq
      Error(_), Ok(_) -> order.Lt
      Ok(_), Error(_) -> order.Gt
      Ok(a), Ok(b) -> timestamp.compare(b, a)
    }
  })
}

//! ARTIST ----------------------------------------------------------------------

pub fn dummy_artist(id: String) -> Artist {
  Artist(id:, name: "", tracks: [], albums: [])
}

type ArtistStore

fn artist_store() -> Store(ArtistStore, _, _, _) {
  glindex.store(
    name: "artists",
    to_value: fn(artist: Artist, _: Action) {
      glindex.object([
        #("id", glindex.string(artist.id)),
        #("name", glindex.string(artist.name)),
        #(
          "tracks",
          glindex.array(
            list.map(artist.tracks, fn(track) { glindex.string(track.id) }),
          ),
        ),
        #(
          "albums",
          glindex.array(
            list.map(artist.albums, fn(album) { glindex.string(album.id) }),
          ),
        ),
      ])
    },
    decoder: {
      use id <- decode.field("id", decode.string)
      use name <- decode.field("name", decode.string)
      use tracks <- decode.field("tracks", decode.list(decode.string))
      use albums <- decode.field("albums", decode.list(decode.string))
      decode.success(Artist(
        id:,
        name:,
        tracks: list.map(tracks, dummy_track),
        albums: list.map(albums, dummy_album),
      ))
    },
    to_key: fn(key: String) { glindex.string(key) },
    key_decoder: decode.string,
  )
}

pub fn load_artists_from_tracks(
  tx: Transaction(rw, upgrade),
  artist_store: TransactionStore(any, key_mode, Artist, String),
  tracks: List(Track),
) -> Promise(Result(List(Track), TransactionError)) {
  let artist_ids =
    tracks
    |> list.flat_map(fn(track) {
      list.map(track.artists, fn(artist) { artist.id })
    })
    |> list.unique

  promise.await_list(
    list.map(artist_ids, fn(id) {
      store.get(tx, artist_store, glindex.Only(id))
      |> promise.map(fn(result) {
        case result {
          Ok(artist) -> Ok(Some(artist))
          Error(transaction.NotFoundError) -> Ok(None)
          Error(error) -> Error(error)
        }
      })
    }),
  )
  |> promise.map(result.all)
  |> promise.map(
    result.map(_, fn(artists) {
      let artists_by_id =
        artists
        |> option.values
        |> list.map(fn(artist) { #(artist.id, artist) })
        |> dict.from_list

      list.map(tracks, fn(track) {
        Track(
          ..track,
          artists: list.map(track.artists, fn(artist) {
            dict.get(artists_by_id, artist.id) |> result.unwrap(artist)
          }),
        )
      })
    }),
  )
}

pub fn load_artists_from_album(
  tx: Transaction(rw, upgrade),
  artist_store: TransactionStore(any, key_mode, Artist, String),
  album: Album,
) -> Promise(Result(Album, TransactionError)) {
  promise.await_list(
    list.map(album.artists, fn(artist) {
      store.get(tx, artist_store, glindex.Only(artist.id))
      |> promise.map(fn(result) {
        case result {
          Ok(artist) -> Ok(Some(artist))
          Error(transaction.NotFoundError) -> Ok(None)
          Error(error) -> Error(error)
        }
      })
    }),
  )
  |> promise.map(result.all)
  |> promise.map(
    result.map(_, fn(artists) {
      Album(
        ..album,
        artists: list.filter_map(artists, fn(artist) {
          case artist {
            Some(artist) -> Ok(artist)
            None -> Error(Nil)
          }
        }),
      )
    }),
  )
}

pub fn load_artists_from_albums(
  tx: Transaction(rw, upgrade),
  artist_store: TransactionStore(any, key_mode, Artist, String),
  albums: List(Album),
) -> Promise(Result(List(Album), TransactionError)) {
  let artist_ids =
    albums
    |> list.flat_map(fn(album) {
      list.map(album.artists, fn(artist) { artist.id })
    })
    |> list.unique

  promise.await_list(
    list.map(artist_ids, fn(id) {
      store.get(tx, artist_store, glindex.Only(id))
      |> promise.map(fn(result) {
        case result {
          Ok(artist) -> Ok(Some(artist))
          Error(transaction.NotFoundError) -> Ok(None)
          Error(error) -> Error(error)
        }
      })
    }),
  )
  |> promise.map(result.all)
  |> promise.map(
    result.map(_, fn(artists) {
      let artists_by_id =
        artists
        |> option.values
        |> list.map(fn(artist) { #(artist.id, artist) })
        |> dict.from_list

      list.map(albums, fn(album) {
        Album(
          ..album,
          artists: list.map(album.artists, fn(artist) {
            dict.get(artists_by_id, artist.id) |> result.unwrap(artist)
          }),
        )
      })
    }),
  )
}

pub fn list_all_artists(
  db: glindex.Database,
  to_msg: fn(Result(List(Artist), TransactionError)) -> msg,
) -> Effect(msg) {
  use dispatch <- effect.from

  let tx = transaction.prepare(db, transaction.read_only)
  let #(tx, track_store) = transaction.store(tx, track_store())
  let #(tx, album_store) = transaction.store(tx, album_store())
  let #(tx, artist_store) = transaction.store(tx, artist_store())

  let track_added_at_index =
    transaction.index(track_store, track_added_at_index())

  {
    use tx <- promise.await(transaction.begin(tx))
    case tx {
      Error(error) -> promise.resolve(Error(error))
      Ok(tx) -> {
        use tracks <- promise.try_await(index.get_all(
          tx,
          track_added_at_index,
          glindex.All,
          None,
        ))
        use tracks <- promise.try_await(load_albums_from_tracks(
          tx,
          album_store,
          list.reverse(tracks),
        ))

        let artist_ids =
          tracks
          |> list.flat_map(fn(track) {
            list.flat_map(track.albums, fn(album) {
              list.map(album.artists, fn(artist) { artist.id })
            })
          })
          |> list.unique

        promise.await_list(
          list.map(artist_ids, fn(id) {
            store.get(tx, artist_store, glindex.Only(id))
            |> promise.map(fn(result) {
              case result {
                Ok(artist) -> Ok(Some(artist))
                Error(transaction.NotFoundError) -> Ok(None)
                Error(error) -> Error(error)
              }
            })
          }),
        )
        |> promise.map(result.all)
        |> promise.map(result.map(_, option.values))
      }
    }
    |> promise.tap(fn(result) { dispatch(to_msg(result)) })
  }

  Nil
}

pub fn load_tracks_from_albums(
  tx: Transaction(rw, upgrade),
  track_store: TransactionStore(any, key_mode, Track, String),
  albums: List(Album),
) -> Promise(Result(List(Album), TransactionError)) {
  let track_ids =
    albums
    |> list.flat_map(fn(album) {
      list.map(album.tracks, fn(track) { track.id })
    })
    |> list.unique

  promise.await_list(
    list.map(track_ids, fn(id) {
      store.get(tx, track_store, glindex.Only(id))
      |> promise.map(fn(result) {
        case result {
          Ok(track) -> Ok(Some(track))
          Error(transaction.NotFoundError) -> Ok(None)
          Error(error) -> Error(error)
        }
      })
    }),
  )
  |> promise.map(result.all)
  |> promise.map(
    result.map(_, fn(tracks) {
      let tracks_by_id =
        tracks
        |> option.values
        |> list.map(fn(track) { #(track.id, track) })
        |> dict.from_list

      list.map(albums, fn(album) {
        Album(
          ..album,
          tracks: list.map(album.tracks, fn(track) {
            dict.get(tracks_by_id, track.id) |> result.unwrap(track)
          }),
        )
      })
    }),
  )
}

pub fn show_artist(
  db: glindex.Database,
  artist_id: String,
  to_msg: fn(Result(Artist, TransactionError)) -> msg,
) -> Effect(msg) {
  use dispatch <- effect.from

  let tx = transaction.prepare(db, transaction.read_only)
  let #(tx, track_store) = transaction.store(tx, track_store())
  let #(tx, album_store) = transaction.store(tx, album_store())
  let #(tx, artist_store) = transaction.store(tx, artist_store())

  {
    use tx <- promise.await(transaction.begin(tx))
    case tx {
      Error(error) -> promise.resolve(Error(error))
      Ok(tx) -> {
        use artist <- promise.try_await(store.get(
          tx,
          artist_store,
          glindex.Only(artist_id),
        ))

        use all_albums <- promise.try_await(store.get_all(
          tx,
          album_store,
          glindex.All,
          None,
        ))

        use all_tracks <- promise.try_await(store.get_all(
          tx,
          track_store,
          glindex.All,
          None,
        ))

        let albums =
          list.filter(all_albums, fn(album) {
            list.any(album.artists, fn(album_artist) {
              album_artist.id == artist_id
            })
          })

        let album_ids = list.map(albums, fn(album) { album.id })

        let tracks =
          list.filter(all_tracks, fn(track) {
            list.any(track.artists, fn(track_artist) {
              track_artist.id == artist_id
            })
            || list.any(track.albums, fn(album) {
              list.contains(album_ids, album.id)
            })
          })

        use tracks <- promise.try_await(load_albums_from_tracks(
          tx,
          album_store,
          tracks,
        ))

        use tracks <- promise.try_await(load_artists_from_tracks(
          tx,
          artist_store,
          tracks,
        ))

        use albums <- promise.try_await(load_tracks_from_albums(
          tx,
          track_store,
          albums,
        ))

        use albums <- promise.map_try(load_artists_from_albums(
          tx,
          artist_store,
          albums,
        ))

        Ok(Artist(..artist, tracks:, albums:))
      }
    }
    |> promise.tap(fn(result) { dispatch(to_msg(result)) })
  }

  Nil
}

//! PLAYLIST --------------------------------------------------------------------

type PlaylistStore

fn playlist_store() -> Store(PlaylistStore, _, _, _) {
  glindex.store(
    name: "playlists",
    to_value: fn(playlist: Playlist, _: Action) {
      glindex.object([
        #("id", glindex.string(playlist.id)),
        #("name", glindex.string(playlist.name)),
        #("description", glindex.string(playlist.description)),
        #(
          "tracks",
          glindex.array(
            list.map(playlist.tracks, fn(track) { glindex.string(track.id) }),
          ),
        ),
      ])
    },
    decoder: {
      use id <- decode.field("id", decode.string)
      use name <- decode.field("name", decode.string)
      use description <- decode.optional_field("description", "", decode.string)
      use tracks <- decode.field("tracks", decode.list(decode.string))
      decode.success(Playlist(
        id:,
        name:,
        description:,
        tracks: list.map(tracks, dummy_track),
      ))
    },
    to_key: fn(key: String) { glindex.string(key) },
    key_decoder: decode.string,
  )
}

pub fn list_all_playlists(
  db: glindex.Database,
  to_msg: fn(Result(List(Playlist), TransactionError)) -> msg,
) -> Effect(msg) {
  use dispatch <- effect.from

  let tx = transaction.prepare(db, transaction.read_only)
  let #(tx, playlist_store) = transaction.store(tx, playlist_store())

  {
    use tx <- promise.await(transaction.begin(tx))
    case tx {
      Error(error) -> promise.resolve(Error(error))
      Ok(tx) -> {
        store.get_all(tx, playlist_store, glindex.All, None)
      }
    }
    |> promise.tap(fn(result) { dispatch(to_msg(result)) })
  }

  Nil
}

pub fn show_playlist(
  db: glindex.Database,
  playlist_id: String,
  to_msg: fn(Result(Playlist, TransactionError)) -> msg,
) -> Effect(msg) {
  use dispatch <- effect.from

  let tx = transaction.prepare(db, transaction.read_only)
  let #(tx, track_store) = transaction.store(tx, track_store())
  let #(tx, album_store) = transaction.store(tx, album_store())
  let #(tx, artist_store) = transaction.store(tx, artist_store())
  let #(tx, playlist_store) = transaction.store(tx, playlist_store())

  {
    use tx <- promise.await(transaction.begin(tx))
    case tx {
      Error(error) -> promise.resolve(Error(error))
      Ok(tx) -> {
        use playlist <- promise.try_await(store.get(
          tx,
          playlist_store,
          glindex.Only(playlist_id),
        ))

        use playlist <- promise.try_await(load_tracks_from_playlist(
          tx,
          track_store,
          playlist,
        ))

        use tracks <- promise.try_await(load_albums_from_tracks(
          tx,
          album_store,
          playlist.tracks,
        ))

        use tracks <- promise.map_try(load_artists_from_tracks(
          tx,
          artist_store,
          tracks,
        ))

        Ok(Playlist(..playlist, tracks:))
      }
    }
    |> promise.tap(fn(result) { dispatch(to_msg(result)) })
  }

  Nil
}

//! PLAYED TRACK ----------------------------------------------------------------

type PlayedTrackStore

fn played_track_store() -> Store(PlayedTrackStore, _, _, _) {
  glindex.store(
    name: "played_tracks",
    to_value: fn(played_track: PlayedTrack, _: Action) {
      glindex.object([
        #("internal_id", glindex.string(played_track.internal_id)),
        #("server_id", case played_track.server_id {
          Some(server_id) -> glindex.string(server_id)
          None -> glindex.string("")
        }),
        #("track_id", glindex.string(played_track.track_id)),
        #("started_at", glindex.timestamp(played_track.started_at)),
        #("finished_at", glindex.timestamp(played_track.finished_at)),
        #("begined_at", duration(played_track.begined_at)),
        #("ended_at", duration(played_track.ended_at)),
        #("shuffle", glindex.bool(played_track.shuffle)),
        #("track_ended", glindex.bool(played_track.track_ended)),
        #("track_duration", duration(played_track.track_duration)),
      ])
    },
    decoder: {
      use internal_id <- decode.field("internal_id", decode.string)
      use server_id <- decode.field("server_id", decode.string)
      use track_id <- decode.field("track_id", decode.string)
      use started_at <- decode.field("started_at", glindex.timestamp_decoder())
      use finished_at <- decode.field(
        "finished_at",
        glindex.timestamp_decoder(),
      )
      use begined_at <- decode.field("begined_at", duration_decoder())
      use ended_at <- decode.field("ended_at", duration_decoder())
      use shuffle <- decode.field("shuffle", decode.bool)
      use track_ended <- decode.field("track_ended", decode.bool)
      use track_duration <- decode.field("track_duration", duration_decoder())
      decode.success(PlayedTrack(
        internal_id:,
        server_id: case server_id {
          "" -> None
          server_id -> Some(server_id)
        },
        track_id:,
        started_at:,
        finished_at:,
        begined_at:,
        ended_at:,
        shuffle:,
        track_ended:,
        track_duration:,
      ))
    },
    to_key: fn(key: #(String, String)) {
      glindex.array([glindex.string(key.0), glindex.string(key.1)])
    },
    key_decoder: {
      use internal_id <- decode.field(0, decode.string)
      use server_id <- decode.field(1, decode.string)
      decode.success(#(internal_id, server_id))
    },
  )
}

fn played_track_server_id_index() -> Index(PlayedTrackStore, _, _, _) {
  glindex.index(
    name: "server_id",
    to_index_key: fn(key) { glindex.string(key) },
    index_key_decoder: decode.string,
  )
}

//! SYNC ------------------------------------------------------------------------

fn batched_put(
  tx: Transaction(ReadWrite, upgrade),
  target: TransactionStore(any, InlineKey, t, k),
  values: List(t),
) -> Promise(Result(Nil, TransactionError)) {
  list.sized_chunk(values, 2000)
  |> list.fold(promise.resolve(Ok(Nil)), fn(previous, batch) {
    use _ <- promise.try_await(previous)

    promise.await_list(list.map(batch, store.put(tx, target, _)))
    |> promise.map(result.all)
    |> promise.map(result.replace(_, Nil))
  })
}

pub fn get_last_sync(db: glindex.Database) -> Promise(Option(Timestamp)) {
  let tx = transaction.prepare(db, transaction.read_only)
  let #(tx, meta_store) = transaction.store(tx, meta_store())
  use tx <- promise.await(transaction.begin(tx))
  case tx {
    Error(_) -> promise.resolve(None)
    Ok(tx) -> {
      use meta <- promise.map(store.get(
        tx,
        meta_store,
        glindex.Only("last_sync"),
      ))

      case meta {
        Ok(meta) ->
          case timestamp.parse_rfc3339(meta.value) {
            Ok(value) -> Some(value)
            Error(_) -> None
          }
        Error(_) -> None
      }
    }
  }
}

pub fn store_full_sync(
  db: glindex.Database,
  tracks tracks: List(Track),
  albums albums: List(Album),
  artists artists: List(Artist),
  playlists playlists: List(Playlist),
  played_tracks played_tracks: List(PlayedTrack),
  date date: Timestamp,
) -> Promise(Result(Nil, Nil)) {
  let tx = transaction.prepare(db, transaction.read_write)
  let #(tx, meta_store) = transaction.store(tx, meta_store())
  let #(tx, track_store) = transaction.store(tx, track_store())
  let #(tx, album_store) = transaction.store(tx, album_store())
  let #(tx, artist_store) = transaction.store(tx, artist_store())
  let #(tx, playlist_store) = transaction.store(tx, playlist_store())
  let #(tx, played_track_store) = transaction.store(tx, played_track_store())

  let played_track_server_id_index =
    transaction.index(played_track_store, played_track_server_id_index())

  use tx <- promise.await(transaction.begin(tx))

  case tx {
    Error(_) -> promise.resolve(Error(Nil))
    Ok(tx) ->
      {
        use _ <- promise.try_await(store.clear(tx, track_store))
        use _ <- promise.try_await(store.clear(tx, album_store))
        use _ <- promise.try_await(store.clear(tx, artist_store))
        use _ <- promise.try_await(store.clear(tx, playlist_store))
        use unsynced_played_tracks <- promise.try_await(index.get_all(
          tx,
          played_track_server_id_index,
          glindex.Only(""),
          None,
        ))
        use _ <- promise.try_await(store.clear(tx, played_track_store))
        use _ <- promise.try_await(batched_put(
          tx,
          played_track_store,
          unsynced_played_tracks,
        ))

        use _ <- promise.try_await(batched_put(tx, track_store, tracks))
        use _ <- promise.try_await(batched_put(tx, album_store, albums))
        use _ <- promise.try_await(batched_put(tx, artist_store, artists))
        use _ <- promise.try_await(batched_put(tx, playlist_store, playlists))
        use _ <- promise.try_await(batched_put(
          tx,
          played_track_store,
          played_tracks,
        ))
        use _ <- promise.try_await(store.put(
          tx,
          meta_store,
          Meta("last_sync", timestamp.to_rfc3339(date, calendar.utc_offset)),
        ))

        promise.resolve(Ok(Nil))
      }
      |> promise.map(result.replace_error(_, Nil))
  }
}

pub fn store_partial_sync(
  db: glindex.Database,
  last_sync last_sync: Timestamp,
  new_tracks new_tracks: List(Track),
  new_albums new_albums: List(Album),
  new_artists new_artists: List(Artist),
  new_playlists new_playlists: List(Playlist),
  new_played_tracks new_played_tracks: List(PlayedTrack),
  deleted_tracks deleted_tracks: List(String),
  deleted_albums deleted_albums: List(String),
  deleted_artists deleted_artists: List(String),
  deleted_playlists deleted_playlists: List(String),
  deleted_played_tracks deleted_played_tracks: List(String),
  date date: Timestamp,
) -> Promise(Result(Nil, Nil)) {
  let tx = transaction.prepare(db, transaction.read_write)
  let #(tx, meta_store) = transaction.store(tx, meta_store())
  let #(tx, track_store) = transaction.store(tx, track_store())
  let #(tx, album_store) = transaction.store(tx, album_store())
  let #(tx, artist_store) = transaction.store(tx, artist_store())
  let #(tx, playlist_store) = transaction.store(tx, playlist_store())
  let #(tx, played_track_store) = transaction.store(tx, played_track_store())

  let played_track_server_id_index =
    transaction.index(played_track_store, played_track_server_id_index())

  use tx <- promise.await(transaction.begin(tx))

  case tx {
    Error(_) -> promise.resolve(Error(Nil))
    Ok(tx) -> {
      use meta <- promise.await(store.get(
        tx,
        meta_store,
        glindex.Only("last_sync"),
      ))

      let current_sync = case meta {
        Ok(meta) ->
          case timestamp.parse_rfc3339(meta.value) {
            Ok(value) -> Some(value)
            Error(_) -> None
          }
        Error(_) -> None
      }

      case current_sync == Some(last_sync) {
        False -> promise.resolve(Error(Nil))
        True ->
          {
            use _ <- promise.try_await(batched_put(tx, track_store, new_tracks))
            use _ <- promise.try_await(batched_put(tx, album_store, new_albums))
            use _ <- promise.try_await(batched_put(
              tx,
              artist_store,
              new_artists,
            ))
            use _ <- promise.try_await(batched_put(
              tx,
              playlist_store,
              new_playlists,
            ))
            use _ <- promise.try_await(batched_put(
              tx,
              played_track_store,
              new_played_tracks,
            ))

            use _ <- promise.try_await(
              promise.await_list(
                list.map(deleted_tracks, fn(id) {
                  store.delete(tx, track_store, glindex.Only(id))
                }),
              )
              |> promise.map(result.all),
            )
            use _ <- promise.try_await(
              promise.await_list(
                list.map(deleted_albums, fn(id) {
                  store.delete(tx, album_store, glindex.Only(id))
                }),
              )
              |> promise.map(result.all),
            )
            use _ <- promise.try_await(
              promise.await_list(
                list.map(deleted_artists, fn(id) {
                  store.delete(tx, artist_store, glindex.Only(id))
                }),
              )
              |> promise.map(result.all),
            )
            use _ <- promise.try_await(
              promise.await_list(
                list.map(deleted_playlists, fn(id) {
                  store.delete(tx, playlist_store, glindex.Only(id))
                }),
              )
              |> promise.map(result.all),
            )
            use _ <- promise.try_await(
              promise.await_list(
                list.map(deleted_played_tracks, fn(server_id) {
                  use keys <- promise.try_await(index.get_all_keys(
                    tx,
                    played_track_server_id_index,
                    glindex.Only(server_id),
                    None,
                  ))

                  promise.await_list(
                    list.map(keys, fn(key) {
                      store.delete(tx, played_track_store, glindex.Only(key))
                    }),
                  )
                  |> promise.map(result.all)
                }),
              )
              |> promise.map(result.all),
            )

            store.put(
              tx,
              meta_store,
              Meta("last_sync", timestamp.to_rfc3339(date, calendar.utc_offset)),
            )
          }
          |> promise.map(result.replace_error(_, Nil))
          |> promise.map(result.replace(_, Nil))
      }
    }
  }
}
