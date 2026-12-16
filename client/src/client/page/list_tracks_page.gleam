import client/component/scroll_component
import client/context.{type Context}
import client/database
import client/entity.{type Track}
import client/form/search_component
import gleam/float
import gleam/int
import gleam/list
import gleam/option.{None, Some}
import gleam/string
import glindex/transaction.{type TransactionError}
import iv
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import t

//! MODEL -----------------------------------------------------------------------

pub opaque type Model {
  Model(
    search: String,
    tracks: iv.Array(Track),
    virtual_list: scroll_component.VirtualList,
  )
}

pub fn init(ctx: Context) -> #(Model, Effect(Msg)) {
  #(
    Model(
      search: "",
      tracks: iv.new(),
      virtual_list: scroll_component.new_virtual_list(),
    ),
    database.list_all_tracks(ctx.db, DatabaseReturnedTracks),
  )
}

//! UPDATE ----------------------------------------------------------------------

pub type Msg {
  UserChangedSearchField(search: String)
  DatabaseReturnedTracks(Result(List(Track), TransactionError))
  VirtualListUpdated(scroll_component.VirtualList)
}

pub fn update(_ctx: Context, model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    UserChangedSearchField(search:) -> #(Model(..model, search:), effect.none())
    DatabaseReturnedTracks(Ok(tracks)) -> {
      #(Model(..model, tracks: iv.from_list(tracks)), effect.none())
    }
    DatabaseReturnedTracks(_) -> todo
    VirtualListUpdated(virtual_list) -> #(
      Model(..model, virtual_list:),
      effect.none(),
    )
  }
}

//! VIEW ------------------------------------------------------------------------

pub fn view(ctx: Context, model: Model) -> Element(Msg) {
  html.div([attribute.class("flex min-h-0 flex-1 flex-col gap-4 pt-4")], [
    html.div([attribute.class("px-6")], [
      search_component.element(
        type_: "text",
        label: t.general__search(ctx.locale),
        value: model.search,
        on_change: UserChangedSearchField,
        error: "",
        disabled: False,
        attributes: [],
      ),
    ]),
    scroll_component.element([attribute.class("min-h-0 flex-1 px-6")], [
      tracks_header(ctx),
      scroll_component.virtual_list(
        model.virtual_list,
        VirtualListUpdated,
        model.tracks,
        50.0,
        fn(track) { #(track.id, tracks_row(ctx, track)) },
      ),
    ]),
  ])
}

fn tracks_header(ctx: Context) -> Element(Msg) {
  html.div(
    [
      attribute.class(
        "flex h-10 items-center rounded-t-lg bg-black/3 text-white",
      ),
    ],
    [
      html.div([attribute.class("text-sm-semibold w-7 text-end")], [
        html.text("#"),
      ]),
      html.div([attribute.class("text-sm-semibold flex-1 px-6")], [
        html.text(t.general__track_title(ctx.locale)),
      ]),
      html.div([attribute.class("text-sm-medium flex-1 pr-1")], [
        html.text(t.general__album(ctx.locale)),
      ]),
      html.div([attribute.class("text-sm-medium w-30 px-1")], [
        html.text(t.general__last_played(ctx.locale)),
      ]),
      html.div([attribute.class("text-sm-medium w-16 pr-3 pl-1")], [
        html.text(t.general__played_count(ctx.locale)),
      ]),
      html.div([attribute.class("text-sm-medium w-26 px-1")], [
        html.text(t.general__date_added(ctx.locale)),
      ]),
      html.div([attribute.class("text-sm-medium w-34 px-1")], [
        html.text(t.general__quality(ctx.locale)),
      ]),
      html.div([attribute.class("text-sm-medium w-18 pr-2 pl-1")], [
        html.text(t.general__duration(ctx.locale)),
      ]),
      html.div([attribute.class("text-sm-medium w-13 text-center")], [
        html.text(t.general__score(ctx.locale)),
      ]),
      html.div([attribute.class("w-19 pr-1")], []),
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

fn tracks_row(ctx: Context, track: Track) -> Element(Msg) {
  html.div(
    [
      attribute.class("flex h-12.5 items-center bg-black/3 text-white"),
    ],
    [
      html.div([attribute.class("text-sm-medium w-7 shrink-0 text-end")], [
        html.text(int.to_string(track.track_number)),
      ]),
      html.div(
        [attribute.class("flex min-w-0 flex-1 items-center gap-2.5 px-6 py-2")],
        [
          html.img([
            attribute.src(cover_url(track)),
            attribute.alt(""),
            attribute.class("size-8.5 shrink-0"),
          ]),
          html.div(
            [attribute.class("flex min-w-0 flex-1 flex-col justify-center")],
            [
              html.div([attribute.class("text-sm-medium truncate text-white")], [
                html.text(track.title),
              ]),
              html.div([attribute.class("truncate text-xs text-neutral-300")], [
                html.text(
                  track.artists
                  |> list.map(fn(artist) { artist.name })
                  |> string.join(", "),
                ),
              ]),
            ],
          ),
        ],
      ),
      html.div(
        [
          attribute.class(
            "min-w-0 flex-1 truncate pr-1 text-xs text-neutral-300",
          ),
        ],
        [
          html.text(
            track.albums
            |> list.map(fn(album) { album.name })
            |> string.join(", "),
          ),
        ],
      ),
      html.div(
        [attribute.class("w-30 shrink-0 px-1 text-xs text-neutral-300")],
        [
          html.text(""),
        ],
      ),
      html.div(
        [attribute.class("w-16 shrink-0 pr-3 pl-1 text-xs text-neutral-300")],
        [html.text("")],
      ),
      html.div(
        [attribute.class("w-26 shrink-0 px-1 text-xs text-neutral-300")],
        [
          html.text(""),
        ],
      ),
      html.div(
        [attribute.class("w-34 shrink-0 px-1 text-xs text-neutral-300")],
        [
          html.text(quality_text(track)),
        ],
      ),
      html.div(
        [attribute.class("text-xs-medium w-18 shrink-0 pr-2 pl-1 text-white")],
        [html.text("")],
      ),
      html.div([attribute.class("w-13 shrink-0 text-center")], []),
      html.div([attribute.class("w-19 shrink-0 pr-1")], []),
    ],
  )
}

fn cover_url(track: Track) -> String {
  "" <> track.id <> "/cover"
}
