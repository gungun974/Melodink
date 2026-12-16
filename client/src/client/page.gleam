import client/context.{type Context}
import client/page/demo_page
import client/page/home_page
import client/page/list_tracks_page
import client/route.{type Route}
import gleam/uri.{type Uri}
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html

//! MODEL -----------------------------------------------------------------------

pub opaque type Page {
  Home

  Player(model: demo_page.Model)
  Queue(model: demo_page.Model)

  ListTracks(model: list_tracks_page.Model)

  Demo(model: demo_page.Model)

  NotFound(uri: Uri)
}

pub fn is_player_page(page: Page) -> Bool {
  case page {
    Player(..) -> True
    _ -> False
  }
}

pub fn is_queue_page(page: Page) -> Bool {
  case page {
    Queue(..) -> True
    _ -> False
  }
}

pub fn init(ctx: Context, route: Route) -> #(Page, Effect(Msg)) {
  case route {
    route.Home -> #(Home, effect.none())

    route.ListTracks ->
      lift_model(list_tracks_page.init(ctx), ListTracks, ListTracksPageSentMsg)

    route.ListPlaylists ->
      lift_model(demo_page.init(ctx, "ListPlaylists"), Demo, DemoPageSentMsg)
    route.ShowPlaylist(id:) -> todo

    route.ListAlbums ->
      lift_model(demo_page.init(ctx, "ListAlbums"), Demo, DemoPageSentMsg)
    route.ShowAlbum(id:) -> todo

    route.ListArtists ->
      lift_model(demo_page.init(ctx, "ListArtists"), Demo, DemoPageSentMsg)
    route.ShowArtist(id:) -> todo

    route.Settings -> todo
    route.Player ->
      lift_model(demo_page.init(ctx, "Player"), Player, PlayerPageSentMsg)
    route.Queue ->
      lift_model(demo_page.init(ctx, "Queue"), Queue, QueuePageSentMsg)

    route.Setup -> #(Home, effect.none())
    route.Login -> #(Home, effect.none())
    route.Register -> #(Home, effect.none())
    route.Logout -> #(Home, effect.none())

    route.NotFound(uri:) -> #(NotFound(uri), effect.none())
  }
}

pub fn uninit(_ctx: Context, page: Page) -> #(Page, Effect(Msg)) {
  case page {
    _ -> #(page, effect.none())
  }
}

fn lift_model(
  model: #(model, Effect(msg)),
  wrapper: fn(model) -> Page,
  effect_wrapper: fn(msg) -> Msg,
) -> #(Page, Effect(Msg)) {
  #(wrapper(model.0), effect.map(model.1, effect_wrapper))
}

//! UPDATE ----------------------------------------------------------------------

pub opaque type Msg {
  PlayerPageSentMsg(demo_page.Msg)
  QueuePageSentMsg(demo_page.Msg)
  ListTracksPageSentMsg(list_tracks_page.Msg)
  DemoPageSentMsg(demo_page.Msg)
}

pub fn update(ctx: Context, page: Page, msg: Msg) -> #(Page, Effect(Msg)) {
  case page, msg {
    Player(model), PlayerPageSentMsg(msg) -> {
      demo_page.update(ctx, model, msg)
      |> lift_model(Player, PlayerPageSentMsg)
    }
    Queue(model), QueuePageSentMsg(msg) -> {
      demo_page.update(ctx, model, msg)
      |> lift_model(Queue, QueuePageSentMsg)
    }

    ListTracks(model), ListTracksPageSentMsg(msg) -> {
      list_tracks_page.update(ctx, model, msg)
      |> lift_model(ListTracks, ListTracksPageSentMsg)
    }

    Demo(model), DemoPageSentMsg(msg) -> {
      demo_page.update(ctx, model, msg)
      |> lift_model(Demo, DemoPageSentMsg)
    }

    _, _ -> #(page, effect.none())
  }
}

//! VIEW ------------------------------------------------------------------------

pub fn view(ctx: Context, page: Page) -> Element(Msg) {
  case page {
    Home -> home_page.view(ctx)

    Player(model:) -> {
      demo_page.view(ctx, model)
      |> element.map(PlayerPageSentMsg)
    }
    Queue(model:) -> {
      demo_page.view(ctx, model)
      |> element.map(QueuePageSentMsg)
    }

    ListTracks(model:) -> {
      list_tracks_page.view(ctx, model)
      |> element.map(ListTracksPageSentMsg)
    }

    Demo(model:) -> {
      demo_page.view(ctx, model)
      |> element.map(DemoPageSentMsg)
    }

    NotFound(_) -> html.text("404")
  }
}
