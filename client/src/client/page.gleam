import client/context.{type Context}
import client/page/demo_page
import client/page/home_page
import client/page/list_albums_page
import client/page/list_artists_page
import client/page/list_playlists_page
import client/page/list_tracks_page
import client/page/show_album_page
import client/page/show_artist_page
import client/page/show_playlist_page
import client/player
import client/route.{type Route}
import gleam/option.{type Option, None}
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
  ListAlbums(model: list_albums_page.Model)
  ListArtists(model: list_artists_page.Model)
  ListPlaylists(model: list_playlists_page.Model)

  ShowAlbum(model: show_album_page.Model)
  ShowArtist(model: show_artist_page.Model)
  ShowPlaylist(model: show_playlist_page.Model)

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

pub fn init(
  ctx: Context,
  route: Route,
) -> #(Page, Effect(Msg), Option(player.Command)) {
  case route {
    route.Home -> #(Home, effect.none(), None)

    route.ListTracks ->
      lift_model(list_tracks_page.init(ctx), ListTracks, ListTracksPageSentMsg)

    route.ListAlbums ->
      lift_model(list_albums_page.init(ctx), ListAlbums, ListAlbumsPageSentMsg)
    route.ListArtists ->
      lift_model(
        list_artists_page.init(ctx),
        ListArtists,
        ListArtistsPageSentMsg,
      )
    route.ListPlaylists ->
      lift_model(
        list_playlists_page.init(ctx),
        ListPlaylists,
        ListPlaylistsPageSentMsg,
      )

    route.ShowAlbum(id:) ->
      lift_model(show_album_page.init(ctx, id), ShowAlbum, ShowAlbumPageSentMsg)
    route.ShowArtist(id:) ->
      lift_model(
        show_artist_page.init(ctx, id),
        ShowArtist,
        ShowArtistPageSentMsg,
      )
    route.ShowPlaylist(id:) ->
      lift_model(
        show_playlist_page.init(ctx, id),
        ShowPlaylist,
        ShowPlaylistPageSentMsg,
      )

    route.Settings -> todo
    route.Player ->
      lift_model(demo_page.init(ctx, "Player"), Player, PlayerPageSentMsg)
    route.Queue ->
      lift_model(demo_page.init(ctx, "Queue"), Queue, QueuePageSentMsg)

    route.Setup -> #(Home, effect.none(), None)
    route.Login -> #(Home, effect.none(), None)
    route.Register -> #(Home, effect.none(), None)
    route.Logout -> #(Home, effect.none(), None)

    route.NotFound(uri:) -> #(NotFound(uri), effect.none(), None)
  }
}

pub fn uninit(_ctx: Context, page: Page) -> #(Page, Effect(Msg)) {
  case page {
    _ -> #(page, effect.none())
  }
}

fn lift_model(
  model: #(model, Effect(msg), Option(player.Command)),
  wrapper: fn(model) -> Page,
  effect_wrapper: fn(msg) -> Msg,
) -> #(Page, Effect(Msg), Option(player.Command)) {
  #(wrapper(model.0), effect.map(model.1, effect_wrapper), model.2)
}

//! UPDATE ----------------------------------------------------------------------

pub opaque type Msg {
  PlayerPageSentMsg(demo_page.Msg)
  QueuePageSentMsg(demo_page.Msg)
  ListTracksPageSentMsg(list_tracks_page.Msg)
  ListAlbumsPageSentMsg(list_albums_page.Msg)
  ListArtistsPageSentMsg(list_artists_page.Msg)
  ListPlaylistsPageSentMsg(list_playlists_page.Msg)
  ShowAlbumPageSentMsg(show_album_page.Msg)
  ShowArtistPageSentMsg(show_artist_page.Msg)
  ShowPlaylistPageSentMsg(show_playlist_page.Msg)
  DemoPageSentMsg(demo_page.Msg)
}

pub fn update(
  ctx: Context,
  page: Page,
  msg: Msg,
) -> #(Page, Effect(Msg), Option(player.Command)) {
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
    ListAlbums(model), ListAlbumsPageSentMsg(msg) -> {
      list_albums_page.update(ctx, model, msg)
      |> lift_model(ListAlbums, ListAlbumsPageSentMsg)
    }
    ListArtists(model), ListArtistsPageSentMsg(msg) -> {
      list_artists_page.update(ctx, model, msg)
      |> lift_model(ListArtists, ListArtistsPageSentMsg)
    }
    ListPlaylists(model), ListPlaylistsPageSentMsg(msg) -> {
      list_playlists_page.update(ctx, model, msg)
      |> lift_model(ListPlaylists, ListPlaylistsPageSentMsg)
    }

    ShowAlbum(model), ShowAlbumPageSentMsg(msg) -> {
      show_album_page.update(ctx, model, msg)
      |> lift_model(ShowAlbum, ShowAlbumPageSentMsg)
    }
    ShowArtist(model), ShowArtistPageSentMsg(msg) -> {
      show_artist_page.update(ctx, model, msg)
      |> lift_model(ShowArtist, ShowArtistPageSentMsg)
    }
    ShowPlaylist(model), ShowPlaylistPageSentMsg(msg) -> {
      show_playlist_page.update(ctx, model, msg)
      |> lift_model(ShowPlaylist, ShowPlaylistPageSentMsg)
    }

    Demo(model), DemoPageSentMsg(msg) -> {
      demo_page.update(ctx, model, msg)
      |> lift_model(Demo, DemoPageSentMsg)
    }

    _, _ -> #(page, effect.none(), None)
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
    ListAlbums(model:) -> {
      list_albums_page.view(ctx, model)
      |> element.map(ListAlbumsPageSentMsg)
    }
    ListArtists(model:) -> {
      list_artists_page.view(ctx, model)
      |> element.map(ListArtistsPageSentMsg)
    }
    ListPlaylists(model:) -> {
      list_playlists_page.view(ctx, model)
      |> element.map(ListPlaylistsPageSentMsg)
    }

    ShowAlbum(model:) -> {
      show_album_page.view(ctx, model)
      |> element.map(ShowAlbumPageSentMsg)
    }
    ShowArtist(model:) -> {
      show_artist_page.view(ctx, model)
      |> element.map(ShowArtistPageSentMsg)
    }
    ShowPlaylist(model:) -> {
      show_playlist_page.view(ctx, model)
      |> element.map(ShowPlaylistPageSentMsg)
    }

    Demo(model:) -> {
      demo_page.view(ctx, model)
      |> element.map(DemoPageSentMsg)
    }

    NotFound(_) -> html.text("404")
  }
}
