import lustre/attribute.{type Attribute}
import lustre/element.{type Element}
import lustre/element/html
import lustre/event

pub fn element(
  type_ type_: String,
  label label: String,
  value value: String,
  on_change on_change: fn(String) -> msg,
  error error: String,
  disabled is_disabled: Bool,
  attributes attributes: List(Attribute(msg)),
) -> Element(msg) {
  html.label(
    [
      attribute.class(
        "bg-field relative flex flex-col rounded-lg hover:brightness-110 focus:brightness-110",
      ),
    ],
    [
      html.input([
        attribute.class(
          "peer flex min-h-10 flex-1 items-center border-none px-4 pt-3 text-sm text-white outline-none",
        ),
        attribute.type_(type_),
        attribute.placeholder(" "),
        attribute.value(value),
        event.on_input(on_change),
        attribute.disabled(is_disabled),
        ..attributes
      ]),
      html.h3(
        [
          attribute.class(
            "pointer-events-none absolute top-2.5 left-4 text-sm text-neutral-300 transition-all duration-150",
          ),
          attribute.class(
            "peer-not-placeholder-shown:top-0.5 peer-not-placeholder-shown:text-xs peer-focus:top-0.5 peer-focus:text-xs",
          ),
        ],
        [
          html.text(label),
        ],
      ),
      html.span(
        [
          attribute.class(
            "text-danger -mt-1 overflow-hidden px-4 pb-1 text-xs transition-all duration-150",
          ),
          case error {
            "" -> attribute.class("max-h-0 opacity-0")
            _ -> attribute.class("max-h-5 opacity-100")
          },
        ],
        [
          html.text(case error {
            "" -> "\u{00A0}"
            error -> error
          }),
        ],
      ),
    ],
  )
}
