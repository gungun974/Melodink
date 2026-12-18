import client/api
import client/auth
import client/component/scroll_component
import client/component/seekbar_component
import client/context.{type Context, Context}
import client/database
import client/navigate
import client/page.{type Page}
import client/page/login_page
import client/player
import client/route.{type Route}
import client/sync
import client/theme
import client/view/loader_view
import client/view/player_view
import gleam/javascript/promise
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/uri
import glindex.{type Database}
import lustre
import lustre/attribute
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/element/keyed
import t.{type Locale}
import youid/uuid

//! MAIN ------------------------------------------------------------------------

pub fn main() {
  theme.apply(theme.cyan)

  let assert Ok(_) = loader_view.register()

  let assert Ok(_) = scroll_component.register()

  let assert Ok(_) = seekbar_component.register()

  let locale = t.auto_()

  case auth.fetch_server(), auth.fetch_logged_user(), auth.fetch_logged_auth() {
    Ok(server), Ok(user), Ok(auth) -> {
      let media_token = case auth {
        auth.Cookie -> None
        auth.LocalStorage(media_token:, ..) -> Some(media_token)
      }

      let route = case navigate.initial_uri() {
        Ok(uri) -> route.parse(uri)
        Error(_) -> route.Home
      }

      database.connect(server.id, user.id)
      |> promise.tap(fn(db) {
        case db {
          Error(_) -> todo
          Ok(db) -> {
            let app = lustre.application(init, update, view)

            let assert Ok(_) =
              lustre.start(app, "#app", #(
                server,
                route,
                locale,
                db,
                media_token,
              ))
          }
        }
      })

      Nil
    }
    _, _, _ -> login_page.start()
  }
}

//! MODEL -----------------------------------------------------------------------

type Model {
  Model(
    server: auth.Server,
    route: Route,
    pages: List(#(String, Page)),
    forward_pages: List(#(String, Page)),
    locale: Locale,
    db: Database,
    media_token: Option(String),
    sync: sync.Model,
    player: player.Player,
  )
}

fn init(
  args: #(auth.Server, Route, Locale, Database, Option(String)),
) -> #(Model, Effect(Msg)) {
  let #(server, route, locale, db, media_token) = args

  let #(sync, sync_effect) = sync.init(server.url, db)

  let #(player, player_effect) = player.init(server.url, media_token)

  let ctx =
    Context(current_route: route, locale:, db:, server:, media_token:, player:)

  let #(page, page_effect, player_command) = new_page(page.init(ctx, route))

  let #(player, player_command_effect) =
    run_player_command(player, player_command)

  #(
    Model(
      server:,
      route:,
      pages: [page],
      forward_pages: [],
      locale:,
      db:,
      media_token:,
      sync:,
      player:,
    ),
    effect.batch([
      navigate.init(NavigatorSentOperation),
      page_effect,
      case route == route.Logout {
        True -> api.logout(server.url, ApiReturnedLogout)
        False -> effect.none()
      },
      sync_effect |> effect.map(SyncSentMsg),
      player_effect |> effect.map(PlayerSentMsg),
      player_command_effect,
    ]),
  )
}

fn new_page(
  wrapped: #(Page, effect.Effect(page.Msg), Option(player.Command)),
) -> #(#(String, Page), effect.Effect(Msg), Option(player.Command)) {
  let id = uuid.v4_string()
  #(
    #(id, wrapped.0),
    effect.map(wrapped.1, PageSentMsg(id:, msg: _)),
    wrapped.2,
  )
}

fn run_player_command(
  model_player: player.Player,
  command: Option(player.Command),
) -> #(player.Player, Effect(Msg)) {
  case command {
    Some(command) -> {
      let #(model_player, player_effect) = player.command(model_player, command)

      #(model_player, player_effect |> effect.map(PlayerSentMsg))
    }
    None -> #(model_player, effect.none())
  }
}

fn remove_page(ctx: Context, page: Page) -> effect.Effect(Msg) {
  let #(page, page_effect) = page.uninit(ctx, page)

  effect.map(page_effect, UninitPageSentMsg(page:, msg: _))
}

//! UPDATE ----------------------------------------------------------------------

type Msg {
  NavigatorSentOperation(navigate.Operation)
  PageSentMsg(id: String, msg: page.Msg)
  UninitPageSentMsg(page: page.Page, msg: page.Msg)
  BrowserDeletedAuth
  ApiReturnedLogout
  SyncSentMsg(sync.Msg)
  PlayerSentMsg(player.Msg)
  UserSentPlayerCommand(player.Command)
}

fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    NavigatorSentOperation(operation) -> {
      let route = route.parse(operation.url)

      case route == route.Logout {
        True -> #(model, api.logout(model.server.url, ApiReturnedLogout))
        False ->
          case operation {
            navigate.Push(..) -> {
              let ctx =
                Context(
                  current_route: route,
                  locale: model.locale,
                  db: model.db,
                  server: model.server,
                  media_token: model.media_token,
                  player: model.player,
                )

              let #(page, page_effect, player_command) =
                new_page(page.init(ctx, route))

              let #(player, player_effect) =
                run_player_command(model.player, player_command)

              #(
                Model(
                  ..model,
                  route:,
                  pages: [page, ..model.pages],
                  forward_pages: [],
                  player:,
                ),
                effect.batch([
                  navigate.commit(operation, page.0),
                  page_effect,
                  player_effect,
                  effect.batch(
                    list.map(model.forward_pages, fn(entry) {
                      remove_page(ctx, entry.1)
                    }),
                  ),
                ]),
              )
            }
            navigate.Replace(..) -> {
              let ctx =
                Context(
                  current_route: route,
                  locale: model.locale,
                  db: model.db,
                  server: model.server,
                  media_token: model.media_token,
                  player: model.player,
                )

              let #(page, page_effect, player_command) =
                new_page(page.init(ctx, route))

              let #(player, player_effect) =
                run_player_command(model.player, player_command)

              #(
                Model(
                  ..model,
                  route:,
                  pages: case model.pages {
                    [] -> [page]
                    [_, ..pages] -> [page, ..pages]
                  },
                  player:,
                ),
                effect.batch([
                  navigate.commit(operation, page.0),
                  page_effect,
                  player_effect,
                  case model.pages {
                    [] -> effect.none()
                    [page, ..] -> remove_page(ctx, page.1)
                  },
                ]),
              )
            }
            navigate.Forward(page_id:, ..) -> {
              let ctx =
                Context(
                  current_route: route,
                  locale: model.locale,
                  db: model.db,
                  server: model.server,
                  media_token: model.media_token,
                  player: model.player,
                )

              case list.key_pop(model.forward_pages, page_id) {
                Ok(#(page, forward_pages)) -> {
                  #(
                    Model(
                      ..model,
                      route:,
                      pages: [#(page_id, page), ..model.pages],
                      forward_pages:,
                    ),
                    effect.none(),
                  )
                }
                Error(_) -> {
                  let #(page, page_effect, player_command) =
                    new_page(page.init(ctx, route))

                  let #(player, player_effect) =
                    run_player_command(model.player, player_command)

                  #(
                    Model(
                      ..model,
                      route:,
                      pages: [page, ..model.pages],
                      player:,
                    ),
                    effect.batch([page_effect, player_effect]),
                  )
                }
              }
            }
            navigate.Back(page_id:, ..) -> {
              let ctx =
                Context(
                  current_route: route,
                  locale: model.locale,
                  db: model.db,
                  server: model.server,
                  media_token: model.media_token,
                  player: model.player,
                )

              case model.pages {
                [] -> #(model, effect.none())
                [current_page] -> {
                  let #(page, page_effect, player_command) =
                    new_page(page.init(ctx, route))

                  let #(player, player_effect) =
                    run_player_command(model.player, player_command)

                  #(
                    Model(
                      ..model,
                      route:,
                      pages: [page],
                      forward_pages: [current_page, ..model.forward_pages],
                      player:,
                    ),
                    effect.batch([page_effect, player_effect]),
                  )
                }
                [current_page, previous_page, ..pages]
                  if previous_page.0 == page_id
                -> {
                  #(
                    Model(
                      ..model,
                      route:,
                      pages: [previous_page, ..pages],
                      forward_pages: [current_page, ..model.forward_pages],
                    ),
                    effect.none(),
                  )
                }
                [current_page, previous_page, ..pages] -> {
                  let #(page, page_effect, player_command) =
                    new_page(page.init(ctx, route))

                  let #(player, player_effect) =
                    run_player_command(model.player, player_command)

                  #(
                    Model(
                      ..model,
                      route:,
                      pages: [page, ..pages],
                      forward_pages: [current_page, ..model.forward_pages],
                      player:,
                    ),
                    effect.batch([
                      page_effect,
                      player_effect,
                      remove_page(ctx, previous_page.1),
                    ]),
                  )
                }
              }
            }
          }
      }
    }
    PageSentMsg(id:, msg:) -> {
      case list.key_find(model.pages, id) {
        Ok(page) -> {
          let ctx =
            Context(
              current_route: model.route,
              locale: model.locale,
              db: model.db,
              server: model.server,
              media_token: model.media_token,
              player: model.player,
            )

          let #(page, page_effect, player_command) = page.update(ctx, page, msg)

          let #(player, player_effect) =
            run_player_command(model.player, player_command)

          #(
            Model(..model, pages: list.key_set(model.pages, id, page), player:),
            effect.batch([
              effect.map(page_effect, PageSentMsg(id:, msg: _)),
              player_effect,
            ]),
          )
        }
        Error(_) -> #(model, effect.none())
      }
    }
    UninitPageSentMsg(page:, msg:) -> {
      let ctx =
        Context(
          current_route: model.route,
          locale: model.locale,
          db: model.db,
          server: model.server,
          media_token: model.media_token,
          player: model.player,
        )

      let #(page, page_effect, player_command) = page.update(ctx, page, msg)

      let #(player, player_effect) =
        run_player_command(model.player, player_command)

      #(
        Model(..model, player:),
        effect.batch([
          effect.map(page_effect, UninitPageSentMsg(page:, msg: _)),
          player_effect,
        ]),
      )
    }
    ApiReturnedLogout -> #(
      model,
      effect.from(fn(dispatch) {
        case auth.clear_logged_user() {
          Ok(_) -> dispatch(BrowserDeletedAuth)
          Error(_) -> todo
        }
      }),
    )
    BrowserDeletedAuth -> #(model, case uri.parse(route.path(route.Login)) {
      Ok(uri) -> navigate.load(uri)
      Error(_) -> effect.none()
    })
    SyncSentMsg(msg) -> {
      let #(sync, sync_effect) = sync.update(model.sync, msg)

      #(Model(..model, sync:), sync_effect |> effect.map(SyncSentMsg))
    }
    PlayerSentMsg(msg) -> {
      let #(player, player_effect) = player.update(model.player, msg)

      #(Model(..model, player:), player_effect |> effect.map(PlayerSentMsg))
    }
    UserSentPlayerCommand(player_command) -> {
      let #(player, player_effect) =
        run_player_command(model.player, Some(player_command))

      #(Model(..model, player:), player_effect)
    }
  }
}

