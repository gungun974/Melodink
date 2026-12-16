import client/auth.{type Auth, type Server, Server}
import client/entity.{type User, User}
import gleam/dynamic/decode
import gleam/fetch
import gleam/http
import gleam/http/request
import gleam/javascript/promise
import gleam/json
import gleam/result
import gleam/string
import gleam/uri
import lustre/effect.{type Effect}
import rsvp
import t

pub fn check_server_compatibility(
  server_url: String,
  to_msg: fn(Result(Server, Nil)) -> msg,
) -> Effect(msg) {
  use dispatch <- effect.from

  let fetch_text = fn(path: String) {
    case to_uri(server_url <> path) {
      Ok(uri) ->
        case request.from_uri(uri) {
          Ok(request) ->
            request
            |> fetch.send()
            |> promise.try_await(fetch.read_text_body)
            |> promise.map(fn(res) {
              case res {
                Ok(res) if res.status >= 200 && res.status < 300 -> Ok(res.body)
                _ -> Error(Nil)
              }
            })
          Error(_) -> promise.resolve(Error(Nil))
        }
      Error(_) -> promise.resolve(Error(Nil))
    }
  }

  fetch_text("/check")
  |> promise.await(fn(check) {
    case check {
      Ok("IamAMelodinkCompatibleServer") -> fetch_text("/uuid")
      _ -> promise.resolve(Error(Nil))
    }
  })
  |> promise.tap(fn(res) {
    case res {
      Ok(id) ->
        dispatch(to_msg(Ok(Server(url: server_url, id: string.trim(id)))))
      Error(_) -> dispatch(to_msg(Error(Nil)))
    }
  })

  Nil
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

@external(javascript, "./api_ffi.mjs", "with_credentials")
fn with_credentials(request: fetch.FetchRequest) -> fetch.FetchRequest

/// Like `fetch.send` but with `credentials: "include"`, so cookies set by a
/// cross-origin server (like `media_token`) are stored and sent.
fn send_with_credentials(request: request.Request(String)) {
  request
  |> fetch.to_fetch_request
  |> with_credentials
  |> fetch.raw_send
  |> promise.try_await(fn(resp) {
    promise.resolve(Ok(fetch.from_fetch_response(resp)))
  })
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
              |> send_with_credentials()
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
  use dispatch <- effect.from

  let decoder = {
    use user <- decode.field("user", user_decoder())
    use auth <- decode.field("auth", auth_decoder())
    decode.success(#(user, auth))
  }

  let body =
    json.object([
      #("email", json.string(email)),
      #("password", json.string(password)),
    ])

  case to_uri(server_url <> "/login/exp") |> result.try(from_uri) {
    Ok(request) -> {
      request
      |> request.set_method(http.Post)
      |> request.set_header("content-type", "application/json")
      |> request.set_body(json.to_string(body))
      |> send_with_credentials()
      |> promise.await(fn(res) {
        case res {
          Ok(res) if res.status >= 200 && res.status < 300 ->
            fetch.read_json_body(res)
            |> promise.map(fn(res) {
              case res {
                Ok(res) ->
                  decode.run(res.body, decoder)
                  |> result.replace_error(UnexpectedError)
                Error(_) -> Error(UnexpectedError)
              }
            })
          Ok(res) ->
            promise.resolve(
              Error(case res.status {
                401 -> InvalidLogin
                408 | 504 -> ServerTimeout
                _ -> UnexpectedError
              }),
            )
          Error(_) -> promise.resolve(Error(ServerTimeout))
        }
      })
      |> promise.tap(fn(res) { dispatch(to_msg(res)) })
      Nil
    }
    Error(_) -> dispatch(to_msg(Error(UnexpectedError)))
  }
}

fn from_uri(uri: uri.Uri) -> Result(request.Request(String), rsvp.Error(body)) {
  request.from_uri(uri) |> result.replace_error(rsvp.BadUrl(uri.to_string(uri)))
}

pub fn logout(server_url: String, msg: msg) -> Effect(msg) {
  post(server_url <> "/logout/exp", json.null(), user_decoder(), fn(_res) {
    msg
  })
}
