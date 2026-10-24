// IMPORTS ---------------------------------------------------------------------

import gleam/option.{type Option, None, Some}
import gleam/uri.{type Uri, Uri}
import lustre/effect.{type Effect}

// CONSTANTS -------------------------------------------------------------------

const relative: Uri =
  Uri(
    scheme: None,
    userinfo: None,
    host: None,
    port: None,
    path: "",
    query: None,
    fragment: None,
  )

// TYPES -----------------------------------------------------------------------

@external(javascript, "./navigate_ffi.mjs", "do_initial_uri")
pub fn initial_uri() -> Result(Uri, Nil)

pub fn init(handler: fn(Uri) -> msg) -> Effect(msg) {
  effect.from(fn(dispatch) {
    use uri <- do_init

    uri
    |> handler
    |> dispatch
  })
}

@external(javascript, "./navigate_ffi.mjs", "do_init")
fn do_init(_handler: fn(Uri) -> Nil) -> Nil

pub fn push(
  path: String,
  query: Option(String),
  fragment: Option(String),
) -> Effect(msg) {
  effect.from(fn(_) {
    do_push(
      Uri(
        ..relative,
        path: path,
        query: option.then(query, non_empty),
        fragment: option.then(fragment, non_empty),
      ),
    )
  })
}

@external(javascript, "./navigate_ffi.mjs", "do_push")
fn do_push(_uri: Uri) -> Nil

pub fn replace(
  path: String,
  query: Option(String),
  fragment: Option(String),
) -> Effect(msg) {
  effect.from(fn(_) {
    do_replace(
      Uri(
        ..relative,
        path: path,
        query: option.then(query, non_empty),
        fragment: option.then(fragment, non_empty),
      ),
    )
  })
}

@external(javascript, "./navigate_ffi.mjs", "do_replace")
fn do_replace(_uri: Uri) -> Nil

pub fn load(uri: Uri) -> Effect(msg) {
  effect.from(fn(_) { do_load(uri) })
}

@external(javascript, "./navigate_ffi.mjs", "do_load")
fn do_load(_uri: Uri) -> Nil

pub fn forward(steps: Int) -> Effect(msg) {
  effect.from(fn(_) { do_forward(steps) })
}

@external(javascript, "./navigate_ffi.mjs", "do_forward")
fn do_forward(_steps: Int) -> Nil

pub fn back(steps: Int) -> Effect(msg) {
  effect.from(fn(_) { do_back(steps) })
}

@external(javascript, "./navigate_ffi.mjs", "do_back")
fn do_back(_steps: Int) -> Nil

fn non_empty(string: String) -> Option(String) {
  case string {
    "" -> None
    _ -> Some(string)
  }
}
