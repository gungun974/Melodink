import client/auth.{type Auth}
import client/entity.{type User, User}
import gleam/dynamic/decode
import gleam/fetch
import gleam/http
import gleam/http/request
import gleam/javascript/promise
import gleam/json
import gleam/result
import gleam/uri
import lustre/effect.{type Effect}
import rsvp
import t

pub fn check_server_compatibility(
  server_url: String,
  to_msg: fn(Result(String, Nil)) -> msg,
) -> Effect(msg) {
  rsvp.get(
    server_url <> "/check",
    rsvp.expect_ok_response(fn(res) {
      case res {
        Ok(res) -> {
          case res.body == "IamAMelodinkCompatibleServer" {
            True -> to_msg(Ok(server_url))
            False -> to_msg(Error(Nil))
          }
        }
        _ -> to_msg(Error(Nil))
      }
    }),
  )
}

//! ERROR -----------------------------------------------------------------------

pub type APIError {
  InvalidLogin
  ServerTimeout
  UnexpectedError
}

pub fn describe_error(error: APIError, locale: t.Locale) -> #(String, String) {
  case error {
    InvalidLogin -> #(
      t.errors__invalid_login__title(locale),
      t.errors__invalid_login__message(locale),
    )
    ServerTimeout -> #(
      t.errors__server_timeout__title(locale),
      t.errors__server_timeout__message(locale),
    )
    UnexpectedError -> #(
      t.errors__unexpected_error__title(locale),
      t.errors__unexpected_error__message(locale),
    )
  }
}

pub fn error_from_rsvp(error: rsvp.Error(body)) -> APIError {
  case error {
    rsvp.HttpError(response) ->
      case response.status {
        401 -> InvalidLogin
        408 | 504 -> ServerTimeout
        _ -> UnexpectedError
      }
    rsvp.NetworkError -> ServerTimeout
    _ -> UnexpectedError
  }
}

//! HELPER ----------------------------------------------------------------------

fn to_uri(uri_string: String) -> Result(uri.Uri, rsvp.Error(body)) {
  case uri_string {
    "./" <> _ | "/" <> _ -> rsvp.parse_relative_uri(uri_string)
    _ -> uri.parse(uri_string)
  }
  |> result.replace_error(rsvp.BadUrl(uri_string))
}

pub fn post(
  url: String,
  body: json.Json,
  decoder: decode.Decoder(a),
  to_msg: fn(Result(a, Nil)) -> msg,
) -> effect.Effect(msg) {
  use dispatch <- effect.from
  case to_uri(url) {
    Ok(uri) ->
      case request.from_uri(uri) {
        Ok(request) -> {
          case auth.fetch_logged_auth() {
            Ok(auth) -> {
              let request =
                request
                |> request.set_method(http.Post)
                |> request.set_header("content-type", "application/json")

              let request = case auth {
                auth.Cookie -> request
                auth.LocalStorage(session_token:) ->
                  request
                  |> request.set_header("authorization", session_token)
              }

              request
              |> request.set_body(json.to_string(body))
              |> fetch.send()
              |> promise.try_await(fetch.read_json_body)
              |> promise.tap(fn(res) {
                case res {
                  Ok(res) ->
                    case decode.run(res.body, decoder) {
                      Ok(res) -> dispatch(to_msg(Ok(res)))
                      Error(_) -> dispatch(to_msg(Error(Nil)))
                    }
                  Error(_) -> dispatch(to_msg(Error(Nil)))
                }
              })
              Nil
            }
            Error(_) -> dispatch(to_msg(Error(Nil)))
          }
        }
        Error(_) -> dispatch(to_msg(Error(Nil)))
      }
    Error(err) -> dispatch(to_msg(Error(Nil)))
  }
}

//! USER ------------------------------------------------------------------------

fn user_decoder() -> decode.Decoder(User) {
  use id <- decode.field("id", decode.string)
  use name <- decode.field("name", decode.string)
  use email <- decode.field("email", decode.string)
  decode.success(User(id:, name:, email:))
}

fn auth_decoder() -> decode.Decoder(Auth) {
  use variant <- decode.field("type", decode.string)
  case variant {
    "cookie" -> decode.success(auth.Cookie)
    "local_storage" -> {
      use session_token <- decode.field("session_token", decode.string)
      decode.success(auth.LocalStorage(session_token:))
    }
    _ -> decode.failure(auth.Cookie, "Auth")
  }
}

pub fn login(
  server_url: String,
  email: String,
  password: String,
  to_msg: fn(Result(#(User, Auth), APIError)) -> msg,
) -> Effect(msg) {
  rsvp.post(
    server_url <> "/login/exp",
    json.object([
      #("email", json.string(email)),
      #("password", json.string(password)),
    ]),
    rsvp.expect_json(
      {
        use user <- decode.field("user", user_decoder())
        use auth <- decode.field("auth", auth_decoder())
        decode.success(#(user, auth))
      },
      fn(res) { to_msg(result.map_error(res, error_from_rsvp)) },
    ),
  )
}

pub fn logout(server_url: String, msg: msg) -> Effect(msg) {
  post(server_url <> "/logout/exp", json.null(), user_decoder(), fn(_res) {
    msg
  })
}
