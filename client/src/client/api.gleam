import lustre/effect.{type Effect}
import rsvp

pub fn check_server_compatibility(
  server_url: String,
  to_msg: fn(Result(String, Nil)) -> msg,
) -> Effect(msg) {
  rsvp.get(
    server_url <> "/check",
    rsvp.expect_ok_response(fn(res) {
      case res {
        Ok(res) -> {
          case res.body == "IamAMelodinkCompatibleServer" {
            True -> to_msg(Ok(server_url))
            False -> to_msg(Error(Nil))
          }
        }
        _ -> to_msg(Error(Nil))
      }
    }),
  )
}
