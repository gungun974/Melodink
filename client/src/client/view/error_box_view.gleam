import client/icon
import gleam/option.{type Option, None, Some}
import lustre/attribute
import lustre/element.{type Element}
import lustre/element/html
import lustre/event

pub fn element(title title: String, message message: String) {
  html.div(
    [
      attribute.class(
        "bg-card text-danger flex items-center gap-4 rounded-sm px-4 py-2",
      ),
    ],
    [
      icon.dialog_warning([attribute.class("h-8")]),
      html.div(
        [
          attribute.class(
            "flex flex-1 flex-col items-start justify-center text-left",
          ),
        ],
        [
          html.span([attribute.class("text-base-medium")], [
            html.text(title),
          ]),
          html.span([attribute.class("text-sm")], [html.text(message)]),
        ],
      ),
    ],
  )
}
