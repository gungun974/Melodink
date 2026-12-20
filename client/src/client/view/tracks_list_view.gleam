import client/component/scroll_component.{type VirtualList}
import client/context.{type Context}
import client/entity.{type Track}
import client/helper
import client/icon
import client/player
import client/view/image_view
import client/view/link_view
import gleam/float
import gleam/int
import gleam/list
import gleam/option.{None, Some}
import gleam/string
import iv
import lustre/attribute.{type Attribute}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event
import t

pub type Module(msg) {
  Index(show_track_number: Bool, offset: Int)
  Title(show_cover: Bool)
  Album
  LastPlayed
  PlayedCount
  DateAdded
  Quality
  Duration
  Score
  MoreActions(fn(Int, Track) -> msg)
  Reordable(fn(Int, Track) -> msg)
  Remove(fn(Int, Track) -> msg)
}

fn module_size(module: Module(msg)) -> #(Int, Int, Int) {
  case module {
    Index(..) -> #(0, 28, 24)
    Title(_) -> #(0, 0, 24)
    Album -> #(0, 0, 4)
    LastPlayed -> #(4, 112, 4)
    PlayedCount -> #(4, 48, 12)
    DateAdded -> #(4, 96, 4)
    Quality -> #(4, 128, 4)
    Duration -> #(4, 60, 8)
    Score -> #(0, 48, 4)
    MoreActions(_) -> #(0, 72, 4)
    Reordable(_) -> #(4, 72, 4)
    Remove(_) -> #(16, 24, 4)
  }
}

fn module_width(size: #(Int, Int, Int)) -> String {
  int.to_string(size.0 + size.1 + size.2) <> "px"
}

pub fn header(
  ctx: Context,
  modules modules: List(Module(msg)),
) -> Element(msg) {
  html.div(
    [
      attribute.class("app-background sticky top-0 text-white"),
    ],
    [
      html.div(
        [
          attribute.class(
            "flex h-10 flex-1 items-center rounded-t-lg bg-black/8",
          ),
        ],
        list.map(modules, fn(module) {
          let raw_size = module_size(module)
          let size =
            attribute.styles([
              #("padding-left", int.to_string(raw_size.0) <> "px"),
              #("width", module_width(raw_size)),
              #("padding-right", int.to_string(raw_size.2) <> "px"),
            ])

          case module {
            Index(..) ->
              html.div(
                [attribute.class("text-sm-semibold shrink-0 text-end"), size],
                [html.text("#")],
              )
            Title(_) ->
              html.div(
                [
                  attribute.class("flex flex-1"),
                  attribute.styles([
                    #("padding-left", int.to_string(raw_size.0) <> "px"),
                    #("padding-right", int.to_string(raw_size.2) <> "px"),
                  ]),
                ],
                [
                  html.div([attribute.class("text-sm-semibold pl-1")], [
                    html.text(t.general__track_title(ctx.locale)),
                  ]),
                ],
              )
            Album ->
              html.div(
                [
                  attribute.class("text-sm-medium flex-1 pr-1"),
                  attribute.styles([
                    #("padding-left", int.to_string(raw_size.0) <> "px"),
                    #("padding-right", int.to_string(raw_size.2) <> "px"),
                  ]),
                ],
                [
                  html.text(t.general__album(ctx.locale)),
                ],
              )
            LastPlayed ->
              html.div([attribute.class("text-sm-medium shrink-0"), size], [
                html.text(t.general__last_played(ctx.locale)),
              ])
            PlayedCount ->
              html.div([attribute.class("text-sm-medium shrink-0"), size], [
                html.text(t.general__played_count(ctx.locale)),
              ])
            DateAdded ->
              html.div([attribute.class("text-sm-medium shrink-0"), size], [
                html.text(t.general__date_added(ctx.locale)),
              ])
            Quality ->
              html.div([attribute.class("text-sm-medium shrink-0"), size], [
                html.text(t.general__quality(ctx.locale)),
              ])
            Duration ->
              html.div([attribute.class("text-sm-medium shrink-0"), size], [
                html.text(t.general__duration(ctx.locale)),
              ])
            Score ->
              html.div(
                [attribute.class("text-sm-medium shrink-0 text-center"), size],
                [
                  html.text(t.general__score(ctx.locale)),
                ],
              )
            MoreActions(_) -> html.div([attribute.class("shrink-0"), size], [])
            Reordable(_) -> html.div([attribute.class("shrink-0"), size], [])
            Remove(_) -> html.div([attribute.class("shrink-0"), size], [])
          }
        }),
      ),
    ],
  )
}

fn trim_zero(value: Float) -> String {
  let s = float.to_string(value)
  case string.ends_with(s, ".0") {
    True -> string.drop_end(s, 2)
    False -> s
  }
}

fn quality_text(track: Track) -> String {
  case track.bits_per_raw_sample, track.bit_rate {
    Some(bits), _ ->
      int.to_string(bits)
      <> "-Bit "
      <> trim_zero(int.to_float(track.sample_rate) /. 1000.0)
      <> "KHz "
      <> track.file_type
    _, Some(bit_rate) ->
      trim_zero(int.to_float(bit_rate) /. 1000.0) <> " kbps " <> track.file_type
    _, _ -> "Unknown " <> track.file_type
  }
}

