import client/api
import client/auth
import client/form/input_component
import client/navigate
import client/route
import client/view/app_bar_view
import client/view/button_view
import gleam/list
import gleam/option.{None, Some}
import gleam/result
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event
import valid

//! MODEL -----------------------------------------------------------------------

pub opaque type Model {
  Model(
    can_back: Bool,
    form_data: FormData,
    errors: List(Field),
    form_dirty: Bool,
  )
}

type Field {
  FieldUrl(error: String)
}

type FormData {
  FormData(url: String)
}

pub fn init(can_back: Bool) -> #(Model, Effect(Msg)) {
  #(
    Model(
      can_back:,
      form_data: FormData(url: ""),
      errors: [],
      form_dirty: False,
    ),
    effect.none(),
  )
}

//! UPDATE ----------------------------------------------------------------------

fn form_validator(input: FormData) -> #(Nil, List(Field)) {
  use _ <- valid.check(
    input.url,
    valid.string_is_not_empty(FieldUrl(error: "todo")),
  )

  valid.ok(Nil)
}

pub opaque type Msg {
  UserClickedBack

  UserUpdatedUrlField(String)

  UserSubmittedForm
  ApiCheckedServer(Result(String, Nil))
  BrowserSavedServer
}

pub fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    UserClickedBack -> #(model, navigate.back(1))

    UserUpdatedUrlField(url) ->
      update_form_data(model, fn(_form_data) { FormData(url:) })

    UserSubmittedForm -> {
      let form_data = model.form_data

      let result = valid.validate(form_data, form_validator)

      case result {
        Error(errors) -> #(
          Model(..model, errors:, form_dirty: True),
          effect.none(),
        )
        Ok(_) -> #(
          Model(..model, form_dirty: False),
          api.check_server_compatibility(model.form_data.url, ApiCheckedServer),
        )
      }
    }

    ApiCheckedServer(Error(_)) -> todo
    ApiCheckedServer(Ok(server_url)) -> #(
      model,
      effect.from(fn(dispatch) {
        auth.store_server_url(server_url)
        dispatch(BrowserSavedServer)
      }),
    )
    BrowserSavedServer -> #(
      model,
      navigate.replace(route.path(route.Login), None, None),
    )
  }
}

fn update_form_data(
  model: Model,
  updater: fn(FormData) -> FormData,
) -> #(Model, Effect(msg)) {
  let form_data = updater(model.form_data)

  let errors =
    valid.validate(form_data, form_validator) |> result.unwrap_error([])

  #(Model(..model, form_data:, errors:), effect.none())
}

//! VIEW ------------------------------------------------------------------------

pub fn view(model: Model) -> Element(Msg) {
  let errors = case model.form_dirty {
    True -> model.errors
    False -> []
  }

  element.fragment([
    app_bar_view.element(
      title: "Change server",
      back: case model.can_back {
        True -> Some(UserClickedBack)
        False -> None
      },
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
          html.form(
            [
              attribute.class("flex flex-1 flex-col gap-3"),
              event.on_submit(fn(_) { UserSubmittedForm }),
            ],
            [
              input_component.element(
                type_: "text",
                label: "Host",
                value: model.form_data.url,
                on_change: UserUpdatedUrlField,
                error: list.find_map(errors, fn(x) {
                  case x {
                    FieldUrl(error:) -> Ok(error)
                    _ -> Error(Nil)
                  }
                })
                  |> result.unwrap(""),
                disabled: False,
                attributes: [],
              ),
              button_view.button(
                variant: button_view.Primary,
                disabled: False,
                attributes: [
                  attribute.type_("submit"),
                ],
                children: [
                  html.text("Connect"),
                ],
              ),
            ],
          ),
        ]),
      ],
    ),
  ])
}
