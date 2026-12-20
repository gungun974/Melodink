export function normalizeSearch(value) {
  return value.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();
}

export function durationToHuman(locale, hours, minutes, seconds) {
  return new Intl.DurationFormat(locale, { style: "long" }).format({
    hours,
    minutes,
    seconds,
  });
}
