export function getScrollData(root) {
  const container = root.host;
  const paddingRight =
    parseFloat(getComputedStyle(container).paddingRight) || 0;
  return [
    container.scrollTop,
    container.clientHeight,
    container.scrollHeight,
    paddingRight,
    container.getBoundingClientRect().right,
  ];
}

export function onScrollOrResize(root, callback) {
  const container = root.host;

  if (container.__scrollCleanup) {
    container.__scrollCleanup();
  }

  const handler = () => callback();

  container.addEventListener("scroll", handler, { passive: true });

  const resizeObserver = new ResizeObserver(handler);
  const observeChildren = () => {
    resizeObserver.disconnect();
    resizeObserver.observe(container);
    for (const child of container.children) {
      resizeObserver.observe(child);
    }
  };

  const mutationObserver = new MutationObserver(() => {
    observeChildren();
    handler();
  });
  mutationObserver.observe(container, { childList: true });
  observeChildren();

  const cleanup = () => {
    container.removeEventListener("scroll", handler);
    resizeObserver.disconnect();
    mutationObserver.disconnect();
    container.__scrollCleanup = null;
  };
  container.__scrollCleanup = cleanup;

  return cleanup;
}

class VirtualListElement extends HTMLElement {
  static observedAttributes = ["stride"];

  constructor() {
    super();

    this.container = null;
    this.lastDetail = null;
    this.running = 0;
    this.frame = null;

    this.emit = this.emit.bind(this);
    this.tick = this.tick.bind(this);
    this.onTransitionStart = this.onTransitionStart.bind(this);
    this.onTransitionEnd = this.onTransitionEnd.bind(this);
    this.onMutation = this.onMutation.bind(this);

    this.resizeObserver = new ResizeObserver(this.emit);
    this.mutationObserver = new MutationObserver(this.onMutation);
  }

  connectedCallback() {
    this.style.display = "block";

    this.container = this.closest("scroll-controller");

    if (!this.container) {
      return;
    }

    this.lastDetail = null;
    this.running = 0;

    this.container.addEventListener("scroll", this.emit, { passive: true });
    this.container.addEventListener("transitionrun", this.onTransitionStart);
    this.container.addEventListener("transitionend", this.onTransitionEnd);
    this.container.addEventListener("transitioncancel", this.onTransitionEnd);

    this.mutationObserver.observe(this.container, { childList: true });
    this.observeSiblings();

    this.emit();
  }

  attributeChangedCallback() {
    this.emit();
  }

  disconnectedCallback() {
    if (!this.container) {
      return;
    }

    this.container.removeEventListener("scroll", this.emit);
    this.container.removeEventListener("transitionrun", this.onTransitionStart);
    this.container.removeEventListener("transitionend", this.onTransitionEnd);
    this.container.removeEventListener(
      "transitioncancel",
      this.onTransitionEnd,
    );
    this.resizeObserver.disconnect();
    this.mutationObserver.disconnect();

    if (this.frame !== null) {
      cancelAnimationFrame(this.frame);
      this.frame = null;
    }

    this.container = null;
  }

  onMutation() {
    this.observeSiblings();
    this.emit();
  }

  onTransitionStart() {
    this.running += 1;

    if (this.frame === null) {
      this.frame = requestAnimationFrame(this.tick);
    }
  }

  onTransitionEnd() {
    this.running = Math.max(0, this.running - 1);
    this.emit();
  }

  observeSiblings() {
    this.resizeObserver.disconnect();
    this.resizeObserver.observe(this.container);
    this.resizeObserver.observe(this);

    for (const child of this.container.children) {
      if (child !== this) {
        this.resizeObserver.observe(child);
      }
    }
  }

  tick() {
    this.emit();

    if (this.running > 0 && this.container) {
      this.frame = requestAnimationFrame(this.tick);
    } else {
      this.frame = null;
    }
  }

  emit() {
    if (!this.container) {
      return;
    }

    const containerRect = this.container.getBoundingClientRect();
    const selfRect = this.getBoundingClientRect();

    const relativeTop = containerRect.top - selfRect.top;

    const top = Math.max(0, relativeTop);
    const visibleHeight = Math.max(
      0,
      this.container.clientHeight - Math.max(0, -relativeTop),
    );

    const detail = this.buildDetail(top, visibleHeight, selfRect);

    const stride = parseFloat(this.getAttribute("stride")) || 0;
    const key = {
      ...detail,
      top: stride > 0 ? Math.floor(top / stride) : top,
    };

    if (
      this.lastDetail !== null &&
      Object.keys(key).every((name) => key[name] === this.lastDetail[name])
    ) {
      return;
    }

    this.lastDetail = key;

    this.dispatchEvent(new CustomEvent("scroll-change", { detail }));
  }

  buildDetail(top, visibleHeight) {
    return { top, visible_height: visibleHeight };
  }
}

class VirtualGridElement extends VirtualListElement {
  buildDetail(top, visibleHeight, selfRect) {
    return { top, visible_height: visibleHeight, width: selfRect.width };
  }
}

export function registerVirtualList() {
  if (!customElements.get("virtual-list")) {
    customElements.define("virtual-list", VirtualListElement);
  }

  if (!customElements.get("virtual-grid")) {
    customElements.define("virtual-grid", VirtualGridElement);
  }
}

export function setScrollTop(root, top) {
  root.host.scrollTop = top;

  for (const list of root.host.querySelectorAll("virtual-list, virtual-grid")) {
    list.emit();
  }
}

export function setTimeout(delayMs, callback) {
  setTimeout(callback, delayMs);
}

export function listenPointerDrag(onMove, onEnd) {
  const move = (event) => onMove(event.clientX, event.clientY);
  const noSelect = (event) => event.preventDefault();

  const end = () => {
    window.removeEventListener("selectstart", noSelect);
    window.removeEventListener("pointermove", move);
    window.removeEventListener("pointerup", end);
    window.removeEventListener("pointercancel", end);
    onEnd();
  };

  window.addEventListener("selectstart", noSelect);
  window.addEventListener("pointermove", move);
  window.addEventListener("pointerup", end);
  window.addEventListener("pointercancel", end);
}
