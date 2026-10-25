import { Result$Ok, Result$Error } from "../gleam.mjs";
import {
  Option$Some,
  Option$None,
  Option$isSome,
  Option$Some$0,
} from "../../gleam_stdlib/gleam/option.mjs";
import {
  Uri$Uri,
  Uri$Uri$fragment,
  to_string,
} from "../../gleam_stdlib/gleam/uri.mjs";
import {
  Operation$Push,
  Operation$isPush,
  Operation$Push$url,
  Operation$Replace,
  Operation$isReplace,
  Operation$Replace$url,
  Operation$Forward,
  Operation$Back,
} from "./navigate.mjs";

// CONSTANTS -------------------------------------------------------------------

const initial_location = globalThis?.window?.location?.href;

// EXPORTS ---------------------------------------------------------------------

export function do_initial_uri() {
  if (!initial_location) {
    return Result$Error(undefined);
  } else {
    return Result$Ok(uri_from_url(new URL(initial_location)));
  }
}

export function do_init(dispatch) {
  document.addEventListener("click", (event) => {
    const a = find_anchor(event.target, event);

    if (!a) return;
    if (!URL.canParse(a.href)) return;

    const url = new URL(a.href);
    const uri = uri_from_url(url);
    const is_external =
      url.host !== window.location.host || a.target === "_blank";

    if (is_external) return;
    if (a.hasAttribute("download")) return;

    event.preventDefault();

    return dispatch(Operation$Push(uri));
  });

  let current_index = history.state?.index ?? 0;

  window.addEventListener("popstate", (e) => {
    e.preventDefault();

    const new_index = e.state?.index ?? 0;
    const page_id = e.state?.page_id ?? "";

    const url = new URL(window.location.href);
    const uri = uri_from_url(url);

    window.requestAnimationFrame(() => {
      if (url.hash) {
        document.getElementById(url.hash.slice(1))?.scrollIntoView();
      } else {
        // If no hash is present, scroll to the top of the page
        window.scrollTo(0, 0);
      }
    });

    if (current_index >= new_index) {
      dispatch(Operation$Back(uri, page_id));
    } else {
      dispatch(Operation$Forward(uri, page_id));
    }

    current_index = new_index;
  });

  window.addEventListener("navigate-push", ({ detail }) => {
    dispatch(detail);
  });

  window.addEventListener("navigate-replace", ({ detail }) => {
    dispatch(detail);
  });

  window.addEventListener("navigate-commit", ({ detail }) => {
    current_index = history.state?.index ?? 0;
  });
}

export function do_commit(operation, page_id) {
  let uri = undefined;

  let index = history.state?.index ?? 0;

  if (Operation$isPush(operation)) {
    uri = Operation$Push$url(operation);
    window.history.pushState(
      {
        index: index + 1,
        page_id,
      },
      "",
      to_string(uri),
    );
  }

  if (Operation$isReplace(operation)) {
    uri = Operation$Replace$url(operation);
    window.history.replaceState(
      {
        index,
        page_id,
      },
      "",
      to_string(uri),
    );
  }

  if (uri !== undefined) {
    window.requestAnimationFrame(() => {
      const fragment = Uri$Uri$fragment(uri);
      if (Option$isSome(fragment)) {
        document.getElementById(Option$Some$0(fragment))?.scrollIntoView();
      }
    });

    window.dispatchEvent(new CustomEvent("navigate-commit", {}));
  }
}

export function do_push(uri) {
  window.dispatchEvent(
    new CustomEvent("navigate-push", { detail: Operation$Push(uri) }),
  );
}

export function do_replace(uri) {
  window.dispatchEvent(
    new CustomEvent("navigate-replace", { detail: Operation$Replace(uri) }),
  );
}

export function do_load(uri) {
  window.location.href = to_string(uri);
}

export function do_forward(steps) {
  if (steps < 1) return;

  for (let i = 0; i < steps; i++) {
    try {
      window.history.forward();
    } catch {
      continue;
    }
  }
}

export function do_back(steps) {
  if (steps < 1) return;

  for (let i = 0; i < steps; i++) {
    try {
      window.history.back();
    } catch {
      continue;
    }
  }
}

// UTILS -----------------------------------------------------------------------

function find_anchor(el, event) {
  if (!el || el.tagName === "BODY") {
    return null;
  } else if (el.tagName === "A") {
    return el;
  } else if (window.customElements.get(el.localName)) {
    return find_anchor_in_composed_path(event);
  } else {
    return find_anchor(el.parentElement, event);
  }
}

function find_anchor_in_composed_path(event) {
  for (const el of event.composedPath()) {
    if (el.tagName === "A") {
      return el;
    }
  }

  return null;
}

function uri_from_url(url) {
  return Uri$Uri(
    /* scheme   */ url.protocol
      ? Option$Some(url.protocol.slice(0, -1))
      : Option$None(),
    /* userinfo */ Option$None(),
    /* host     */ url.hostname ? Option$Some(url.hostname) : Option$None(),
    /* port     */ url.port ? Option$Some(Number(url.port)) : Option$None(),
    /* path     */ url.pathname,
    /* query    */ url.search
      ? Option$Some(url.search.slice(1))
      : Option$None(),
    /* fragment */ url.hash ? Option$Some(url.hash.slice(1)) : Option$None(),
  );
}
