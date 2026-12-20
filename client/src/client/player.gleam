import client/entity.{type Album, type Artist, type Playlist, type Track}
import client/moment.{type Moment}
import client/native
import gleam/float
import gleam/javascript/promise
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/time/duration.{type Duration}
import lustre/effect.{type Effect}

//! MAIN ------------------------------------------------------------------------

pub fn is_paused(player: Player) -> Bool {
  player.paused
}

pub fn shuffle(player: Player) -> ShuffleMode {
  player.shuffle
}

pub fn loop(player: Player) -> LoopMode {
  player.loop
}

pub fn playback(player: Player) -> Playback {
  player.playback
}

pub fn current_track(player: Player) -> Option(Track) {
  case player.previous {
    [current, ..] -> Some(current)
    _ -> None
  }
}

pub fn source(player: Player) -> Option(Source) {
  player.source
}

fn split_tracks(
  list tracks: List(Track),
  at index: Int,
) -> #(List(Track), List(Track)) {
  split_tracks_loop(tracks, index, [])
}

fn split_tracks_loop(
  tracks: List(Track),
  n: Int,
  taken: List(Track),
) -> #(List(Track), List(Track)) {
  case n < 0 {
    True -> #(taken, tracks)
    False ->
      case tracks {
        [] -> #(list.reverse(taken), [])
        [first, ..rest] -> split_tracks_loop(rest, n - 1, [first, ..taken])
      }
  }
}

//! MODEL -----------------------------------------------------------------------

pub type Playback {
  Playing(position: Duration, started_at: Moment)
  Paused(position: Duration)
}

pub opaque type Player {
  Player(
    server_url: String,
    media_token: Option(String),
    source: Option(Source),
    previous: List(Track),
    queue: List(Track),
    next: List(Track),
    paused: Bool,
    playback: Playback,
    shuffle: ShuffleMode,
    loop: LoopMode,
  )
}

pub fn init(
  server_url: String,
  media_token: Option(String),
) -> #(Player, Effect(Msg)) {
  #(
    Player(
      server_url:,
      media_token:,
      source: None,
      previous: [],
      queue: [],
      next: [],
      paused: True,
      playback: Paused(position: duration.seconds(0)),
      shuffle: NoShuffle,
      loop: NoLoop,
    ),
    effect.from(fn(dispatch) {
      native.player_on_next_track(fn() { dispatch(PlayerChangedTrack) })
      native.player_on_changed_state(fn(state) {
        dispatch(PlayerChangedState(state))
      })
    }),
  )
}

//! UPDATE ----------------------------------------------------------------------

pub type LoopMode {
  NoLoop
  OneLoop
  AllLoop
}

pub type ShuffleMode {
  NoShuffle
  Shuffle
}

pub type Source {
  TracksSource(List(Track))
  AlbumSource(Album)
  ArtistSource(Artist)
  PlaylistSource(Playlist)
}

pub type Command {
  Play
  Pause

  Seek(Duration)

  SkipToPrevious
  SkipToNext

  SetLoopMode(LoopMode)
  SetShuffleMode(ShuffleMode)

  SetVolume(Float)

  LoadTracks(source: Source, start_at: Int)
  AddTrackToQueue(Track)
  AddTracksToQueue(List(Track))
  SetQueueAndNext(queue: List(Track), next: List(Track))
  ClearQueue
}

