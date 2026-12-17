import client/moment.{type Moment}
import client/player.{type Playback, Paused, Playing}
import gleam/dynamic.{type Dynamic}
import gleam/dynamic/decode
import gleam/float
import gleam/int
import gleam/json
import gleam/option.{type Option, None, Some}
import gleam/string
import gleam/time/duration.{type Duration}
import lustre
import lustre/attribute
import lustre/component
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event

const register_name = "player-seekbar"

const update_interval = 500

const bar_id = "seekbar-track"

type Interval

@external(javascript, "./seekbar_component_ffi.mjs", "setInterval")
fn set_interval(callback: fn() -> Nil, delay: Int) -> Interval

@external(javascript, "./seekbar_component_ffi.mjs", "clearInterval")
fn clear_interval(id: Interval) -> Nil

@external(javascript, "./seekbar_component_ffi.mjs", "listenBarDrag")
fn listen_bar_drag(
  root: Dynamic,
  id: String,
  client_x: Float,
  on_drag: fn(Float) -> Nil,
  on_end: fn() -> Nil,
) -> Nil

fn playback_to_json(playback: Playback) -> json.Json {
  case playback {
    Playing(position:, started_at:) ->
      json.object([
        #("type", json.string("playing")),
        #("position", json.int(duration.to_milliseconds(position))),
        #("started_at", moment.to_json(started_at)),
      ])
    Paused(position:) ->
      json.object([
        #("type", json.string("paused")),
        #("position", json.int(duration.to_milliseconds(position))),
      ])
  }
}

fn playback_decoder() -> decode.Decoder(Playback) {
  use variant <- decode.field("type", decode.string)
  case variant {
    "playing" -> {
      use position <- decode.field("position", decode.int)
      use started_at <- decode.field("started_at", moment.decoder())
      decode.success(Playing(
        position: duration.milliseconds(position),
        started_at:,
      ))
    }
    "paused" -> {
      use position <- decode.field("position", decode.int)
      decode.success(Paused(position: duration.milliseconds(position)))
    }
    _ -> decode.failure(Paused(position: duration.milliseconds(0)), "Playback")
  }
}

pub fn register() -> Result(Nil, lustre.Error) {
  let comp =
    lustre.component(init, update, view, [
      component.on_attribute_change("playback", fn(playback) {
        case json.parse(playback, playback_decoder()) {
          Ok(playback) -> Ok(ParentChangedPlayback(playback))
          Error(_) -> Error(Nil)
        }
      }),
      component.on_attribute_change("duration", fn(duration) {
        case json.parse(duration, decode.int) {
          Ok(duration) ->
            Ok(ParentChangedDuration(duration.milliseconds(duration)))
          Error(_) -> Error(Nil)
        }
      }),
      component.on_connect(BrowserConnected),
      component.on_disconnect(BrowserDisconnected),
    ])

  lustre.register(comp, register_name)
}

pub fn element(
  playback playback: Playback,
  duration duration: Duration,
  on_change on_change: fn(Duration) -> msg,
) -> Element(msg) {
  element.element(
    register_name,
    [
      attribute.attribute(
        "playback",
        playback_to_json(playback) |> json.to_string(),
      ),
      attribute.attribute(
        "duration",
        json.int(duration.to_milliseconds(duration)) |> json.to_string(),
      ),
      event.on("seek", {
        use position <- decode.field("detail", decode.int)
        decode.success(on_change(duration.milliseconds(position)))
      }),
    ],
    [],
  )
}

//! MODEL -----------------------------------------------------------------------

type Model {
  Model(
    playback: Playback,
    duration: Duration,
    interval: Option(Interval),
    now: Moment,
    animate: Bool,
    show_remaining: Bool,
    seek_position: Option(Duration),
  )
}

fn init(_) -> #(Model, Effect(Msg)) {
  #(
    Model(
      playback: Paused(position: duration.milliseconds(0)),
      duration: duration.milliseconds(0),
      interval: None,
      now: moment.now(),
      animate: True,
      show_remaining: True,
      seek_position: None,
    ),
    effect.none(),
  )
}

