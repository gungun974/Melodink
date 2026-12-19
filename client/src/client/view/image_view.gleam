import client/context.{type Context}
import gleam/option.{None, Some}
import gleam/uri
import lustre/attribute.{type Attribute}
import lustre/element.{type Element}
import lustre/element/html

pub fn network(
  ctx: Context,
  url url: String,
  attributes attributes: List(Attribute(msg)),
) -> Element(msg) {
  html.img([
    attribute.src(case ctx.media_token {
      Some(media_token) ->
        ctx.server.url
        <> url
        <> "?media_token="
        <> uri.percent_encode(media_token)
      None -> ctx.server.url <> url
    }),
    attribute.attribute("decoding", "async"),
    ..attributes
  ])
}
