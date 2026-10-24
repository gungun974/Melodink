import client/context.{type Context, Context}
import client/navigate
import client/page.{type Page}
import client/route.{type Route}
import client/theme
import gleam/option.{type Option, None, Some}
import gleam/uri.{type Uri}
import lustre
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event

//! MAIN ------------------------------------------------------------------------

pub fn main() {
  theme.apply(theme.cyan)

  let route = case navigate.initial_uri() {
    Ok(uri) -> route.parse(uri)
    Error(_) -> route.Home
  }

  let app = lustre.application(init, update, view)

  let assert Ok(_) = lustre.start(app, "#app", route)

  Nil
}

//! MODEL -----------------------------------------------------------------------

type Model {
  Model(route: Route, page: Page)
}

fn init(route: Route) -> #(Model, Effect(Msg)) {
  let ctx = Context(current_route: route)

  let #(page, page_effect) = page.init(ctx, route)

  #(
    Model(route:, page:),
    effect.batch([
      navigate.init(UserChangedUrl),
      effect.map(page_effect, PageSentMsg),
    ]),
  )
}

//! UPDATE ----------------------------------------------------------------------

type Msg {
  UserChangedUrl(uri: Uri)
  PageSentMsg(page.Msg)
}

fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    UserChangedUrl(uri:) -> {
      let route = route.parse(uri)

      let ctx = Context(current_route: route)

      let #(page, page_effect) = page.init(ctx, route)

      #(Model(route:, page:), effect.map(page_effect, PageSentMsg))
    }
    PageSentMsg(msg) -> {
      let ctx = Context(current_route: model.route)

      let #(page, page_effect) = page.update(ctx, model.page, msg)

      #(Model(..model, page:), effect.map(page_effect, PageSentMsg))
    }
  }
}

//! VIEW ------------------------------------------------------------------------

fn view(model: Model) -> Element(Msg) {
  let ctx = Context(current_route: model.route)

  html.div(
    [
      attribute.class("flex h-screen overflow-hidden"),
    ],
    [
      html.aside(
        [attribute.class("flex flex-col gap-4 bg-black p-4 text-white")],
        [
          html.a([route.href(route.Home)], [html.text("Home")]),
          html.a([route.href(route.ListTracks)], [html.text("ListTracks")]),
          html.a([route.href(route.ListPlaylists)], [html.text("ListPlaylists")]),
          html.a([route.href(route.ListAlbums)], [html.text("ListAlbums")]),
          html.a([route.href(route.ListArtists)], [html.text("ListArtists")]),
          html.a([route.href(route.Player)], [html.text("Player")]),
          html.a([route.href(route.Queue)], [html.text("Queue")]),
        ],
      ),
      html.main(
        [
          attribute.class(
            "flex flex-1 flex-col items-center justify-center gap-4",
          ),
        ],
        [
          page.view(ctx, model.page) |> element.map(PageSentMsg),
        ],
      ),
    ],
  )
}