//! UPDATE ----------------------------------------------------------------------

type Msg {
  ParentChangedPlayback(Playback)
  ParentChangedDuration(Duration)
  BrowserStartedInterval(Interval)
  BrowserTickedInterval(now: Moment)
  BrowserPaintedFrame
  BrowserConnected
  BrowserDisconnected
  UserClickedDuration
  UserClickedBar(client_x: Float)
  UserDragedBar(Duration)
  UserSeeked
}

fn start_interval() -> Effect(Msg) {
  effect.from(fn(dispatch) {
    dispatch(
      BrowserStartedInterval(set_interval(
        fn() { dispatch(BrowserTickedInterval(moment.now())) },
        update_interval,
      )),
    )
  })
}

fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    ParentChangedPlayback(playback) -> #(
      Model(
        ..model,
        playback:,
        now: moment.now(),
        animate: False,
        interval: case model.interval, playback {
          Some(_), Paused(..) -> None
          _, _ -> model.interval
        },
      ),
      effect.batch([
        effect.after_paint(fn(dispatch, _) { dispatch(BrowserPaintedFrame) }),
        case model.interval, model.playback, playback {
          None, Paused(..), Playing(..) -> start_interval()
          Some(interval), _, Paused(..) ->
            effect.from(fn(_) { clear_interval(interval) })
          _, _, _ -> effect.none()
        },
      ]),
    )
    BrowserPaintedFrame -> #(
      Model(..model, animate: True, now: moment.now()),
      effect.none(),
    )
    ParentChangedDuration(duration) -> #(
      Model(..model, duration:),
      effect.none(),
    )
    BrowserStartedInterval(interval) -> #(
      Model(..model, interval: Some(interval), now: moment.now()),
      case model.interval {
        Some(interval) -> effect.from(fn(_) { clear_interval(interval) })
        None -> effect.none()
      },
    )
    BrowserTickedInterval(now) -> #(Model(..model, now:), effect.none())
    BrowserConnected -> #(model, case model.interval, model.playback {
      None, Playing(..) -> start_interval()
      _, _ -> effect.none()
    })
    BrowserDisconnected -> #(
      Model(..model, interval: None),
      case model.interval {
        Some(interval) -> effect.from(fn(_) { clear_interval(interval) })
        None -> effect.none()
      },
    )
    UserClickedDuration -> #(
      Model(..model, show_remaining: !model.show_remaining),
      effect.none(),
    )
    UserClickedBar(client_x:) -> {
      let total = int.to_float(duration.to_milliseconds(model.duration))
      let to_position = fn(percent: Float) {
        duration.milliseconds(float.round(percent /. 100.0 *. total))
      }

      #(
        model,
        effect.before_paint(fn(dispatch, root) {
          listen_bar_drag(
            root,
            bar_id,
            client_x,
            fn(percent) { dispatch(UserDragedBar(to_position(percent))) },
            fn() { dispatch(UserSeeked) },
          )
        }),
      )
    }
    UserDragedBar(seek_position) -> #(
      Model(..model, seek_position: Some(seek_position)),
      effect.none(),
    )
    UserSeeked -> #(
      Model(..model, seek_position: None, playback: case model.seek_position {
        Some(position) -> Paused(position:)
        None -> model.playback
      }),
      case model.seek_position {
        Some(position) ->
          event.emit("seek", json.int(duration.to_milliseconds(position)))
        None -> effect.none()
      },
    )
  }
}

//! VIEW ------------------------------------------------------------------------

