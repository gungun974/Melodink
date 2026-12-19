import gleam/dynamic.{type Dynamic}
import gleam/dynamic/decode
import gleam/float
import gleam/int
import gleam/javascript/promise
import gleam/option.{type Option, None, Some}
import iv
import lustre
import lustre/attribute.{type Attribute}
import lustre/component
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/element/keyed
import lustre/event

const register_name = "scroll-controller"

pub fn register() -> Result(Nil, lustre.Error) {
  register_virtual_list()

  let comp = lustre.component(init, update, view, [])

  lustre.register(comp, register_name)
}

pub fn element(
  attributes: List(Attribute(msg)),
  children: List(Element(msg)),
) -> Element(msg) {
  element.element(
    register_name,
    [attribute.class("scrollbar-none overflow-y-scroll"), ..attributes],
    children,
  )
}

pub opaque type VirtualList {
  VirtualList(top: Float, visible_height: Float)
}

pub fn new_virtual_list() -> VirtualList {
  VirtualList(top: 0.0, visible_height: 0.0)
}

pub fn virtual_list(
  virtual_list: VirtualList,
  to_msg: fn(VirtualList) -> msg,
  array array: iv.Array(item),
  height height: Float,
  view view: fn(Int, item, Attribute(msg)) -> #(String, element.Element(msg)),
) -> Element(msg) {
  let length = iv.size(array)

  let size =
    attribute.styles([
      #("height", float.to_string(height) <> "px"),
      #("width", "100%"),
    ])

  let count =
    float.ceiling(virtual_list.visible_height /. height) |> float.truncate

  let offset = { virtual_list.top /. height } |> float.truncate

  let start = int.max(0, offset - 4)
  let end = int.min(length, offset + count + 4)

  element.element(
    "virtual-list",
    [
      attribute.attribute("stride", float.to_string(height)),
      event.on("scroll-change", {
        use virtual_list <- decode.field("detail", {
          use top <- decode.field("top", decode.float)
          use visible_height <- decode.field("visible_height", decode.float)
          decode.success(VirtualList(top:, visible_height:))
        })
        decode.success(to_msg(virtual_list))
      }),
    ],
    [
      html.div(
        [
          attribute.style(
            "height",
            float.to_string(int.to_float(start) *. height) <> "px",
          ),
        ],
        [],
      ),
      keyed.fragment(
        iv.slice_clamped(array, start, end - start)
        |> iv.index_fold_right([], fn(acc, item, index) {
          [view(start + index, item, size), ..acc]
        }),
      ),
      html.div(
        [
          attribute.style(
            "height",
            float.to_string(int.to_float(length - end) *. height) <> "px",
          ),
        ],
        [],
      ),
    ],
  )
}

pub opaque type VirtualGrid {
  VirtualGrid(top: Float, visible_height: Float, width: Float)
}

pub fn new_virtual_grid() -> VirtualGrid {
  VirtualGrid(top: 0.0, visible_height: 0.0, width: 0.0)
}

