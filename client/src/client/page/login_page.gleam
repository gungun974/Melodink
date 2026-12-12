import client/api
import client/auth
import client/entity
import client/form/input_component
import client/navigate
import client/page/setup_page
import client/route.{type Route}
import client/view/button_view
import client/view/error_box_view
import client/view/loader_view
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import gleam/uri
import lustre
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event
import t.{type Locale}
import valid

//! MAIN ------------------------------------------------------------------------

pub fn start() -> Nil {
  let locale = t.auto_()

  let app = lustre.application(init, update, view)

  let route = case navigate.initial_uri() {
    Ok(uri) -> route.parse(uri)
    Error(_) -> route.Login
  }

  let server_url = auth.fetch_server_url() |> option.from_result()

  let assert Ok(_) = lustre.start(app, "#app", #(route, server_url, locale))

  Nil
}

//! MODEL -----------------------------------------------------------------------

type Model {
  Model(
    locale: Locale,
    form_data: FormData,
    error_box: Option(#(String, String)),
    errors: List(Field),
    form_dirty: Bool,
    server_url: Option(String),
    is_loading: Bool,
    setup_page: Option(setup_page.Model),
  )
}

type Field {
  FieldEmail(error: String)
  FieldPassword(error: String)
}

type FormData {
  FormData(email: String, password: String)
}

fn init(args: #(Route, Option(String), Locale)) -> #(Model, Effect(Msg)) {
  let #(route, server_url, locale) = args

  let #(setup_page, setup_page_effect) = case route, server_url {
    route.Setup, _ | _, None -> {
      let #(setup_page, setup_page_effect) =
        setup_page.init(server_url != None, server_url)
      #(Some(setup_page), effect.map(setup_page_effect, SetupPageSentMsg))
    }
    _, _ -> #(None, effect.none())
  }

  #(
    Model(
      locale:,
      form_data: FormData(email: "", password: ""),
      error_box: None,
      errors: [],
      form_dirty: False,
      server_url:,
      is_loading: False,
      setup_page:,
    ),
    effect.batch([
      navigate.init(fn(operation) {
        NavigatorSentOperation(
          operation:,
          server_url: auth.fetch_server_url() |> option.from_result(),
        )
      }),
      setup_page_effect,
      case route, server_url {
        route.Setup, _ -> {
          effect.none()
        }
        _, None -> {
          let assert Ok(uri) = uri.parse(route.path(route.Setup))
          navigate.commit(navigate.Replace(uri), "")
        }
        route.Login, _ | route.Register, _ -> {
          effect.none()
        }
        _, _ -> {
          let assert Ok(uri) = uri.parse(route.path(route.Login))
          navigate.commit(navigate.Replace(uri), "")
        }
      },
    ]),
  )
}

//! UPDATE ----------------------------------------------------------------------

fn form_validator(input: FormData, locale: Locale) -> #(FormData, List(Field)) {
  use _email <- valid.check(
    input.email,
    valid.string_is_not_empty(
      FieldEmail(error: t.validators__field_should_not_be_empty(
        locale,
        field: t.general__email(locale),
      )),
    )
      |> valid.then(
        valid.string_is_email(
          FieldEmail(error: t.validators__field_should_be_valid_email(
            locale,
            field: t.general__email(locale),
          )),
        ),
      ),
  )
  use _password <- valid.check(
    input.password,
    valid.string_is_not_empty(
      FieldPassword(error: t.validators__field_should_not_be_empty(
        locale,
        field: t.general__password(locale),
      )),
    ),
  )

  valid.ok(input)
}

