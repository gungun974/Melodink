import client/component/scroll_component
import client/context.{type Context}
import client/database
import client/entity.{type Album, type Track, Album}
import client/helper
import client/icon
import client/navigate
import client/player.{AlbumSource}
import client/view/app_bar_view
import client/view/image_view
import client/view/link_view
import client/view/tracks_list_view
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/order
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
    album: Option(Album),
    tracks: iv.Array(Track),
    virtual_list: scroll_component.VirtualList,
  )
}

pub fn init(
  ctx: Context,
  album_id: String,
) -> #(Model, Effect(Msg), Option(player.Command)) {
  #(
    Model(
      album: None,
      tracks: iv.new(),
      virtual_list: scroll_component.new_virtual_list(),
    ),
    database.show_album(ctx.db, album_id, DatabaseReturnedAlbum),
    None,
  )
}

//! UPDATE ----------------------------------------------------------------------

pub type Msg {
  UserClickedBack

  DatabaseReturnedAlbum(Result(Album, TransactionError))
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

    DatabaseReturnedAlbum(Ok(album)) -> {
      #(
        Model(
          ..model,
          album: Some(album),
          tracks: album.tracks
            |> list.sort(fn(a, b) {
              int.compare(a.disc_number, b.disc_number)
              |> order.break_tie(int.compare(a.track_number, b.track_number))
              |> order.break_tie(string.compare(a.title, b.title))
            })
            |> iv.from_list,
        ),
        effect.none(),
        None,
      )
    }
    DatabaseReturnedAlbum(_) -> todo
    VirtualListUpdated(virtual_list) -> #(
      Model(..model, virtual_list:),
      effect.none(),
      None,
    )
    UserLoadedTracks(_track, index:) -> {
      case model.album {
        None -> #(model, effect.none(), None)
        Some(album) -> #(
          model,
          effect.none(),
          Some(player.LoadTracks(
            source: AlbumSource(
              Album(..album, tracks: model.tracks |> iv.to_list()),
            ),
            start_at: index,
          )),
        )
      }
    }
    UserClickedStart -> {
      case model.album {
        None -> #(model, effect.none(), None)
        Some(album) -> #(
          model,
          effect.none(),
          Some(
            player.LoadTracks(
              source: AlbumSource(
                Album(..album, tracks: model.tracks |> iv.to_list()),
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
  case model.album {
    None -> element.none()
    Some(album) -> {
      let modules = [
        tracks_list_view.Index(show_track_number: True, offset: 0),
        tracks_list_view.Title(show_cover: False),
        tracks_list_view.LastPlayed,
        tracks_list_view.PlayedCount,
        tracks_list_view.Quality,
        tracks_list_view.Duration,
        tracks_list_view.MoreActions(fn(_, _) { todo }),
      ]

      let is_same_source = case player.source(ctx.player) {
        Some(AlbumSource(source)) -> source.id == album.id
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
              url: "/album/" <> album.id <> "/cover",
              attributes: [attribute.class("h-64 w-64 shrink-0 object-contain")],
            ),
            html.div(
              [attribute.class("flex h-64 min-w-0 flex-1 flex-col text-white")],
              [
                html.p([attribute.class("text-base-medium leading-[normal]")], [
                  html.text("Album"),
                ]),
                html.h1(
                  [attribute.class("text-5xl-semibold leading-[normal]")],
                  [html.text(album.name)],
                ),
                html.p([attribute.class("text-sm leading-[normal] italic")], [
                  html.text(
                    [
                      t.general__track_nb(ctx.locale, list.length(album.tracks)),
                      album.tracks
                        |> list.filter_map(fn(track) {
                          option.to_result(track.year, Nil)
                        })
                        |> list.unique
                        |> list.sort(int.compare)
                        |> list.fold([], fn(ranges, year) {
                          case ranges {
                            [#(start, end), ..rest] if year == end + 1 -> [
                              #(start, year),
                              ..rest
                            ]
                            _ -> [#(year, year), ..ranges]
                          }
                        })
                        |> list.reverse
                        |> list.map(fn(range) {
                          case range.0 == range.1 {
                            True -> int.to_string(range.0)
                            False ->
                              int.to_string(range.0)
                              <> "-"
                              <> int.to_string(range.1)
                          }
                        })
                        |> string.join(", "),
                      album.tracks
                        |> list.fold(duration.seconds(0), fn(sum, track) {
                          duration.add(sum, track.duration)
                        })
                        |> helper.duration_to_human(ctx.locale, _),
                    ]
                    |> list.filter(fn(part) { part != "" })
                    |> string.join(" • "),
                  ),
                ]),
                html.div([attribute.class("mt-2 flex-1")], []),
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
                  link_view.artists(album.artists, [
                    attribute.class(
                      "text-sm-medium truncate pl-3 leading-[normal]",
                    ),
                  ]),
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