pub fn virtual_grid(
  virtual_grid: VirtualGrid,
  to_msg: fn(VirtualGrid) -> msg,
  array array: iv.Array(item),
  max_cell_width max_cell_width: Float,
  gap_x gap_x: Float,
  gap_y gap_y: Float,
  ratio ratio: Float,
  view view: fn(Int, item, Attribute(msg)) -> #(String, element.Element(msg)),
) -> Element(msg) {
  let size = iv.size(array)

  let width = virtual_grid.width

  let raw = width /. max_cell_width

  let columns = case raw <=. 1.5 {
    True -> 1
    False -> float.truncate(raw) + 1
  }
  let columns_float = int.to_float(columns)

  let cell_width =
    { width -. { columns_float -. 1.0 } *. gap_x } /. columns_float
  let cell_height = cell_width /. ratio
  let stride = cell_height +. gap_y

  let rows = { size + columns - 1 } / columns

  let row_offset = { virtual_grid.top /. stride } |> float.truncate
  let row_count =
    float.ceiling(virtual_grid.visible_height /. stride) |> float.truncate

  let start_row = int.max(0, row_offset - 4)
  let end_row = int.min(rows, row_offset + row_count + 4)

  let cell_size =
    attribute.styles([
      #("height", float.to_string(cell_height) <> "px"),
      #("width", float.to_string(cell_width) <> "px"),
    ])

  let start = start_row * columns
  let end = int.min(size, end_row * columns)

  element.element(
    "virtual-grid",
    [
      attribute.attribute("stride", float.to_string(stride)),
      event.on("scroll-change", {
        use virtual_grid <- decode.field("detail", {
          use top <- decode.field("top", decode.float)
          use visible_height <- decode.field("visible_height", decode.float)
          use width <- decode.field("width", decode.float)
          decode.success(VirtualGrid(top:, visible_height:, width:))
        })
        decode.success(to_msg(virtual_grid))
      }),
    ],
    [
      html.div(
        [
          attribute.style(
            "height",
            float.to_string(int.to_float(start_row) *. stride) <> "px",
          ),
        ],
        [],
      ),
      keyed.div(
        [
          attribute.style("display", "grid"),
          attribute.style(
            "grid-template-columns",
            "repeat("
              <> int.to_string(columns)
              <> ", "
              <> float.to_string(cell_width)
              <> "px)",
          ),
          attribute.style("column-gap", float.to_string(gap_x) <> "px"),
          attribute.style("row-gap", float.to_string(gap_y) <> "px"),
        ],
        iv.slice_clamped(array, start, int.max(0, end - start))
          |> iv.index_fold_right([], fn(acc, item, index) {
            [view(start + index, item, cell_size), ..acc]
          }),
      ),
      html.div(
        [
          attribute.style(
            "height",
            float.to_string(int.to_float(int.max(0, rows - end_row)) *. stride)
              <> "px",
          ),
        ],
        [],
      ),
    ],
  )
}

@external(javascript, "./scroll_component_ffi.mjs", "registerVirtualList")
fn register_virtual_list() -> Nil

@external(javascript, "./scroll_component_ffi.mjs", "getScrollData")
fn get_scroll_data(root: Dynamic) -> #(Float, Float, Float, Float, Float)

@external(javascript, "./scroll_component_ffi.mjs", "onScrollOrResize")
fn on_scroll_or_resize(root: Dynamic, callback: fn() -> Nil) -> fn() -> Nil

@external(javascript, "./scroll_component_ffi.mjs", "setScrollTop")
fn set_scroll_top(root: Dynamic, top: Float) -> Nil

@external(javascript, "./scroll_component_ffi.mjs", "listenPointerDrag")
fn listen_pointer_drag(
  on_move: fn(Float, Float) -> Nil,
  on_end: fn() -> Nil,
) -> Nil

//! MODEL -----------------------------------------------------------------------

//! MODEL -----------------------------------------------------------------------

type Model {
  Model(
    top: Float,
    outer_height: Float,
    inner_height: Float,
    padding_right: Float,
    right: Float,
    cursor_inside: Bool,
    cursor: #(Float, Float),
    drag_start: Option(#(Float, Float)),
    show: Bool,
    keep_visible: Bool,
    hide_generation: Int,
    root: Option(Dynamic),
  )
}

fn init(_) -> #(Model, Effect(Msg)) {
  #(
    Model(
      top: 0.0,
      outer_height: 0.0,
      inner_height: 0.0,
      padding_right: 0.0,
      right: 0.0,
      cursor_inside: False,
      cursor: #(0.0, 0.0),
      drag_start: None,
      show: False,
      keep_visible: False,
      hide_generation: 0,
      root: None,
    ),
    effect.before_paint(fn(dispatch, root) {
      dispatch(RootReady(root))
      on_scroll_or_resize(root, fn() {
        let #(top, outer_height, inner_height, padding_right, right) =
          get_scroll_data(root)
        dispatch(UserScrolled(
          top:,
          outer_height:,
          inner_height:,
          padding_right:,
          right:,
        ))
      })
      let #(top, outer_height, inner_height, padding_right, right) =
        get_scroll_data(root)
      dispatch(UserScrolled(
        top:,
        outer_height:,
        inner_height:,
        padding_right:,
        right:,
      ))

      Nil
    }),
  )
}

