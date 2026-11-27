import client/form/input_component
import client/view/button_view
import lustre
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html

//! MAIN ------------------------------------------------------------------------

pub fn start() -> Nil {
  let app = lustre.application(init, update, view)

  let assert Ok(_) = lustre.start(app, "#app", Nil)

  Nil
}

//! MODEL -----------------------------------------------------------------------

type Model {
  Model(email: String, password: String)
}

fn init(_) -> #(Model, Effect(Msg)) {
  #(Model(email: "", password: ""), effect.none())
}

//! UPDATE ----------------------------------------------------------------------

type Msg {
  UserChangedEmailField(String)
  UserChangedPasswordField(String)
}

fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    UserChangedEmailField(email) -> #(Model(..model, email:), effect.none())
    UserChangedPasswordField(password) -> #(
      Model(..model, password:),
      effect.none(),
    )
  }
}

//! VIEW ------------------------------------------------------------------------

fn view(model: Model) -> Element(Msg) {
  html.div(
    [
      attribute.class(
        "mx-auto flex min-h-screen max-w-5xl flex-1 flex-col justify-between gap-4 p-6",
      ),
    ],
    [
      html.div(
        [
          attribute.class("flex flex-1 flex-col items-center justify-center"),
        ],
        [
          html.img([
            attribute.class("max-h-128 object-contain"),
            attribute.src("/melodink_fulllogo.png"),
          ]),
        ],
      ),
      html.div([attribute.class("flex flex-1 flex-col gap-1")], [
        html.h2([attribute.class("text-2xl-medium text-white")], [
          html.text("Sign in"),
        ]),
        html.div([attribute.class("flex flex-1 flex-col gap-3")], [
          input_component.element(
            type_: "text",
            label: "E-mail",
            value: model.email,
            on_change: UserChangedEmailField,
            error: model.email,
            disabled: False,
            attributes: [],
          ),
          input_component.element(
            type_: "password",
            label: "Password",
            value: model.password,
            on_change: UserChangedPasswordField,
            error: "",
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
      html.div([attribute.class("flex flex-col gap-3")], [
        button_view.a(
          variant: button_view.Secondary,
          disabled: False,
          attributes: [],
          children: [
            html.text("Create account"),
          ],
        ),
        button_view.a(
          variant: button_view.Secondary,
          disabled: False,
          attributes: [],
          children: [
            html.text("Change server"),
          ],
        ),
      ]),
    ],
  )
}
