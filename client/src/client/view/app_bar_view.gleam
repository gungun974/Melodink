import client/icon
import gleam/option.{type Option, None, Some}
import lustre/attribute
import lustre/element.{type Element}
import lustre/element/html
import lustre/event

pub fn element(
  title title: String,
  back back: Option(msg),
  children children: List(Element(msg)),
) {
  html.div(
    [
      attribute.class("flex h-14 items-center justify-between bg-black/8"),
    ],
    [
      html.div(
        [
          attribute.class("flex-1"),
        ],
        [
          case back {
            Some(msg) ->
              html.button(
                [
                  attribute.class("cursor-pointer p-4 text-white"),
                  event.on_click(msg),
                ],
                [
                  icon.arrow_left([
                    attribute.class("h-6"),
                  ]),
                ],
              )
            None -> element.none()
          },
        ],
      ),
      html.h1(
        [
          attribute.class("text-xl text-white"),
        ],
        [
          html.text(title),
        ],
      ),
      html.div(
        [
          attribute.class("flex-1"),
        ],
        children,
      ),
    ],
  )
}
