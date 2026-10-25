import client/context.{type Context}
import lustre/attribute
import lustre/element.{type Element}
import lustre/element/html

//! VIEW ------------------------------------------------------------------------

pub fn view(_ctx: Context) -> Element(msg) {
  html.div(
    [
      attribute.class("flex flex-1 flex-col items-center justify-center gap-4"),
    ],
    [
      html.img([
        attribute.class("p-24"),
        attribute.src("/melodink_fulllogo.png"),
      ]),
    ],
  )
}
