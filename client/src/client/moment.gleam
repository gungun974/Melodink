import gleam/dynamic/decode
import gleam/json.{type Json}
import gleam/order.{type Order}
import gleam/time/duration.{type Duration}

pub type Moment

@external(javascript, "./moment_ffi.mjs", "now")
pub fn now() -> Moment

@external(javascript, "./moment_ffi.mjs", "difference")
fn difference_parts(left: Moment, right: Moment) -> #(Int, Int)

@external(javascript, "./moment_ffi.mjs", "compare")
fn compare_int(a: Moment, b: Moment) -> Int

pub fn difference(left: Moment, right: Moment) -> Duration {
  let #(ms, ns) = difference_parts(left, right)
  duration.add(duration.milliseconds(ms), duration.nanoseconds(ns))
}

pub fn compare(a: Moment, b: Moment) -> Order {
  case compare_int(a, b) {
    -1 -> order.Lt
    0 -> order.Eq
    _ -> order.Gt
  }
}

@external(javascript, "./moment_ffi.mjs", "toFloat")
fn to_float(moment: Moment) -> Float

@external(javascript, "./moment_ffi.mjs", "fromFloat")
fn from_float(value: Float) -> Moment

pub fn to_json(moment: Moment) -> Json {
  json.float(to_float(moment))
}

pub fn decoder() -> decode.Decoder(Moment) {
  decode.map(decode.float, from_float)
}
