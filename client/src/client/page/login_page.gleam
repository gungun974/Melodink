import client/context.{type Context}
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html

//! MODEL -----------------------------------------------------------------------

pub opaque type Model {
  Model
}

pub fn init(_ctx: Context) -> #(Model, Effect(Msg)) {
  #(Model, effect.none())
}

//! UPDATE ----------------------------------------------------------------------

pub type Msg

pub fn update(_ctx: Context, model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    _ -> #(model, effect.none())
  }
}

//! VIEW ------------------------------------------------------------------------

pub fn view(_ctx: Context, _model: Model) -> Element(Msg) {
  html.text("Login")
}
