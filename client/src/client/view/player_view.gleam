import client/component/seekbar_component
import client/context.{type Context}
import client/icon
import client/player.{type Command, type Player}
import client/route
import client/view/image_view
import client/view/link_view
import gleam/option.{None, Some}
import gleam/time/duration
import lustre/attribute
import lustre/element.{type Element}
import lustre/element/html
import lustre/event

pub fn side(ctx: Context, _command_to_msg: fn(Command) -> msg) -> Element(msg) {
  case player.current_track(ctx.player) {
    None -> html.div([attribute.class("w-55")], [])
    Some(track) ->
      html.div(
        [
          attribute.class(
            "flex w-55 flex-col gap-1.5 bg-black/15 p-3 text-white",
          ),
        ],
        [
          image_view.network(
            ctx,
            url: "/track/" <> track.id <> "/cover",
            attributes: [],
          ),
          html.div([attribute.class("flex flex-col gap-1 leading-[normal]")], [
            html.h2([attribute.class("text-sm-medium")], [
              html.text(track.title),
            ]),
            link_view.artists(track.artists, [
              attribute.class("text-xs text-neutral-300"),
            ]),
            link_view.albums(track.albums, [
              attribute.class("text-2xs-light text-neutral-300"),
            ]),
          ]),
        ],
      )
  }
}

pub fn bar(ctx: Context, command_to_msg: fn(Command) -> msg) -> Element(msg) {
  html.div([attribute.class("flex h-15 items-center bg-black text-white")], [
    html.div([attribute.class("flex w-55 items-center justify-between p-4")], [
      case player.shuffle(ctx.player) {
        player.NoShuffle ->
          html.button(
            [
              attribute.class("cursor-pointer"),
              event.on_click(
                command_to_msg(player.SetShuffleMode(player.Shuffle)),
              ),
            ],
            [
              icon.media_playlist_shuffle([attribute.class("h-5")]),
            ],
          )
        player.Shuffle ->
          html.button(
            [
              attribute.class("text-primary cursor-pointer"),
              event.on_click(
                command_to_msg(player.SetShuffleMode(player.NoShuffle)),
              ),
            ],
            [
              icon.media_playlist_shuffle([attribute.class("h-5")]),
            ],
          )
      },
      html.button(
        [
          attribute.class("cursor-pointer"),
          event.on_click(command_to_msg(player.SkipToPrevious)),
        ],
        [
          icon.media_skip_backward([attribute.class("h-5")]),
        ],
      ),
      case player.is_paused(ctx.player) {
        True ->
          html.button(
            [
              attribute.class("cursor-pointer"),
              event.on_click(command_to_msg(player.Play)),
            ],
            [
              icon.media_playback_start([attribute.class("h-9")]),
            ],
          )

        False ->
          html.button(
            [
              attribute.class("cursor-pointer"),
              event.on_click(command_to_msg(player.Pause)),
            ],
            [
              icon.media_playback_pause([attribute.class("h-9")]),
            ],
          )
      },
      html.button(
        [
          attribute.class("cursor-pointer"),
          event.on_click(command_to_msg(player.SkipToNext)),
        ],
        [
          icon.media_skip_forward([attribute.class("h-5")]),
        ],
      ),
      case player.loop(ctx.player) {
        player.NoLoop ->
          html.button(
            [
              attribute.class("cursor-pointer"),
              event.on_click(command_to_msg(player.SetLoopMode(player.AllLoop))),
            ],
            [
              icon.media_playlist_repeat([attribute.class("h-5")]),
            ],
          )

        player.AllLoop ->
          html.button(
            [
              attribute.class("text-primary cursor-pointer"),
              event.on_click(command_to_msg(player.SetLoopMode(player.OneLoop))),
            ],
            [
              icon.media_playlist_repeat([attribute.class("h-5")]),
            ],
          )
        player.OneLoop ->
          html.button(
            [
              attribute.class("text-primary cursor-pointer"),
              event.on_click(command_to_msg(player.SetLoopMode(player.NoLoop))),
            ],
            [
              icon.media_playlist_repeat_song([attribute.class("h-5")]),
            ],
          )
      },
    ]),
    html.div([attribute.class("flex-1")], [
      seekbar_component.element(
        playback: player.playback(ctx.player),
        duration: case player.current_track(ctx.player) {
          Some(track) -> track.duration
          None -> duration.milliseconds(0)
        },
        on_change: fn(position) { command_to_msg(player.Seek(position)) },
      ),
    ]),
    html.div([attribute.class("flex items-center gap-2 p-4")], [
      html.button(
        [
          attribute.class("cursor-pointer p-2"),
        ],
        [
          icon.audio_volume_high([attribute.class("h-4")]),
        ],
      ),
      html.a(
        [
          attribute.class("p-2"),
          route.href(route.Queue),
        ],
        [
          icon.music_queue([attribute.class("h-5")]),
        ],
      ),
    ]),
  ])
}
