import client/icon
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
      html.div([attribute.class("group flex items-center gap-4 px-4")], [
        icon.system_search([
          attribute.class(
            "group-focus-within:text-primary h-5 w-5 shrink-0 text-neutral-300 group-focus-within:brightness-140",
          ),
        ]),
        html.input([
          attribute.class(
            "peer flex min-h-10 min-w-0 flex-1 items-center border-none pt-3 text-sm text-white outline-none",
          ),
          attribute.type_(type_),
          attribute.placeholder(" "),
          attribute.value(value),
          event.on_input(on_change),
          attribute.disabled(is_disabled),
          ..attributes
        ]),
        case value {
          "" -> element.none()
          _ ->
            html.button(
              [
                attribute.class(
                  "group-focus-within:text-primary -mr-4 flex shrink-0 cursor-pointer items-center self-stretch px-4 text-neutral-300 group-focus-within:brightness-140 hover:text-white",
                ),
                attribute.type_("button"),
                attribute.disabled(is_disabled),
                event.on_click(on_change("")),
              ],
              [icon.window_close([attribute.class("h-5 w-5")])],
            )
        },
        html.h3(
          [
            attribute.class(
              "pointer-events-none absolute top-2.5 left-13 text-sm text-neutral-300 transition-all duration-150",
            ),
            attribute.class(
              "peer-not-placeholder-shown:top-0.5 peer-not-placeholder-shown:text-xs peer-focus:top-0.5 peer-focus:text-xs",
            ),
          ],
          [
            html.text(label),
          ],
        ),
      ]),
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
