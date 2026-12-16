export function with_credentials(request) {
  return new globalThis.Request(request, { credentials: "include" });
}
