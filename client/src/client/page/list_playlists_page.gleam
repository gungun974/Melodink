import client/component/scroll_component
import client/context.{type Context}
import client/database
import client/entity.{type Playlist}
import client/form/search_component
import client/helper
import client/player
import client/route
import client/view/image_view
import client/view/link_view
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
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
    playlists: iv.Array(Playlist),
    virtual_grid: scroll_component.VirtualGrid,
  )
}

pub fn init(ctx: Context) -> #(Model, Effect(Msg), Option(player.Command)) {
  #(
    Model(
      playlists: iv.new(),
      virtual_grid: scroll_component.new_virtual_grid(),
    ),
    database.list_all_playlists(ctx.db, DatabaseReturnedPlaylists),
    None,
  )
}

//! UPDATE ----------------------------------------------------------------------

pub type Msg {
  DatabaseReturnedPlaylists(Result(List(Playlist), TransactionError))
  VirtualGridUpdated(scroll_component.VirtualGrid)
}

pub fn update(
  _ctx: Context,
  model: Model,
  msg: Msg,
) -> #(Model, Effect(Msg), Option(player.Command)) {
  case msg {
    DatabaseReturnedPlaylists(Ok(playlists)) -> {
      #(Model(..model, playlists: iv.from_list(playlists)), effect.none(), None)
    }
    DatabaseReturnedPlaylists(_) -> todo
    VirtualGridUpdated(virtual_grid) -> #(
      Model(..model, virtual_grid:),
      effect.none(),
      None,
    )
  }
}

//! VIEW ------------------------------------------------------------------------

pub fn view(ctx: Context, model: Model) -> Element(Msg) {
  html.div([attribute.class("flex min-h-0 flex-1 flex-col pt-4")], [
    html.div([attribute.class("px-6")], [
      html.h1([attribute.class("text-5xl-semibold text-white")], [
        html.text(t.general__playlists(ctx.locale)),
        html.text(" "),
        html.span([attribute.class("text-3xl-semibold")], [
          html.text("("),
          html.text(int.to_string(iv.size(model.playlists))),
          html.text(")"),
        ]),
      ]),
    ]),
    scroll_component.element([attribute.class("min-h-0 flex-1 px-6 pt-4")], [
      scroll_component.virtual_grid(
        model.virtual_grid,
        VirtualGridUpdated,
        array: model.playlists,
        max_cell_width: 200.0,
        gap_x: 16.0,
        gap_y: 16.0,
        ratio: 200.0 /. 238.0,
        view: fn(_, playlist, size) {
          #(
            playlist.id,
            html.a(
              [
                attribute.class("flex flex-col hover:bg-white/4"),
                size,
                route.href(route.ShowPlaylist(playlist.id)),
              ],
              [
                image_view.network(
                  ctx,
                  url: "/playlist/" <> playlist.id <> "/cover/medium",
                  attributes: [
                    attribute.class("flex-1 object-contain object-bottom"),
                  ],
                ),
                html.h2(
                  [attribute.class("mt-2 truncate text-base text-white")],
                  [
                    html.text(playlist.name),
                  ],
                ),
              ],
            ),
          )
        },
      ),
    ]),
  ])
}