//! UPDATE ----------------------------------------------------------------------

type Msg {
  UserScrolled(
    top: Float,
    outer_height: Float,
    inner_height: Float,
    padding_right: Float,
    right: Float,
  )
  RootReady(root: Dynamic)
  ScrollIdle(generation: Int)
  TrackPressed(offset_y: Float)
  CursorEntered(x: Float, y: Float)
  CursorMoved(x: Float, y: Float)
  CursorLeaved
  DragStarted
  DragFinished
}

fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    UserScrolled(top:, outer_height:, inner_height:, padding_right:, right:) ->
      case top != model.top {
        False -> #(
          Model(..model, outer_height:, inner_height:, padding_right:, right:),
          effect.none(),
        )
        True -> {
          let generation = model.hide_generation + 1

          #(
            Model(
              ..model,
              top:,
              outer_height:,
              inner_height:,
              padding_right:,
              right:,
              show: True,
              keep_visible: True,
              hide_generation: generation,
            ),
            effect.from(fn(dispatch) {
              let _ =
                promise.wait(1000)
                |> promise.tap(fn(_) { dispatch(ScrollIdle(generation:)) })

              Nil
            }),
          )
        }
      }
    RootReady(root:) -> #(Model(..model, root: Some(root)), effect.none())
    ScrollIdle(generation:) ->
      case generation == model.hide_generation {
        False -> #(model, effect.none())
        True -> #(
          Model(
            ..model,
            keep_visible: False,
            show: model.drag_start != None
              || model.cursor_inside
              && model.right -. model.cursor.0 <. 48.0,
          ),
          effect.none(),
        )
      }
    TrackPressed(offset_y:) -> {
      let scrollable = model.inner_height -. model.outer_height
      let thumb_height =
        float.max(
          48.0,
          model.outer_height *. model.outer_height /. model.inner_height,
        )
      let scroll_top =
        float.clamp(
          { offset_y -. thumb_height /. 2.0 }
            *. scrollable
            /. { model.outer_height -. thumb_height },
          min: 0.0,
          max: scrollable,
        )

      #(
        Model(
          ..model,
          drag_start: Some(#(model.cursor.1, scroll_top)),
          show: True,
        ),
        effect.batch([
          scroll_to(model, scroll_top),
          effect.before_paint(fn(dispatch, _root) {
            listen_pointer_drag(
              fn(x, y) { dispatch(CursorMoved(x:, y:)) },
              fn() { dispatch(DragFinished) },
            )
          }),
        ]),
      )
    }
    CursorEntered(x:, y:) -> #(
      Model(
        ..model,
        cursor_inside: True,
        cursor: #(x, y),
        show: model.keep_visible || model.right -. x <. 48.0,
      ),
      effect.none(),
    )
    CursorMoved(x:, y:) ->
      case model.drag_start {
        None -> #(
          Model(
            ..model,
            cursor: #(x, y),
            show: model.keep_visible
              || model.cursor_inside
              && model.right -. x <. 48.0,
          ),
          effect.none(),
        )
        Some(#(start_y, start_top)) -> {
          let scrollable = model.inner_height -. model.outer_height
          let thumb_height =
            float.max(
              48.0,
              model.outer_height *. model.outer_height /. model.inner_height,
            )
          let scroll_top =
            float.clamp(
              start_top
                +. { y -. start_y }
                *. scrollable
                /. { model.outer_height -. thumb_height },
              min: 0.0,
              max: scrollable,
            )

          #(
            Model(..model, cursor: #(x, y), show: True),
            scroll_to(model, scroll_top),
          )
        }
      }
    CursorLeaved -> #(
      Model(
        ..model,
        cursor_inside: False,
        show: model.keep_visible || model.drag_start != None,
      ),
      effect.none(),
    )
    DragStarted -> #(
      Model(..model, drag_start: Some(#(model.cursor.1, model.top)), show: True),
      effect.before_paint(fn(dispatch, _root) {
        listen_pointer_drag(fn(x, y) { dispatch(CursorMoved(x:, y:)) }, fn() {
          dispatch(DragFinished)
        })
      }),
    )
    DragFinished -> {
      let generation = model.hide_generation + 1

      #(
        Model(
          ..model,
          drag_start: None,
          keep_visible: True,
          hide_generation: generation,
        ),
        effect.from(fn(dispatch) {
          let _ =
            promise.wait(1000)
            |> promise.tap(fn(_) { dispatch(ScrollIdle(generation:)) })

          Nil
        }),
      )
    }
  }
}

