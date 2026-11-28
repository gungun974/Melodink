import client/entity

pub fn get_logged_user() -> Result(entity.User, Nil) {
  Error(Nil)
}

@external(javascript, "./auth_ffi.mjs", "store_server_url")
pub fn store_server_url(server_url: String) -> Nil

@external(javascript, "./auth_ffi.mjs", "fetch_server_url")
pub fn fetch_server_url() -> Result(String, Nil)
