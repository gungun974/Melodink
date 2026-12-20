import client/component/scroll_component
import client/context.{type Context}
import client/database
import client/entity.{type Playlist, type Track, Playlist}
import client/helper
import client/icon
import client/navigate
import client/player.{PlaylistSource}
import client/view/app_bar_view
import client/view/image_view
import client/view/tracks_list_view
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/string
import gleam/time/duration
import glindex/transaction.{type TransactionError}
import iv
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event
import t

//! MODEL -----------------------------------------------------------------------

pub opaque type Model {
  Model(
    playlist: Option(Playlist),
    tracks: iv.Array(Track),
    virtual_list: scroll_component.VirtualList,
  )
}

pub fn init(
  ctx: Context,
  playlist_id: String,
) -> #(Model, Effect(Msg), Option(player.Command)) {
  #(
    Model(
      playlist: None,
      tracks: iv.new(),
      virtual_list: scroll_component.new_virtual_list(),
    ),
    database.show_playlist(ctx.db, playlist_id, DatabaseReturnedPlaylist),
    None,
  )
}

//! UPDATE ----------------------------------------------------------------------

pub type Msg {
  UserClickedBack

  DatabaseReturnedPlaylist(Result(Playlist, TransactionError))
  VirtualListUpdated(scroll_component.VirtualList)
  UserLoadedTracks(index: Int, track: Track)
  UserClickedStart
  UserClickedPlay
  UserClickedPause
  UserClickedShuffle
}

pub fn update(
  ctx: Context,
  model: Model,
  msg: Msg,
) -> #(Model, Effect(Msg), Option(player.Command)) {
  case msg {
    UserClickedBack -> #(model, navigate.back(1), None)

    DatabaseReturnedPlaylist(Ok(playlist)) -> {
      #(
        Model(
          ..model,
          playlist: Some(playlist),
          tracks: iv.from_list(playlist.tracks),
        ),
        effect.none(),
        None,
      )
    }
    DatabaseReturnedPlaylist(_) -> todo
    VirtualListUpdated(virtual_list) -> #(
      Model(..model, virtual_list:),
      effect.none(),
      None,
    )
    UserLoadedTracks(_track, index:) -> {
      case model.playlist {
        None -> #(model, effect.none(), None)
        Some(playlist) -> #(
          model,
          effect.none(),
          Some(player.LoadTracks(
            source: PlaylistSource(
              Playlist(..playlist, tracks: model.tracks |> iv.to_list()),
            ),
            start_at: index,
          )),
        )
      }
    }
    UserClickedStart -> {
      case model.playlist {
        None -> #(model, effect.none(), None)
        Some(playlist) -> #(
          model,
          effect.none(),
          Some(
            player.LoadTracks(
              source: PlaylistSource(
                Playlist(..playlist, tracks: model.tracks |> iv.to_list()),
              ),
              start_at: case player.shuffle(ctx.player) {
                player.NoShuffle -> 0
                player.Shuffle -> iv.size(model.tracks) |> int.random()
              },
            ),
          ),
        )
      }
    }
    UserClickedPlay -> #(model, effect.none(), Some(player.Play))
    UserClickedPause -> #(model, effect.none(), Some(player.Pause))
    UserClickedShuffle -> #(
      model,
      effect.none(),
      Some(
        player.SetShuffleMode(case player.shuffle(ctx.player) {
          player.NoShuffle -> player.Shuffle
          player.Shuffle -> player.NoShuffle
        }),
      ),
    )
  }
}

//! VIEW ------------------------------------------------------------------------

pub fn view(ctx: Context, model: Model) -> Element(Msg) {
  case model.playlist {
    None -> element.none()
    Some(playlist) -> {
      let modules = [
        tracks_list_view.Index(show_track_number: False, offset: 1),
        tracks_list_view.Title(show_cover: True),
        tracks_list_view.Album,
        tracks_list_view.LastPlayed,
        tracks_list_view.PlayedCount,
        tracks_list_view.Quality,
        tracks_list_view.Duration,
        tracks_list_view.MoreActions(fn(_, _) { todo }),
      ]

      let is_same_source = case player.source(ctx.player) {
        Some(PlaylistSource(source)) -> source.id == playlist.id
        _ -> False
      }

      html.div([attribute.class("flex min-h-0 flex-1 flex-col")], [
        app_bar_view.element(
          title: "",
          back: Some(UserClickedBack),
          children: [],
        ),
        scroll_component.element([attribute.class("min-h-0 flex-1 px-6")], [
          html.div([attribute.class("flex gap-4 pt-6 pb-4")], [
            image_view.network(
              ctx,
              url: "/playlist/" <> playlist.id <> "/cover",
              attributes: [attribute.class("h-64 w-64 shrink-0 object-contain")],
            ),
            html.div(
              [attribute.class("flex h-64 min-w-0 flex-1 flex-col text-white")],
              [
                html.p([attribute.class("text-base-medium leading-[normal]")], [
                  html.text("Playlist"),
                ]),
                html.h1(
                  [attribute.class("text-5xl-semibold leading-[normal]")],
                  [html.text(playlist.name)],
                ),
                html.p([attribute.class("text-sm leading-[normal] italic")], [
                  html.text(
                    [
                      t.general__track_nb(
                        ctx.locale,
                        list.length(playlist.tracks),
                      ),
                      playlist.tracks
                        |> list.fold(duration.seconds(0), fn(sum, track) {
                          duration.add(sum, track.duration)
                        })
                        |> helper.duration_to_human(ctx.locale, _),
                    ]
                    |> list.filter(fn(part) { part != "" })
                    |> string.join(" • "),
                  ),
                ]),
                html.p(
                  [
                    attribute.class(
                      "mt-2 flex-1 text-sm leading-[normal] italic",
                    ),
                  ],
                  [
                    html.text(playlist.description),
                  ],
                ),
                html.div([attribute.class("flex items-center")], [
                  html.button(
                    [
                      attribute.class(
                        "bg-button mr-2 flex h-12 w-12 items-center justify-center rounded-full",
                      ),
                      event.on_click(
                        case player.is_paused(ctx.player), is_same_source {
                          _, False -> UserClickedStart
                          True, _ -> UserClickedPlay
                          False, _ -> UserClickedPause
                        },
                      ),
                    ],
                    [
                      case player.is_paused(ctx.player), is_same_source {
                        False, True ->
                          icon.media_playback_pause([attribute.class("h-8 w-8")])
                        _, _ ->
                          icon.media_playback_start([attribute.class("h-8 w-8")])
                      },
                    ],
                  ),
                  html.button(
                    [
                      attribute.class("cursor-pointer p-2"),
                      event.on_click(UserClickedShuffle),
                      case player.shuffle(ctx.player) {
                        player.NoShuffle -> attribute.none()
                        player.Shuffle -> attribute.class("text-primary")
                      },
                    ],
                    [
                      icon.media_playlist_shuffle([attribute.class("h-6 w-6")]),
                    ],
                  ),
                ]),
              ],
            ),
          ]),

          tracks_list_view.header(ctx, modules:),
          tracks_list_view.rows(
            ctx,
            model.virtual_list,
            VirtualListUpdated,
            modules:,
            tracks: model.tracks,
            on_load_tracks: UserLoadedTracks,
            on_play: UserClickedPlay,
            on_pause: UserClickedPause,
          ),
        ]),
      ])
    }
  }
}
