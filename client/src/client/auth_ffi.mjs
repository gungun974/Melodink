import { Result$Ok, Result$Error } from "../gleam.mjs";

export function store_server_url(server_url) {
  localStorage.setItem("server_url", server_url);
}

export function fetch_server_url() {
  const server_url = localStorage.getItem("server_url");
  if (server_url === null) {
    return Result$Error(undefined);
  }
  return Result$Ok(server_url);
}
