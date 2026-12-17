export function setInterval(callback, delay) {
  return globalThis.setInterval(callback, delay);
}

export function clearInterval(id) {
  globalThis.clearInterval(id);
}

export function listenBarDrag(root, id, clientX, onDrag, onEnd) {
  const bar = root.getElementById(id);

  if (!bar) {
    return;
  }

  const percentAt = (x) => {
    const rect = bar.getBoundingClientRect();
    if (rect.width === 0) {
      return 0;
    }
    return Math.min(100, Math.max(0, ((x - rect.left) / rect.width) * 100));
  };

  const move = (event) => onDrag(percentAt(event.clientX));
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

  onDrag(percentAt(clientX));
}
