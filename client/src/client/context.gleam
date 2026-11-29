import client/route
import t

pub type Context {
  Context(current_route: route.Route, locale: t.Locale)
}
