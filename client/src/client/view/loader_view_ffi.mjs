const NS = "http://www.w3.org/2000/svg";

const _origShowModal = HTMLDialogElement.prototype.showModal;
let _loaderDialog = null;
let _loaderInstance = null;

HTMLDialogElement.prototype.showModal = function () {
  _origShowModal.call(this);
  if (
    this !== _loaderDialog &&
    _loaderDialog?.open &&
    _loaderInstance?.rc > 0
  ) {
    requestAnimationFrame(() => {
      if (_loaderDialog?.open && _loaderInstance?.rc > 0) {
        _loaderDialog.close();
        _origShowModal.call(_loaderDialog);
      }
    });
  }
};

export function register() {
  customElements.define("loader-open", LoaderOpen);
  customElements.define("app-loader", AppLoader);
}

class LoaderOpen extends HTMLElement {
  _timer = null;

  connectedCallback() {
    this._timer = setTimeout(() => {
      this._timer = null;
      document.querySelector("app-loader")?.show();
    }, 120);
  }

  disconnectedCallback() {
    if (this._timer !== null) {
      clearTimeout(this._timer);
      this._timer = null;
    } else {
      document.querySelector("app-loader")?.hide();
    }
  }
}

class AppLoader extends HTMLElement {
  rc = 0;
  _dialog = null;
  _rafId = null;
  _closeTimer = null;

  connectedCallback() {
    _loaderInstance = this;
  }

  show() {
    this.rc += 1;
    this._update();
  }

  hide() {
    this.rc = Math.max(0, this.rc - 1);
    this._update();
  }

  _update() {
    if (this.rc > 0) {
      if (this._closeTimer !== null) {
        clearTimeout(this._closeTimer);
        this._closeTimer = null;
      }

      this._dialog ??= this._createLoader();

      if (!this._dialog.open) {
        this._dialog.showModal();
        if (this._rafId !== null) cancelAnimationFrame(this._rafId);
        this._rafId = requestAnimationFrame(() => {
          this._rafId = requestAnimationFrame(() => {
            this._rafId = null;
            if (this.rc > 0) this._dialog.classList.remove("is-hidden");
          });
        });
      } else if (this._rafId === null) {
        this._dialog.classList.remove("is-hidden");
      }
    } else if (this._dialog?.open) {
      if (this._rafId !== null) {
        cancelAnimationFrame(this._rafId);
        this._rafId = null;
      }

      this._dialog.classList.add("is-hidden");

      const doClose = () => {
        if (this.rc === 0 && this._dialog?.open) {
          this._dialog.close();
        }
      };

      this._dialog.addEventListener("transitionend", doClose, { once: true });
      if (this._closeTimer !== null) clearTimeout(this._closeTimer);
      this._closeTimer = setTimeout(doClose, 300);
    }
  }

  _createLoader() {
    const dialog = document.createElement("dialog");
    dialog.setAttribute("popover", "manual");
    dialog.className = "app-loader is-hidden";
    const svg = document.createElementNS(NS, "svg");
    svg.setAttribute("class", "spinner");
    svg.setAttribute("viewBox", "0 0 50 50");
    for (const cls of ["ring", "line"]) {
      const circle = document.createElementNS(NS, "circle");
      circle.setAttribute("class", cls);
      circle.setAttribute("cx", "25");
      circle.setAttribute("cy", "25");
      circle.setAttribute("r", "22.5");
      svg.append(circle);
    }
    dialog.append(svg);
    document.body.append(dialog);
    _loaderDialog = dialog;
    return dialog;
  }
}
