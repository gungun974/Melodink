import client/component/scroll_component
import client/context.{type Context}
import client/database
import client/entity.{type Track}
import client/form/search_component
import client/helper
import client/player
import client/view/tracks_list_view
import gleam/int
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/order
import gleam/string
import gleam/time/timestamp
import glindex/transaction.{type TransactionError}
import iv
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import t

//! MODEL -----------------------------------------------------------------------

pub opaque type Model {
  Model(
    search: String,
    tracks: iv.Array(Track),
    searched_tracks: iv.Array(Track),
    virtual_list: scroll_component.VirtualList,
  )
}

pub fn init(ctx: Context) -> #(Model, Effect(Msg), Option(player.Command)) {
  #(
    Model(
      search: "",
      tracks: iv.new(),
      searched_tracks: iv.new(),
      virtual_list: scroll_component.new_virtual_list(),
    ),
    database.list_all_tracks(ctx.db, DatabaseReturnedTracks),
    None,
  )
}

//! UPDATE ----------------------------------------------------------------------

pub type Msg {
  UserChangedSearchField(search: String)
  DatabaseReturnedTracks(Result(List(Track), TransactionError))
  VirtualListUpdated(scroll_component.VirtualList)
  UserLoadedTracks(index: Int, track: Track)
  UserClickedPlay
  UserClickedPause
}

pub fn update(
  _ctx: Context,
  model: Model,
  msg: Msg,
) -> #(Model, Effect(Msg), Option(player.Command)) {
  case msg {
    UserChangedSearchField(search:) -> #(
      Model(
        ..model,
        search:,
        searched_tracks: compute_search(search:, tracks: model.tracks),
      ),
      effect.none(),
      None,
    )
    DatabaseReturnedTracks(Ok(tracks)) -> {
      let tracks =
        tracks
        |> list.sort(fn(a, b) {
          timestamp.compare(b.added_at, a.added_at)
          |> order.break_tie(string.compare(
            list.map(a.albums, fn(album) {
              string.lowercase(album.name) <> "#" <> album.id
            })
              |> string.join("#"),
            list.map(b.albums, fn(album) {
              string.lowercase(album.name) <> "#" <> album.id
            })
              |> string.join("#"),
          ))
          |> order.break_tie(int.compare(a.disc_number, b.disc_number))
          |> order.break_tie(int.compare(a.track_number, b.track_number))
          |> order.break_tie(string.compare(a.title, b.title))
        })
        |> iv.from_list

      #(
        Model(
          ..model,
          tracks:,
          searched_tracks: compute_search(search: model.search, tracks:),
        ),
        effect.none(),
        None,
      )
    }
    DatabaseReturnedTracks(_) -> todo
    VirtualListUpdated(virtual_list) -> #(
      Model(..model, virtual_list:),
      effect.none(),
      None,
    )
    UserLoadedTracks(_index, track:) -> {
      case iv.find_index(model.tracks, fn(a) { a.id == track.id }) {
        Error(_) -> #(model, effect.none(), None)
        Ok(index) -> #(
          model,
          effect.none(),
          Some(player.LoadTracks(
            source: player.TracksSource(iv.to_list(model.tracks)),
            start_at: index,
          )),
        )
      }
    }
    UserClickedPlay -> #(model, effect.none(), Some(player.Play))
    UserClickedPause -> #(model, effect.none(), Some(player.Pause))
  }
}

fn compute_search(
  search search: String,
  tracks tracks: iv.Array(Track),
) -> iv.Array(Track) {
  let terms =
    search
    |> helper.normalize_search
    |> string.trim
    |> string.replace(",", " ")
    |> string.replace("_", " ")
    |> string.replace("-", " ")
    |> string.split(" ")
    |> list.filter(fn(term) { term != "" })

  case terms {
    [] -> tracks
    _ ->
      iv.filter(tracks, fn(track) {
        let albums =
          list.flat_map(track.albums, fn(album) {
            [album.name, ..list.map(album.artists, fn(artist) { artist.name })]
          })

        let artists = list.map(track.artists, fn(artist) { artist.name })

        let field =
          [[track.title], albums, artists]
          |> list.flatten
          |> string.join(" ")
          |> helper.normalize_search

        list.all(terms, fn(term) { string.contains(field, term) })
      })
  }
}

//! VIEW ------------------------------------------------------------------------

pub fn view(ctx: Context, model: Model) -> Element(Msg) {
  html.div([attribute.class("flex min-h-0 flex-1 flex-col gap-4 pt-4")], [
    html.div([attribute.class("px-6")], [
      search_component.element(
        label: t.general__search(ctx.locale),
        value: model.search,
        on_change: UserChangedSearchField,
        error: "",
        disabled: False,
        attributes: [],
      ),
    ]),
    scroll_component.element([attribute.class("min-h-0 flex-1 px-6")], {
      let modules = [
        tracks_list_view.Index(show_track_number: True, offset: 0),
        tracks_list_view.Title(show_cover: True),
        tracks_list_view.Album,
        tracks_list_view.LastPlayed,
        tracks_list_view.PlayedCount,
        tracks_list_view.DateAdded,
        tracks_list_view.Quality,
        tracks_list_view.Duration,
        tracks_list_view.MoreActions(fn(_, _) { todo }),
      ]

      [
        tracks_list_view.header(ctx, modules:),
        tracks_list_view.rows(
          ctx,
          model.virtual_list,
          VirtualListUpdated,
          modules:,
          tracks: model.searched_tracks,
          on_load_tracks: UserLoadedTracks,
          on_play: UserClickedPlay,
          on_pause: UserClickedPause,
        ),
      ]
    }),
  ])
}
