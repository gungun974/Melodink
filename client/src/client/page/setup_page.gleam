import client/form/input_component
import client/navigate
import client/view/app_bar_view
import client/view/button_view
import gleam/option.{Some}
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html

//! MODEL -----------------------------------------------------------------------

pub opaque type Model {
  Model(url: String, url_error: String)
}

pub fn init() -> #(Model, Effect(Msg)) {
  #(Model(url: "", url_error: ""), effect.none())
}

//! UPDATE ----------------------------------------------------------------------

pub opaque type Msg {
  UserChangedUrlField(String)
  UserClickedBack
}

pub fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    UserChangedUrlField(url) -> #(Model(..model, url:), effect.none())
    UserClickedBack -> #(model, navigate.back(1))
  }
}

//! VIEW ------------------------------------------------------------------------

pub fn view(model: Model) -> Element(Msg) {
  element.fragment([
    app_bar_view.element(
      title: "Change server",
      back: Some(UserClickedBack),
      children: [],
    ),
    html.div(
      [
        attribute.class(
          "mx-auto flex w-full max-w-5xl flex-1 flex-col justify-between gap-4 p-6",
        ),
      ],
      [
        html.div([attribute.class("flex flex-1 flex-col gap-1")], [
          html.h2([attribute.class("text-2xl-medium text-white")], [
            html.text("Connect to server"),
          ]),
          html.div([attribute.class("flex flex-1 flex-col gap-3")], [
            input_component.element(
              type_: "text",
              label: "Host",
              value: model.url,
              on_change: UserChangedUrlField,
              error: model.url_error,
              disabled: False,
              attributes: [],
            ),
            button_view.button(
              variant: button_view.Primary,
              disabled: False,
              attributes: [],
              children: [
                html.text("Connect"),
              ],
            ),
          ]),
        ]),
      ],
    ),
  ])
}
