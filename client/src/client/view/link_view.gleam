import client/entity.{type Artist}
import client/route
import gleam/list
import lustre/attribute.{type Attribute}
import lustre/element.{type Element}
import lustre/element/html

pub fn artists(
  artists: List(Artist),
  attributes: List(Attribute(msg)),
) -> Element(msg) {
  html.div(
    attributes,
    artists
      |> list.map(artist)
      |> list.intersperse(element.text(", ")),
  )
}

pub fn artist(artist: Artist) -> Element(msg) {
  html.a(
    [
      attribute.class("hover:underline"),
      route.href(route.ShowArtist(artist.id)),
    ],
    [html.text(artist.name)],
  )
}

pub fn albums(
  albums: List(entity.Album),
  attributes: List(Attribute(msg)),
) -> Element(msg) {
  html.div(
    attributes,
    albums
      |> list.map(album)
      |> list.intersperse(element.text(", ")),
  )
}

pub fn album(album: entity.Album) -> Element(msg) {
  html.a(
    [
      attribute.class("hover:underline"),
      route.href(route.ShowAlbum(album.id)),
    ],
    [html.text(album.name)],
  )
}