fn view(model: Model) {
  let position = case model.seek_position, model.playback {
    Some(position), _ -> position
    _, Playing(position:, started_at:) ->
      duration.add(position, moment.difference(started_at, model.now))
    _, Paused(position:) -> position
  }

  html.div([attribute.class("flex items-center gap-3 text-white select-none")], [
    html.span([attribute.class("text-xs-light")], [
      html.text(duration_to_time(position)),
    ]),
    html.div(
      [
        attribute.class("flex-1 cursor-pointer py-3"),
        event.on("pointerdown", {
          use client_x <- decode.field("clientX", decode.float)
          decode.success(UserClickedBar(client_x:))
        })
          |> event.prevent_default,
      ],
      [
        html.div(
          [
            attribute.id(bar_id),
            attribute.class("bg-seekbar-track relative h-1.25 rounded-full"),
          ],
          [
            html.div(
              [
                attribute.class(
                  "bg-seekbar-progress h-full w-full origin-left rounded-full",
                ),
                case model.playback {
                  Playing(..) if model.animate && model.seek_position == None ->
                    attribute.styles([
                      #("transition-property", "transform"),
                      #(
                        "transition-duration",
                        int.to_string(update_interval) <> "ms",
                      ),
                      #("transition-timing-function", "linear"),
                      #("will-change", "transform"),
                      #(
                        "transform",
                        "scaleX("
                          <> float.to_string(
                          duration.to_seconds(duration.add(
                            position,
                            duration.milliseconds(update_interval),
                          ))
                          /. duration.to_seconds(model.duration),
                        )
                          <> ")",
                      ),
                    ])
                  _ ->
                    attribute.style(
                      "transform",
                      "scaleX("
                        <> float.to_string(
                        duration.to_seconds(position)
                        /. duration.to_seconds(model.duration),
                      )
                        <> ")",
                    )
                },
              ],
              [],
            ),
            html.div(
              [
                attribute.class("pointer-events-none absolute inset-0"),
                case model.playback {
                  Playing(..) if model.animate && model.seek_position == None ->
                    attribute.styles([
                      #("transition-property", "transform"),
                      #(
                        "transition-duration",
                        int.to_string(update_interval) <> "ms",
                      ),
                      #("transition-timing-function", "linear"),
                      #("will-change", "transform"),
                      #(
                        "transform",
                        "translateX("
                          <> float.to_string(
                          100.0
                          *. duration.to_seconds(duration.add(
                            position,
                            duration.milliseconds(update_interval),
                          ))
                          /. duration.to_seconds(model.duration),
                        )
                          <> "%)",
                      ),
                    ])
                  _ ->
                    attribute.style(
                      "transform",
                      "translateX("
                        <> float.to_string(
                        100.0
                        *. duration.to_seconds(position)
                        /. duration.to_seconds(model.duration),
                      )
                        <> "%)",
                    )
                },
              ],
              [
                html.div(
                  [
                    attribute.class(
                      "bg-seekbar-thumb absolute top-1/2 left-0 h-3.5 w-3.5 -translate-x-1/2 -translate-y-1/2 rounded-full",
                    ),
                  ],
                  [],
                ),
              ],
            ),
          ],
        ),
      ],
    ),
    html.span(
      [
        attribute.class("text-xs-light cursor-pointer"),
        event.on_click(UserClickedDuration),
      ],
      [
        html.text(case model.show_remaining {
          True -> "-"
          False -> ""
        }),
        html.text(
          duration_to_time(case model.show_remaining {
            True -> duration.subtract(model.duration, position)
            False -> model.duration
          }),
        ),
      ],
    ),
  ])
}

pub fn duration_to_time(duration: Duration) -> String {
  let seconds =
    duration |> duration.to_seconds |> float.truncate |> int.absolute_value

  let hours = seconds / 3600
  let minutes = { seconds / 60 } % 60
  let secs = string.pad_start(int.to_string(seconds % 60), 2, "0")

  case seconds <= -1 {
    True -> "-"
    False -> ""
  }
  <> case hours > 0 {
    True ->
      int.to_string(hours)
      <> ":"
      <> string.pad_start(int.to_string(minutes), 2, "0")
      <> ":"
      <> secs
    False -> int.to_string(minutes) <> ":" <> secs
  }
}
