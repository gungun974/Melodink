export function now() {
  return performance.now();
}

export function difference(left, right) {
  const diff = right - left;
  const ms = Math.trunc(diff);
  const ns = Math.round((diff - ms) * 1_000_000);
  return [ms, ns];
}

export function compare(a, b) {
  return a < b ? -1 : a > b ? 1 : 0;
}

export function toFloat(moment) {
  return moment;
}

export function fromFloat(value) {
  return value;
}