pub fn rows(
  ctx: Context,
  virtual_list: VirtualList,
  on_virtual_list: fn(VirtualList) -> msg,
  modules modules: List(Module(msg)),
  tracks tracks: iv.Array(Track),
  on_load_tracks on_load_tracks: fn(Int, Track) -> msg,
  on_play on_play: msg,
  on_pause on_pause: msg,
) -> Element(msg) {
  html.div([attribute.class("bg-black/3")], [
    scroll_component.virtual_list(
      virtual_list,
      on_virtual_list,
      tracks,
      50.0,
      fn(index, track, size) {
        #(
          track.id,
          row(
            ctx,
            modules,
            index,
            track,
            size,
            on_load_tracks,
            on_play,
            on_pause,
          ),
        )
      },
    ),
  ])
}

fn row(
  ctx: Context,
  modules: List(Module(msg)),
  index: Int,
  track: Track,
  size: Attribute(msg),
  on_load_tracks: fn(Int, Track) -> msg,
  on_play: msg,
  on_pause: msg,
) -> Element(msg) {
  let is_current_track = case player.current_track(ctx.player) {
    None -> False
    Some(current_track) -> current_track.id == track.id
  }

  html.div(
    [
      attribute.class(
        "group flex items-center rounded-lg text-white hover:bg-black/5",
      ),
      size,
    ],
    list.map(modules, fn(module) {
      let raw_size = module_size(module)
      let size =
        attribute.styles([
          #("padding-left", int.to_string(raw_size.0) <> "px"),
          #("width", module_width(raw_size)),
          #("padding-right", int.to_string(raw_size.2) <> "px"),
        ])

      case module {
        Index(show_track_number:, offset:) ->
          html.div([attribute.class("flex shrink-0 items-center"), size], [
            html.div(
              [
                attribute.class(
                  "text-sm-medium w-full text-end group-hover:hidden",
                ),
                case is_current_track {
                  True -> attribute.class("text-primary")
                  False -> attribute.none()
                },
              ],
              [
                html.text(int.to_string(
                  case show_track_number {
                    True -> track.track_number
                    False -> index
                  }
                  + offset,
                )),
              ],
            ),
            html.button(
              [
                attribute.class(
                  "hidden h-12.5 w-12 shrink-0 cursor-pointer items-center justify-center group-hover:flex",
                ),
                event.on_click(
                  case is_current_track, player.is_paused(ctx.player) {
                    False, _ -> on_load_tracks(index, track)
                    _, True -> on_play
                    _, False -> on_pause
                  },
                ),
              ],
              [
                case is_current_track, player.is_paused(ctx.player) {
                  False, _ | _, True ->
                    icon.media_playback_start([attribute.class("h-4.5")])
                  _, _ -> icon.media_playback_pause([attribute.class("h-4.5")])
                },
              ],
            ),
          ])
        Title(show_cover:) ->
          html.div(
            [
              attribute.class("flex min-w-0 flex-1 items-center"),
              attribute.styles([
                #("padding-left", int.to_string(raw_size.0) <> "px"),
                #("padding-right", int.to_string(raw_size.2) <> "px"),
              ]),
            ],
            [
              html.div(
                [
                  attribute.class(
                    "flex min-w-0 flex-1 items-center gap-2.5 py-2 pl-1",
                  ),
                ],
                [
                  case show_cover {
                    False -> element.none()
                    True ->
                      image_view.network(
                        ctx,
                        "/track/" <> track.id <> "/cover/small",
                        [
                          attribute.alt(""),
                          attribute.class("size-8.5 shrink-0"),
                        ],
                      )
                  },
                  html.div(
                    [
                      attribute.class(
                        "flex min-w-0 flex-1 flex-col justify-center",
                      ),
                    ],
                    [
                      html.div(
                        [
                          attribute.class("text-sm-medium truncate"),
                          case is_current_track {
                            True -> attribute.class("text-primary")
                            False -> attribute.class("text-white")
                          },
                        ],
                        [
                          html.text(track.title),
                        ],
                      ),
                      link_view.artists(track.artists, [
                        attribute.class("truncate text-xs text-neutral-300"),
                      ]),
                    ],
                  ),
                ],
              ),
            ],
          )
        Album ->
          link_view.albums(track.albums, [
            attribute.class("min-w-0 flex-1 truncate text-xs text-neutral-300"),
            attribute.styles([
              #("padding-left", int.to_string(raw_size.0) <> "px"),
              #("padding-right", int.to_string(raw_size.2) <> "px"),
            ]),
          ])
        LastPlayed ->
          html.div(
            [attribute.class("shrink-0 text-xs text-neutral-300"), size],
            [],
          )
        PlayedCount ->
          html.div(
            [attribute.class("shrink-0 text-xs text-neutral-300"), size],
            [],
          )
        DateAdded ->
          html.div(
            [attribute.class("shrink-0 text-xs text-neutral-300"), size],
            [
              html.text(helper.time_ago(ctx.locale, track.added_at)),
            ],
          )
        Quality ->
          html.div(
            [attribute.class("shrink-0 text-xs text-neutral-300"), size],
            [
              html.text(quality_text(track)),
            ],
          )
        Duration ->
          html.div(
            [attribute.class("text-xs-medium shrink-0 text-white"), size],
            [
              html.text(helper.duration_to_time(track.duration)),
            ],
          )
        Score -> html.div([attribute.class("shrink-0 text-center"), size], [])
        MoreActions(_) -> html.div([attribute.class("shrink-0"), size], [])
        Reordable(_) -> html.div([attribute.class("shrink-0"), size], [])
        Remove(_) -> html.div([attribute.class("shrink-0"), size], [])
      }
    }),
  )
}
