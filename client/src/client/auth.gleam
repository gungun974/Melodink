import client/entity.{type User}

pub type Auth {
  Cookie
  LocalStorage(session_token: String)
}

@external(javascript, "./auth_ffi.mjs", "store_logged_user")
pub fn store_logged_user(user: User, auth: Auth) -> Result(User, Nil)

@external(javascript, "./auth_ffi.mjs", "fetch_logged_auth")
pub fn fetch_logged_auth() -> Result(Auth, Nil)

@external(javascript, "./auth_ffi.mjs", "fetch_logged_user")
pub fn fetch_logged_user() -> Result(User, Nil)

@external(javascript, "./auth_ffi.mjs", "clear_logged_user")
pub fn clear_logged_user() -> Result(Nil, Nil)

@external(javascript, "./auth_ffi.mjs", "store_server_url")
pub fn store_server_url(server_url: String) -> Nil

@external(javascript, "./auth_ffi.mjs", "fetch_server_url")
pub fn fetch_server_url() -> Result(String, Nil)