fn scroll_to(model: Model, top: Float) -> Effect(Msg) {
  case model.root {
    Some(root) -> effect.from(fn(_dispatch) { set_scroll_top(root, top) })
    None ->
      effect.before_paint(fn(_dispatch, root) { set_scroll_top(root, top) })
  }
}

//! VIEW ------------------------------------------------------------------------

fn view(model: Model) {
  let thumb_height =
    float.max(
      48.0,
      model.outer_height *. model.outer_height /. model.inner_height,
    )
  let thumb_top =
    model.top
    /. { model.inner_height -. model.outer_height }
    *. { model.outer_height -. thumb_height }

  html.div(
    [
      event.on("pointerenter", {
        use x <- decode.field("clientX", decode.float)
        use y <- decode.field("clientY", decode.float)
        decode.success(CursorEntered(x:, y:))
      }),
      event.on("pointermove", {
        use x <- decode.field("clientX", decode.float)
        use y <- decode.field("clientY", decode.float)
        decode.success(CursorMoved(x:, y:))
      }),
      event.on("pointerleave", decode.success(CursorLeaved)),
    ],
    [
      case model.inner_height >. model.outer_height {
        False -> element.none()
        True ->
          html.div(
            [
              attribute.class("sticky top-0 z-10 h-0"),
              attribute.style(
                "margin-right",
                "-" <> float.to_string(model.padding_right) <> "px",
              ),
            ],
            [
              html.div(
                [
                  attribute.class(
                    "absolute top-0 right-0 min-w-2.5 transition-opacity duration-300 ease-scrollbar",
                  ),
                  attribute.style(
                    "width",
                    float.to_string(model.padding_right) <> "px",
                  ),
                  attribute.classes([
                    #("opacity-100", model.show),
                    #("opacity-0", !model.show),
                  ]),
                  attribute.style(
                    "height",
                    float.to_string(model.outer_height) <> "px",
                  ),
                ],
                [
                  html.div(
                    [
                      attribute.class(
                        "group absolute top-0 right-0 h-full w-2.5",
                      ),
                      event.on("mousedown", {
                        use offset_y <- decode.field("offsetY", decode.float)
                        decode.success(TrackPressed(offset_y:))
                      })
                        |> event.prevent_default,
                    ],
                    [
                      html.div(
                        [
                          attribute.class(
                            "absolute right-0 w-2.5 rounded-full transition-colors duration-200 ease-scrollbar",
                          ),
                          attribute.classes([
                            #(
                              "bg-scrollbar-thumb-active",
                              model.drag_start != None,
                            ),
                            #(
                              "bg-scrollbar-thumb group-hover:bg-scrollbar-thumb-hover",
                              model.drag_start == None,
                            ),
                          ]),
                          attribute.style(
                            "height",
                            thumb_height
                            |> float.to_string
                              <> "px",
                          ),
                          attribute.style(
                            "top",
                            thumb_top
                            |> float.to_string
                              <> "px",
                          ),
                          event.on_mouse_down(DragStarted)
                            |> event.prevent_default
                            |> event.stop_propagation,
                        ],
                        [],
                      ),
                    ],
                  ),
                ],
              ),
            ],
          )
      },
      component.default_slot([], []),
    ],
  )
}
