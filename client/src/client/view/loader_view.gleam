import lustre
import lustre/element.{type Element}

pub fn register() -> Result(Nil, lustre.Error) {
  do_register()

  Ok(Nil)
}

pub fn element() -> Element(msg) {
  element.element("app-loader", [], [])
}

@external(javascript, "./loader_view_ffi.mjs", "register")
fn do_register() -> Nil

pub fn loader(loading: Bool) {
  case loading {
    False -> element.none()
    _ -> element.element("loader-open", [], [])
  }
}
