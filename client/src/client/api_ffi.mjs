// Clone a fetch Request with `credentials: "include"` so that the browser
// accepts `Set-Cookie` (e.g. `media_token`) and sends cookies on cross-origin
// requests.
export function with_credentials(request) {
  return new globalThis.Request(request, { credentials: "include" });
}
