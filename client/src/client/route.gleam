import gleam/uri.{type Uri}
import lustre/attribute.{type Attribute}

pub type Route {
  Home

  ListTracks

  ListPlaylists
  ShowPlaylist(id: String)

  ListAlbums
  ShowAlbum(id: String)

  ListArtists
  ShowArtist(id: String)

  Settings
  Player
  Queue

  Setup
  Login
  Register
  Logout

  NotFound(uri: Uri)
}

pub fn parse(uri: Uri) -> Route {
  case uri.path_segments(uri.path) {
    [] | [""] -> Home

    ["track"] -> ListTracks

    ["playlist"] -> ListPlaylists
    ["playlist", id] -> ShowPlaylist(id:)

    ["album"] -> ListAlbums
    ["album", id] -> ShowAlbum(id:)

    ["artist"] -> ListArtists
    ["artist", id] -> ShowArtist(id:)

    ["settings"] -> Settings
    ["player"] -> Player
    ["queue"] -> Queue

    ["setup"] -> Setup
    ["login"] -> Login
    ["register"] -> Register
    ["logout"] -> Logout

    _ -> NotFound(uri:)
  }
}

pub fn path(route: Route) -> String {
  case route {
    Home -> "/"

    ListTracks -> "/track"

    ListPlaylists -> "/playlist"
    ShowPlaylist(id:) -> "/playlist/" <> id

    ListAlbums -> "/album"
    ShowAlbum(id:) -> "/album/" <> id

    ListArtists -> "/artist"
    ShowArtist(id:) -> "/artist/" <> id

    Settings -> "/settings"
    Player -> "/player"
    Queue -> "/queue"

    Setup -> "/setup"
    Login -> "/login"
    Register -> "/register"
    Logout -> "/logout"

    NotFound(_) -> "/404"
  }
}

pub fn href(route: Route) -> Attribute(msg) {
  attribute.href(path(route))
}