//! VIEW ------------------------------------------------------------------------

pub fn find_page(
  in list: List(#(String, Page)),
  one_that is_desired: fn(Page) -> Bool,
) -> #(Result(#(String, Page), Nil), List(#(String, Page))) {
  find_page_loop(list, is_desired, [])
}

fn find_page_loop(
  list: List(#(String, Page)),
  is_desired: fn(Page) -> Bool,
  checked: List(#(String, Page)),
) -> #(Result(#(String, Page), Nil), List(#(String, Page))) {
  case list {
    [] -> #(Error(Nil), list.reverse(checked))

    [first, ..rest] ->
      case is_desired(first.1) {
        True -> #(
          Ok(first),
          list.reverse(checked)
            |> list.append(rest),
        )

        False -> find_page_loop(rest, is_desired, [first, ..checked])
      }
  }
}

fn view(model: Model) -> Element(Msg) {
  let ctx =
    Context(
      current_route: model.route,
      locale: model.locale,
      db: model.db,
      server: model.server,
      media_token: model.media_token,
      player: model.player,
    )

  let pages = model.pages
  let forward_pages = model.forward_pages

  let #(player_page, pages) = find_page(pages, page.is_player_page)
  let #(player_page, forward_pages) = case player_page {
    Ok(page) -> #(Ok(page), forward_pages)
    Error(_) -> find_page(forward_pages, page.is_player_page)
  }
  let #(queue_page, pages) = find_page(pages, page.is_queue_page)
  let #(queue_page, forward_pages) = case queue_page {
    Ok(page) -> #(Ok(page), forward_pages)
    Error(_) -> find_page(forward_pages, page.is_queue_page)
  }

  html.div(
    [
      attribute.class("relative flex h-screen flex-col overflow-clip"),
    ],
    [
      html.div(
        [
          attribute.class("flex min-h-0 flex-1"),
        ],
        [
          html.aside(
            [
              attribute.class("flex flex-col justify-between bg-black/15"),
            ],
            [
              html.div(
                [
                  attribute.class("flex flex-col gap-4 p-4 text-white"),
                ],
                [
                  html.a([route.href(route.Home)], [html.text("Home")]),
                  html.a([route.href(route.ListTracks)], [
                    html.text("ListTracks"),
                  ]),
                  html.a([route.href(route.ListPlaylists)], [
                    html.text("ListPlaylists"),
                  ]),
                  html.a([route.href(route.ListAlbums)], [
                    html.text("ListAlbums"),
                  ]),
                  html.a([route.href(route.ListArtists)], [
                    html.text("ListArtists"),
                  ]),
                  html.a([route.href(route.Logout)], [html.text("Logout")]),
                ],
              ),
              player_view.side(ctx, UserSentPlayerCommand),
            ],
          ),
          case pages {
            [] -> element.none()
            [current_page, ..previous_pages] ->
              keyed.element(
                "main",
                [
                  attribute.class("relative flex flex-1 flex-col"),
                ],
                list.append(
                  list.map(previous_pages, fn(page) {
                    #(
                      page.0,
                      html.div(
                        [
                          attribute.class(
                            "app-background absolute inset-0 flex flex-col",
                          ),
                          attribute.inert(True),
                        ],
                        [
                          page.view(ctx, page.1)
                          |> element.map(PageSentMsg(id: page.0, msg: _)),
                        ],
                      ),
                    )
                  }),
                  [
                    #(
                      current_page.0,
                      html.div(
                        [
                          attribute.class(
                            "app-background absolute inset-0 flex flex-col",
                          ),
                          attribute.inert(
                            model.route == route.Player
                            || model.route == route.Queue,
                          ),
                        ],
                        [
                          page.view(ctx, current_page.1)
                          |> element.map(PageSentMsg(id: current_page.0, msg: _)),
                        ],
                      ),
                    ),
                    ..list.map(forward_pages, fn(page) {
                      #(
                        page.0,
                        html.div(
                          [
                            attribute.class(
                              "invisible absolute inset-0 flex flex-col",
                            ),
                          ],
                          [
                            page.view(ctx, page.1)
                            |> element.map(PageSentMsg(id: page.0, msg: _)),
                          ],
                        ),
                      )
                    })
                  ],
                ),
              )
          },
        ],
      ),
      dummy_playerbar(model.route != route.Player),
      case player_page {
        Error(_) -> element.none()
        Ok(page) ->
          html.div(
            [
              attribute.class("absolute inset-0 transition-transform"),
              case model.route == route.Player || model.route == route.Queue {
                True ->
                  attribute.class(
                    "translate-y-0 duration-450 ease-page-close starting:translate-y-full",
                  )
                False ->
                  attribute.class(
                    "translate-y-full duration-300 ease-page-open starting:translate-y-0",
                  )
              },
              attribute.inert(model.route != route.Player),
            ],
            [
              html.div(
                [attribute.class("app-background flex h-full flex-col")],
                [
                  page.view(ctx, page.1)
                  |> element.map(PageSentMsg(id: page.0, msg: _)),
                ],
              ),
            ],
          )
      },
      case queue_page {
        Error(_) -> element.none()
        Ok(page) ->
          html.div(
            [
              attribute.class("absolute inset-0 transition-transform"),
              case model.route == route.Queue {
                True ->
                  attribute.class(
                    "translate-y-0 duration-450 ease-page-close starting:translate-y-full",
                  )
                False ->
                  attribute.class(
                    "translate-y-full duration-300 ease-page-open starting:translate-y-0",
                  )
              },
              attribute.inert(model.route != route.Queue),
            ],
            [
              html.div(
                [attribute.class("app-background flex h-full flex-col")],
                [
                  html.div(
                    [
                      attribute.class("flex-1 flex-col"),
                    ],
                    [
                      page.view(ctx, page.1)
                      |> element.map(PageSentMsg(id: page.0, msg: _)),
                    ],
                  ),
                  dummy_playerbar(model.route != route.Player),
                ],
              ),
            ],
          )
      },
      html.div(
        [
          attribute.class(
            "absolute right-0 bottom-0 left-0 transition-transform duration-500 ease-player-bar",
          ),
          case model.route == route.Player {
            True -> attribute.class("translate-y-full")
            False -> attribute.class("translate-y-0")
          },
          attribute.inert(model.route == route.Player),
        ],
        [
          player_view.bar(ctx, UserSentPlayerCommand),
        ],
      ),
      loader_view.element(),
      html.div(
        [
          attribute.class(
            "absolute right-0 bottom-0 left-0 h-0 transition-transform duration-500 ease-player-bar",
          ),
          case model.route == route.Player {
            True -> attribute.class("translate-y-0")
            False -> attribute.class("-translate-y-15")
          },
        ],
        [
          sync.view(ctx, model.sync)
          |> element.map(SyncSentMsg),
        ],
      ),
    ],
  )
}

fn dummy_playerbar(open: Bool) -> Element(Msg) {
  html.div(
    [
      attribute.class(
        "h-15 shrink-0 bg-transparent transition-all duration-500 ease-player-bar",
      ),
      case open {
        True -> attribute.class("max-h-15")
        False -> attribute.class("max-h-0")
      },
    ],
    [],
  )
}
