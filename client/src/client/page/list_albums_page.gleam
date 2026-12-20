import client/component/scroll_component
import client/context.{type Context}
import client/database
import client/entity.{type Album}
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
    search: String,
    albums: iv.Array(Album),
    searched_albums: iv.Array(Album),
    virtual_grid: scroll_component.VirtualGrid,
  )
}

pub fn init(ctx: Context) -> #(Model, Effect(Msg), Option(player.Command)) {
  #(
    Model(
      search: "",
      albums: iv.new(),
      searched_albums: iv.new(),
      virtual_grid: scroll_component.new_virtual_grid(),
    ),
    database.list_all_albums(ctx.db, DatabaseReturnedAlbums),
    None,
  )
}

//! UPDATE ----------------------------------------------------------------------

pub type Msg {
  UserChangedSearchField(search: String)
  DatabaseReturnedAlbums(Result(List(Album), TransactionError))
  VirtualGridUpdated(scroll_component.VirtualGrid)
}

pub fn update(
  _ctx: Context,
  model: Model,
  msg: Msg,
) -> #(Model, Effect(Msg), Option(player.Command)) {
  case msg {
    UserChangedSearchField(search:) -> #(
      Model(
        ..model,
        search:,
        searched_albums: compute_search(search:, albums: model.albums),
      ),
      effect.none(),
      None,
    )
    DatabaseReturnedAlbums(Ok(albums)) -> {
      let albums = iv.from_list(albums)

      #(
        Model(
          ..model,
          albums:,
          searched_albums: compute_search(search: model.search, albums:),
        ),
        effect.none(),
        None,
      )
    }
    DatabaseReturnedAlbums(_) -> todo
    VirtualGridUpdated(virtual_grid) -> #(
      Model(..model, virtual_grid:),
      effect.none(),
      None,
    )
  }
}

fn compute_search(
  search search: String,
  albums albums: iv.Array(Album),
) -> iv.Array(Album) {
  let terms =
    search
    |> helper.normalize_search
    |> string.trim
    |> string.replace(",", " ")
    |> string.replace("_", " ")
    |> string.replace("-", " ")
    |> string.split(" ")
    |> list.filter(fn(term) { term != "" })

  case terms {
    [] -> albums
    _ ->
      iv.filter(albums, fn(album) {
        let artists = list.map(album.artists, fn(artist) { artist.name })

        let field =
          [[album.name], artists]
          |> list.flatten
          |> string.join(" ")
          |> helper.normalize_search

        list.all(terms, fn(term) { string.contains(field, term) })
      })
  }
}

//! VIEW ------------------------------------------------------------------------

pub fn view(ctx: Context, model: Model) -> Element(Msg) {
  html.div([attribute.class("flex min-h-0 flex-1 flex-col pt-4")], [
    html.div([attribute.class("px-6")], [
      html.h1([attribute.class("text-5xl-semibold text-white")], [
        html.text(t.general__albums(ctx.locale)),
        html.text(" "),
        html.span([attribute.class("text-3xl-semibold")], [
          html.text("("),
          html.text(int.to_string(iv.size(model.searched_albums))),
          html.text(")"),
        ]),
      ]),
      search_component.element(
        label: t.general__search(ctx.locale),
        value: model.search,
        on_change: UserChangedSearchField,
        error: "",
        disabled: False,
        attributes: [],
      ),
    ]),
    scroll_component.element([attribute.class("min-h-0 flex-1 px-6 pt-4")], [
      scroll_component.virtual_grid(
        model.virtual_grid,
        VirtualGridUpdated,
        array: model.searched_albums,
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
