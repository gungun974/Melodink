import lustre/attribute.{type Attribute}
import lustre/element.{type Element}
import lustre/element/html

pub type Variant {
  Primary
  Secondary
  Neutral
  Danger
}

pub fn button(
  variant variant: Variant,
  disabled is_disabled: Bool,
  attributes attributes: List(Attribute(msg)),
  children children: List(Element(msg)),
) {
  html.button(
    [
      attribute.class(
        "flex h-10 items-center justify-center rounded-lg px-4 text-center text-sm text-white hover:brightness-103",
      ),
      attribute.disabled(is_disabled),
      case variant {
        Primary -> attribute.class("bg-primary")
        Secondary -> attribute.class("bg-secondary")
        Neutral -> attribute.class("bg-neutral")
        Danger -> attribute.class("bg-danger")
      },
      ..attributes
    ],
    children,
  )
}

pub fn a(
  variant variant: Variant,
  disabled is_disabled: Bool,
  attributes attributes: List(Attribute(msg)),
  children children: List(Element(msg)),
) {
  html.a(
    [
      attribute.class(
        "flex h-10 items-center justify-center rounded-lg px-4 text-center text-sm text-white hover:brightness-103",
      ),
      attribute.disabled(is_disabled),
      case variant {
        Primary -> attribute.class("bg-primary")
        Secondary -> attribute.class("bg-secondary")
        Neutral -> attribute.class("bg-neutral")
        Danger -> attribute.class("bg-danger")
      },
      ..attributes
    ],
    children,
  )
}
