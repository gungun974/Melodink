import { Result$Ok, Result$Error } from "../gleam.mjs";

import {
  Auth$Cookie,
  Auth$LocalStorage,
  Auth$isCookie,
  Auth$isLocalStorage,
  Auth$LocalStorage$session_token,
} from "./auth.mjs";

import {
  User$User,
  User$User$id,
  User$User$name,
  User$User$email,
} from "./entity.mjs";

const SESSION_KEY = "logged_session";
const SERVER_URL_KEY = "server_url";

export function store_logged_user(user, auth) {
  try {
    let authentication;

    if (Auth$isCookie(auth)) {
      authentication = { type: "cookie" };
    } else if (Auth$isLocalStorage(auth)) {
      authentication = {
        type: "local_storage",
        session_token: Auth$LocalStorage$session_token(auth),
      };
    } else {
      return Result$Error(undefined);
    }

    const session = {
      user: {
        id: User$User$id(user),
        name: User$User$name(user),
        email: User$User$email(user),
      },
      auth: authentication,
    };

    localStorage.setItem(SESSION_KEY, JSON.stringify(session));

    return Result$Ok(user);
  } catch {
    return Result$Error(undefined);
  }
}

export function fetch_logged_auth() {
  try {
    const { auth } = read_session();

    switch (auth.type) {
      case "cookie":
        return Result$Ok(Auth$Cookie());

      case "local_storage":
        if (typeof auth.session_token !== "string") {
          return Result$Error(undefined);
        }

        return Result$Ok(Auth$LocalStorage(auth.session_token));

      default:
        return Result$Error(undefined);
    }
  } catch {
    return Result$Error(undefined);
  }
}

export function fetch_logged_user() {
  try {
    const { user } = read_session();

    if (
      typeof user.id !== "string" ||
      typeof user.name !== "string" ||
      typeof user.email !== "string"
    ) {
      return Result$Error(undefined);
    }

    return Result$Ok(User$User(user.id, user.name, user.email));
  } catch {
    return Result$Error(undefined);
  }
}

export function clear_logged_user() {
  try {
    localStorage.removeItem(SESSION_KEY);
    return Result$Ok(undefined);
  } catch {
    return Result$Error(undefined);
  }
}

export function store_server_url(server_url) {
  try {
    localStorage.setItem(SERVER_URL_KEY, server_url);
    return Result$Ok(server_url);
  } catch {
    return Result$Error(undefined);
  }
}

export function fetch_server_url() {
  try {
    const server_url = localStorage.getItem(SERVER_URL_KEY);

    if (server_url === null) {
      return Result$Error(undefined);
    }

    return Result$Ok(server_url);
  } catch {
    return Result$Error(undefined);
  }
}

function read_session() {
  const raw = localStorage.getItem(SESSION_KEY);

  if (raw === null) {
    throw new Error("No logged session");
  }

  return JSON.parse(raw);
}
