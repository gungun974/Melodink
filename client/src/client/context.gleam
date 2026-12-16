import client/route
import glindex
import t

pub type Context {
  Context(current_route: route.Route, locale: t.Locale, db: glindex.Database)
}