type Msg {
  NavigatorSentOperation(
    operation: navigate.Operation,
    server_url: Option(String),
  )
  SetupPageSentMsg(msg: setup_page.Msg)

  UserChangedEmailField(String)
  UserChangedPasswordField(String)

  UserSubmittedForm
  ApiReturnedLogin(Result(#(entity.User, auth.Auth), api.APIError))
  BrowserSavedAuth
}

fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    NavigatorSentOperation(operation:, server_url:) -> {
      let route = route.parse(operation.url)

      let #(route, route_effect) = case operation {
        navigate.Push(..) | navigate.Replace(..) ->
          case route, server_url {
            route.Setup, _ -> #(route, navigate.commit(operation, ""))
            _, None -> {
              let assert Ok(uri) = uri.parse(route.path(route.Setup))
              #(route.Setup, navigate.commit(navigate.Replace(uri), ""))
            }
            _, _ -> #(route, navigate.commit(operation, ""))
          }
        navigate.Forward(..) | navigate.Back(..) ->
          case route, server_url {
            route.Setup, _ -> #(route, effect.none())
            _, None -> {
              let assert Ok(uri) = uri.parse(route.path(route.Setup))
              #(route.Setup, navigate.commit(navigate.Replace(uri), ""))
            }
            _, _ -> #(route, effect.none())
          }
      }

      case route {
        route.Setup -> {
          let #(setup_page, setup_page_effect) =
            setup_page.init(server_url != None, server_url)
          #(
            Model(..model, server_url:, setup_page: Some(setup_page)),
            effect.batch([
              route_effect,
              effect.map(setup_page_effect, SetupPageSentMsg),
            ]),
          )
        }
        _ -> #(Model(..model, server_url:, setup_page: None), route_effect)
      }
    }
    SetupPageSentMsg(msg:) -> {
      case model.setup_page {
        None -> #(model, effect.none())
        Some(setup_page) -> {
          let #(setup_page, setup_page_effect) =
            setup_page.update(setup_page, msg, model.locale)

          #(
            Model(..model, setup_page: Some(setup_page)),
            effect.map(setup_page_effect, SetupPageSentMsg),
          )
        }
      }
    }

    UserChangedEmailField(email) ->
      update_form_data(model, fn(form_data) { FormData(..form_data, email:) })

    UserChangedPasswordField(password) ->
      update_form_data(model, fn(form_data) { FormData(..form_data, password:) })

    UserSubmittedForm -> {
      let form_data = model.form_data

      let result = valid.validate(form_data, form_validator(_, model.locale))

      case result {
        Error(errors) -> #(
          Model(..model, errors:, form_dirty: True),
          effect.none(),
        )
        Ok(result) -> #(
          Model(..model, is_loading: True, form_dirty: False),
          api.login(
            case model.server_url {
              Some(url) -> url
              None -> ""
            },
            result.email,
            result.password,
            ApiReturnedLogin,
          ),
        )
      }
    }
    ApiReturnedLogin(Ok(#(user, auth))) -> #(
      Model(..model, is_loading: False),
      effect.from(fn(dispatch) {
        case auth.store_logged_user(user, auth) {
          Ok(_) -> dispatch(BrowserSavedAuth)
          Error(_) -> todo
        }
      }),
    )
    ApiReturnedLogin(Error(err)) -> #(
      Model(
        ..model,
        error_box: Some(api.describe_error(err, model.locale)),
        is_loading: False,
      ),
      effect.none(),
    )
    BrowserSavedAuth -> #(model, case uri.parse(route.path(route.Home)) {
      Ok(uri) -> navigate.load(uri)
      Error(_) -> effect.none()
    })
  }
}

fn update_form_data(
  model: Model,
  updater: fn(FormData) -> FormData,
) -> #(Model, Effect(msg)) {
  let form_data = updater(model.form_data)

  let errors =
    valid.validate(form_data, form_validator(_, model.locale))
    |> result.unwrap_error([])

  #(Model(..model, form_data:, errors:), effect.none())
}

//! VIEW ------------------------------------------------------------------------

fn view(model: Model) -> Element(Msg) {
  let errors = case model.form_dirty {
    True -> model.errors
    False -> []
  }

  element.fragment([
    html.div(
      [
        attribute.class("absolute inset-0 flex flex-col overflow-y-auto"),
        case model.setup_page {
          Some(_) -> attribute.class("invisible")
          None -> attribute.none()
        },
      ],
      [
        html.div(
          [
            attribute.class(
              "mx-auto flex max-w-5xl flex-1 flex-col justify-between gap-4 p-6",
            ),
          ],
          [
            html.div(
              [
                attribute.class(
                  "flex flex-1 flex-col items-center justify-center",
                ),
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
                html.text(t.general__sign_in(model.locale)),
              ]),
              html.form(
                [
                  attribute.class("flex flex-1 flex-col gap-3"),
                  event.on_submit(fn(_) { UserSubmittedForm }),
                ],
                [
                  case model.error_box {
                    Some(#(title, message)) ->
                      error_box_view.element(title:, message:)
                    None -> element.none()
                  },

                  input_component.element(
                    type_: "text",
                    label: t.general__email_address(model.locale),
                    value: model.form_data.email,
                    on_change: UserChangedEmailField,
                    error: list.find_map(errors, fn(x) {
                      case x {
                        FieldEmail(error:) -> Ok(error)
                        _ -> Error(Nil)
                      }
                    })
                      |> result.unwrap(""),
                    disabled: False,
                    attributes: [],
                  ),
                  input_component.element(
                    type_: "password",
                    label: t.general__password(model.locale),
                    value: model.form_data.password,
                    on_change: UserChangedPasswordField,
                    error: list.find_map(errors, fn(x) {
                      case x {
                        FieldPassword(error:) -> Ok(error)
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
                    attributes: [],
                    children: [
                      html.text(t.actions__login(model.locale)),
                    ],
                  ),
                ],
              ),
            ]),
            html.div([attribute.class("flex flex-col gap-3")], [
              button_view.a(
                variant: button_view.Secondary,
                disabled: False,
                attributes: [],
                children: [
                  html.text(t.actions__create_account(model.locale)),
                ],
              ),
              button_view.a(
                variant: button_view.Secondary,
                disabled: False,
                attributes: [
                  route.href(route.Setup),
                ],
                children: [
                  html.text(t.actions__change_server(model.locale)),
                ],
              ),
            ]),
          ],
        ),
      ],
    ),
    case model.setup_page {
      None -> element.none()
      Some(setup_page) ->
        html.div(
          [
            attribute.class(
              "app-background absolute inset-0 flex flex-col overflow-y-auto",
            ),
          ],
          [
            setup_page.view(setup_page, model.locale)
            |> element.map(SetupPageSentMsg),
          ],
        )
    },
    loader_view.element(),
    loader_view.loader(model.is_loading),
  ])
}
