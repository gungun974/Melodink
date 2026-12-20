import client/component/scroll_component
import client/context.{type Context}
import client/database
import client/entity.{type Album, type Artist}
import client/helper
import client/icon
import client/navigate
import client/player.{ArtistSource}
import client/route
import client/view/app_bar_view
import client/view/image_view
import client/view/link_view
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
    artist: Option(Artist),
    albums: iv.Array(Album),
    virtual_grid: scroll_component.VirtualGrid,
  )
}

pub fn init(
  ctx: Context,
  artist_id: String,
) -> #(Model, Effect(Msg), Option(player.Command)) {
  #(
    Model(
      artist: None,
      albums: iv.new(),
      virtual_grid: scroll_component.new_virtual_grid(),
    ),
    database.show_artist(ctx.db, artist_id, DatabaseReturnedArtist),
    None,
  )
}

//! UPDATE ----------------------------------------------------------------------

pub type Msg {
  UserClickedBack

  DatabaseReturnedArtist(Result(Artist, TransactionError))
  VirtualGridUpdated(scroll_component.VirtualGrid)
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

    DatabaseReturnedArtist(Ok(artist)) -> {
      #(
        Model(
          ..model,
          artist: Some(artist),
          albums: artist.albums
            |> iv.from_list,
        ),
        effect.none(),
        None,
      )
    }
    DatabaseReturnedArtist(_) -> todo
    VirtualGridUpdated(virtual_grid) -> #(
      Model(..model, virtual_grid:),
      effect.none(),
      None,
    )
    UserClickedStart -> {
      case model.artist {
        None -> #(model, effect.none(), None)
        Some(artist) -> #(
          model,
          effect.none(),
          Some(
            player.LoadTracks(
              source: ArtistSource(artist),
              start_at: case player.shuffle(ctx.player) {
                player.NoShuffle -> 0
                player.Shuffle -> list.length(artist.tracks) |> int.random()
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
  case model.artist {
    None -> element.none()
    Some(artist) -> {
      let is_same_source = case player.source(ctx.player) {
        Some(ArtistSource(source)) -> source.id == artist.id
        _ -> False
      }

      html.div([attribute.class("flex min-h-0 flex-1 flex-col")], [
        app_bar_view.element(
          title: "",
          back: Some(UserClickedBack),
          children: [],
        ),
        scroll_component.element([attribute.class("min-h-0 flex-1 px-6")], [
          html.div([attribute.class("flex gap-4 pt-6")], [
            image_view.network(
              ctx,
              url: "/artist/" <> artist.id <> "/cover",
              attributes: [attribute.class("h-64 w-64 shrink-0 object-contain")],
            ),
            html.div(
              [attribute.class("flex h-64 min-w-0 flex-1 flex-col text-white")],
              [
                html.p([attribute.class("text-base-medium leading-[normal]")], [
                  html.text("Artist"),
                ]),
                html.h1(
                  [attribute.class("text-5xl-semibold leading-[normal]")],
                  [html.text(artist.name)],
                ),
                html.p([attribute.class("text-sm leading-[normal] italic")], [
                  html.text(
                    [
                      t.general__track_nb(
                        ctx.locale,
                        list.length(artist.tracks),
                      ),
                      artist.tracks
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
                ]),
              ],
            ),
          ]),
          case iv.size(model.albums) {
            0 -> element.none()
            _ ->
              html.h2(
                [
                  attribute.class(
                    "text-4xl-medium pt-2 pb-2 leading-[normal] text-white",
                  ),
                ],
                [html.text(t.general__albums(ctx.locale))],
              )
          },
          scroll_component.virtual_grid(
            model.virtual_grid,
            VirtualGridUpdated,
            array: model.albums,
            max_cell_width: 200.0,
            gap_x: 16.0,
            gap_y: 16.0,
            ratio: 200.0 /. 262.0,
            view: fn(_, album, size) {
              #(
                album.id,
                html.a(
                  [
                    attribute.class("flex flex-col hover:bg-white/4"),
                    size,
                    route.href(route.ShowAlbum(album.id)),
                  ],
                  [
                    image_view.network(
                      ctx,
                      url: "/album/" <> album.id <> "/cover/medium",
                      attributes: [
                        attribute.class("flex-1 object-contain object-bottom"),
                      ],
                    ),
                    html.h2(
                      [attribute.class("mt-2 truncate text-base text-white")],
                      [
                        html.text(album.name),
                      ],
                    ),
                    link_view.artists(album.artists, [
                      attribute.class("mt-1 truncate text-sm text-[#bdbdbd]"),
                    ]),
                  ],
                ),
              )
            },
          ),
        ]),
      ])
    }
  }
}
