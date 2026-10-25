import client/context.{type Context}
import client/route
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event

//! MODEL -----------------------------------------------------------------------

pub opaque type Model {
  Model(title: String, value: String)
}

pub fn init(_ctx: Context, title: String) -> #(Model, Effect(Msg)) {
  #(Model(title:, value: ""), effect.none())
}

//! UPDATE ----------------------------------------------------------------------

pub type Msg {
  UserChangedInput(value: String)
}

pub fn update(_ctx: Context, model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    UserChangedInput(value:) -> #(Model(..model, value:), effect.none())
  }
}

//! VIEW ------------------------------------------------------------------------

pub fn view(_ctx: Context, model: Model) -> Element(Msg) {
  html.div([], [
    html.h1([], [
      html.text(model.title),
    ]),
    html.input([
      event.on_input(UserChangedInput),
      attribute.value(model.value),
      attribute.class("bg-white"),
    ]),
    html.a([route.href(route.Queue)], [html.text("Queue")]),
  ])
}