pub fn command(player: Player, command: Command) -> #(Player, Effect(Msg)) {
  case command {
    Play -> #(
      player,
      effect.from(fn(_) {
        native.player_play()
        Nil
      }),
    )
    Pause -> #(
      player,
      effect.from(fn(_) {
        native.player_pause()
        Nil
      }),
    )

    Seek(duration) -> #(
      Player(..player, playback: Paused(position: duration)),
      effect.from(fn(_) {
        native.player_seek(duration.to_seconds(duration))
        Nil
      }),
    )

    SkipToPrevious ->
      case player.previous {
        [] -> #(player, effect.none())
        [current, ..previous] -> {
          let player =
            Player(..player, previous:, next: [current, ..player.next])

          #(
            player,
            effect.from(fn(_) {
              native.player_skip_to_previous()
              |> promise.await(fn(_) { sync_player_audios(player) })
              Nil
            }),
          )
        }
      }
    SkipToNext ->
      case player.next {
        [] -> #(player, effect.none())
        [current, ..next] -> {
          let player =
            Player(..player, previous: [current, ..player.previous], next:)

          #(
            player,
            effect.from(fn(_) {
              native.player_skip_to_next()
              |> promise.await(fn(_) { sync_player_audios(player) })
              Nil
            }),
          )
        }
      }

    SetLoopMode(mode) -> #(Player(..player, loop: mode), effect.none())
    SetShuffleMode(mode) -> #(Player(..player, shuffle: mode), effect.none())

    SetVolume(_) -> todo

    LoadTracks(source:, start_at:) -> {
      let tracks = case source {
        TracksSource(tracks) -> tracks
        AlbumSource(album) -> album.tracks
        ArtistSource(artist) -> artist.tracks
        PlaylistSource(playlist) -> playlist.tracks
      }

      let #(previous, next) = split_tracks(tracks, start_at)

      let player = Player(..player, source: Some(source), previous:, next:)

      #(
        player,
        effect.from(fn(_) {
          sync_player_audios(player)
          |> promise.await(fn(_) { native.player_play() })
          Nil
        }),
      )
    }
    AddTrackToQueue(_) -> todo
    AddTracksToQueue(_) -> todo
    SetQueueAndNext(queue:, next:) -> todo
    ClearQueue -> todo
  }
}

pub opaque type Msg {
  PlayerChangedTrack
  PlayerChangedState(native.PlayerState)
}

pub fn update(player: Player, msg: Msg) -> #(Player, Effect(Msg)) {
  case msg {
    PlayerChangedState(state) -> {
      let position =
        duration.milliseconds(float.truncate(state.position *. 1000.0))

      #(
        Player(
          ..player,
          paused: !state.playing,
          playback: case state.playing, state.processing_state {
            True, native.Ready -> Playing(position:, started_at: moment.now())
            _, _ -> Paused(position:)
          },
        ),
        effect.none(),
      )
    }
    PlayerChangedTrack -> {
      case player.queue, player.next {
        [current, ..queue], _ -> {
          let player =
            Player(..player, previous: [current, ..player.previous], queue:)

          #(
            player,
            effect.from(fn(_) {
              sync_player_audios(player)
              Nil
            }),
          )
        }
        _, [current, ..next] -> {
          let player =
            Player(..player, previous: [current, ..player.previous], next:)

          #(
            player,
            effect.from(fn(_) {
              sync_player_audios(player)
              Nil
            }),
          )
        }
        _, _ -> #(player, effect.none())
      }
    }
  }
}

fn sync_player_audios(player: Player) {
  let #(current_audio, previous_audio) = case player.previous {
    [] -> #(None, None)
    [current] -> #(
      Some(native.Audio(id: current.id, audio_hash: current.audio_hash)),
      None,
    )
    [current, previous, ..] -> #(
      Some(native.Audio(id: current.id, audio_hash: current.audio_hash)),
      Some(native.Audio(id: previous.id, audio_hash: previous.audio_hash)),
    )
  }

  native.player_set_audios(
    server_url: player.server_url,
    media_token: player.media_token |> option.unwrap(""),
    previous_audio:,
    current_audio:,
    next_audios: list.append(
      list.map(player.queue, fn(track) {
        native.Audio(id: track.id, audio_hash: track.audio_hash)
      }),
      list.map(player.next |> list.take(15), fn(track) {
        native.Audio(id: track.id, audio_hash: track.audio_hash)
      }),
    )
      |> list.take(15),
  )
}
