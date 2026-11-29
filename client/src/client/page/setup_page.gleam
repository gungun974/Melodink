import client/api
import client/auth
import client/form/input_component
import client/navigate
import client/route
import client/view/app_bar_view
import client/view/button_view
import client/view/loader_view
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/uri
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event
import t.{type Locale}
import valid

//! MODEL -----------------------------------------------------------------------

pub opaque type Model {
  Model(
    can_back: Bool,
    form_data: FormData,
    errors: List(Field),
    form_dirty: Bool,
    is_loading: Bool,
  )
}

type Field {
  FieldUrl(error: String)
}

type FormData {
  FormData(url: String)
}

pub fn init(
  can_back: Bool,
  server_url: Option(String),
) -> #(Model, Effect(Msg)) {
  #(
    Model(
      can_back:,
      form_data: FormData(url: case server_url {
        Some(url) -> url
        None -> ""
      }),
      errors: [],
      form_dirty: False,
      is_loading: False,
    ),
    effect.none(),
  )
}

//! UPDATE ----------------------------------------------------------------------

fn form_validator(input: FormData, locale: Locale) -> #(FormData, List(Field)) {
  use _url <- valid.check(
    input.url,
    valid.string_is_not_empty(
      FieldUrl(error: t.validators__field_should_be_filled(
        locale,
        field: t.general__host(locale),
      )),
    )
      |> valid.then(
        valid.is_ok(
          "",
          fn(value) {
            case uri.parse(value) {
              Ok(uri.Uri(scheme: Some(scheme), host: Some(host), ..)) ->
                case scheme, host {
                  "http", h | "https", h if h != "" -> Ok(value)
                  _, _ -> Error(Nil)
                }
              _ ->
                case uri.parse("https://" <> value) {
                  Ok(uri.Uri(host: Some(host), ..)) if host != "" -> Ok(value)
                  _ -> Error(Nil)
                }
            }
          },
          fn(_) {
            FieldUrl(error: t.validators__field_should_be_a_valid_url(
              locale,
              field: t.general__host(locale),
            ))
          },
        ),
      ),
  )

  valid.ok(input)
}

pub opaque type Msg {
  UserClickedBack

  UserUpdatedUrlField(String)

  UserSubmittedForm
  ApiCheckedServer(Result(String, Nil))
  BrowserSavedServer
}

pub fn update(model: Model, msg: Msg, locale: Locale) -> #(Model, Effect(Msg)) {
  case msg {
    UserClickedBack -> #(model, navigate.back(1))

    UserUpdatedUrlField(url) ->
      update_form_data(model, fn(_form_data) { FormData(url:) }, locale)

    UserSubmittedForm -> {
      let form_data = model.form_data

      let result = valid.validate(form_data, form_validator(_, locale))

      case result {
        Error(errors) -> #(
          Model(..model, errors:, form_dirty: True),
          effect.none(),
        )
        Ok(result) -> #(
          Model(..model, form_dirty: False, is_loading: True),
          api.check_server_compatibility(result.url, ApiCheckedServer),
        )
      }
    }

    ApiCheckedServer(Ok(server_url)) -> #(
      Model(..model, is_loading: False),
      effect.from(fn(dispatch) {
        auth.store_server_url(server_url)
        dispatch(BrowserSavedServer)
      }),
    )
    ApiCheckedServer(Error(_)) -> #(
      Model(..model, is_loading: False),
      effect.none(),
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
  locale: Locale,
) -> #(Model, Effect(msg)) {
  let form_data = updater(model.form_data)

  let errors =
    valid.validate(form_data, form_validator(_, locale))
    |> result.unwrap_error([])

  #(Model(..model, form_data:, errors:), effect.none())
}

//! VIEW ------------------------------------------------------------------------

pub fn view(model: Model, locale: Locale) -> Element(Msg) {
  let errors = case model.form_dirty {
    True -> model.errors
    False -> []
  }

  element.fragment([
    app_bar_view.element(
      title: t.actions__change_server(locale),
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
            html.text(t.general__connect_to_server(locale)),
          ]),
          html.form(
            [
              attribute.class("flex flex-1 flex-col gap-3"),
              event.on_submit(fn(_) { UserSubmittedForm }),
            ],
            [
              input_component.element(
                type_: "text",
                label: t.general__host(locale),
                value: model.form_data.url,
                on_change: UserUpdatedUrlField,
                error: list.find_map(errors, fn(x) {
                  case x {
                    FieldUrl(error:) -> Ok(error)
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
                  html.text(t.actions__connect(locale)),
                ],
              ),
            ],
          ),
        ]),
      ],
    ),
    loader_view.loader(model.is_loading),
  ])
}
