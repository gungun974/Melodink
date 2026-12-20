import gleam/float
import gleam/int
import gleam/option.{None, Some}
import gleam/string
import gleam/time/duration.{type Duration}
import gleam/time/timestamp.{type Timestamp}
import intldate
import intlrelative
import t

@external(javascript, "./helper_ffi.mjs", "normalizeSearch")
pub fn normalize_search(value: String) -> String

pub fn duration_to_time(duration: Duration) -> String {
  let seconds =
    duration |> duration.to_seconds |> float.truncate |> int.absolute_value

  let hours = seconds / 3600
  let minutes = { seconds / 60 } % 60
  let secs = string.pad_start(int.to_string(seconds % 60), 2, "0")

  case seconds <= -1 {
    True -> "-"
    False -> ""
  }
  <> case hours > 0 {
    True ->
      int.to_string(hours)
      <> ":"
      <> string.pad_start(int.to_string(minutes), 2, "0")
      <> ":"
      <> secs
    False -> int.to_string(minutes) <> ":" <> secs
  }
}

pub fn time_ago(locale: t.Locale, date: Timestamp) -> String {
  let locale =
    Some(case locale {
      t.En -> "en"
      t.Fr -> "fr"
    })

  let diff = timestamp.difference(timestamp.system_time(), date)
  let seconds = duration.to_seconds(diff)
  let abs_seconds = float.absolute_value(seconds)

  case abs_seconds <. 30.0 *. 86_400.0 {
    True -> {
      let #(unit, unit_seconds) = case abs_seconds {
        s if s <. 60.0 -> #(intlrelative.Second, 1.0)
        s if s <. 3600.0 -> #(intlrelative.Minute, 60.0)
        s if s <. 86_400.0 -> #(intlrelative.Hour, 3600.0)
        _ -> #(intlrelative.Day, 86_400.0)
      }
      let amount = float.truncate(abs_seconds /. unit_seconds)
      let sign = case seconds <. 0.0 {
        True -> -1
        False -> 1
      }
      intlrelative.format(
        duration: duration.seconds(sign * amount * float.truncate(unit_seconds)),
        unit:,
        locale:,
        config: intlrelative.new()
          |> intlrelative.with_numeric(intlrelative.Auto),
      )
    }
    False ->
      intldate.format(
        date:,
        time_zone: None,
        locale:,
        config: intldate.new()
          |> intldate.with_year(intldate.YearNumeric)
          |> intldate.with_month(intldate.MonthShort)
          |> intldate.with_day(intldate.DayNumeric),
      )
  }
}

@external(javascript, "./helper_ffi.mjs", "durationToHuman")
fn do_duration_to_human(
  locale: String,
  hours: Int,
  minutes: Int,
  seconds: Int,
) -> String

pub fn duration_to_human(locale: t.Locale, duration: Duration) -> String {
  let total =
    duration |> duration.to_seconds |> float.truncate |> int.absolute_value

  do_duration_to_human(
    case locale {
      t.En -> "en"
      t.Fr -> "fr"
    },
    total / 3600,
    { total / 60 } % 60,
    total % 60,
  )
}
