import client/auth
import client/player
import client/route
import gleam/option.{type Option}
import glindex
import t

pub type Context {
  Context(
    current_route: route.Route,
    locale: t.Locale,
    db: glindex.Database,
    server: auth.Server,
    media_token: Option(String),
    player: player.Player,
  )
}
