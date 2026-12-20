import client/component/scroll_component
import client/context.{type Context}
import client/database
import client/entity.{type Artist}
import client/form/search_component
import client/helper
import client/player
import client/route
import client/view/image_view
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
    artists: iv.Array(Artist),
    searched_artists: iv.Array(Artist),
    virtual_grid: scroll_component.VirtualGrid,
  )
}

pub fn init(ctx: Context) -> #(Model, Effect(Msg), Option(player.Command)) {
  #(
    Model(
      search: "",
      artists: iv.new(),
      searched_artists: iv.new(),
      virtual_grid: scroll_component.new_virtual_grid(),
    ),
    database.list_all_artists(ctx.db, DatabaseReturnedArtists),
    None,
  )
}

//! UPDATE ----------------------------------------------------------------------

pub type Msg {
  UserChangedSearchField(search: String)
  DatabaseReturnedArtists(Result(List(Artist), TransactionError))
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
        searched_artists: compute_search(search:, artists: model.artists),
      ),
      effect.none(),
      None,
    )
    DatabaseReturnedArtists(Ok(artists)) -> {
      let artists = iv.from_list(artists)

      #(
        Model(
          ..model,
          artists:,
          searched_artists: compute_search(search: model.search, artists:),
        ),
        effect.none(),
        None,
      )
    }
    DatabaseReturnedArtists(_) -> todo
    VirtualGridUpdated(virtual_grid) -> #(
      Model(..model, virtual_grid:),
      effect.none(),
      None,
    )
  }
}

fn compute_search(
  search search: String,
  artists artists: iv.Array(Artist),
) -> iv.Array(Artist) {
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
    [] -> artists
    _ ->
      iv.filter(artists, fn(artist) {
        let field = helper.normalize_search(artist.name)

        list.all(terms, fn(term) { string.contains(field, term) })
      })
  }
}

//! VIEW ------------------------------------------------------------------------

pub fn view(ctx: Context, model: Model) -> Element(Msg) {
  html.div([attribute.class("flex min-h-0 flex-1 flex-col pt-4")], [
    html.div([attribute.class("px-6")], [
      html.h1([attribute.class("text-5xl-semibold text-white")], [
        html.text(t.general__artists(ctx.locale)),
        html.text(" "),
        html.span([attribute.class("text-3xl-semibold")], [
          html.text("("),
          html.text(int.to_string(iv.size(model.searched_artists))),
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
        array: model.searched_artists,
        max_cell_width: 200.0,
        gap_x: 16.0,
        gap_y: 16.0,
        ratio: 200.0 /. 238.0,
        view: fn(_, artist, size) {
          #(
            artist.id,
            html.a(
              [
                attribute.class("flex flex-col rounded-2xl hover:bg-white/4"),
                size,
                route.href(route.ShowArtist(artist.id)),
              ],
              [
                html.div(
                  [
                    attribute.class(
                      "flex min-h-0 min-w-0 flex-1 items-end justify-center",
                    ),
                  ],
                  [
                    image_view.network(
                      ctx,
                      url: "/artist/" <> artist.id <> "/cover/medium",
                      attributes: [
                        attribute.class(
                          "block h-auto max-h-full w-auto max-w-full rounded-2xl",
                        ),
                      ],
                    ),
                  ],
                ),
                html.h2(
                  [attribute.class("mt-2 truncate text-base text-white")],
                  [
                    html.text(artist.name),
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
