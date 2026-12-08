// The desktop app's side of the page: calls out, and messages in.
// The app answers only for the project it opened; no token ever comes here.

const webview = window.chrome?.webview;
const waiting = new Map();
const listeners = new Set();
let nextId = 1;

webview?.addEventListener('message', ({ data }) => {
  if (!data || typeof data !== 'object') return;
  if (data.type !== 'reply') {
    listeners.forEach((listener) => listener(data));
    return;
  }
  const call = waiting.get(data.id);
  if (!call) return;
  waiting.delete(data.id);
  if (data.ok) {
    call.resolve(data.data);
    return;
  }
  // As axios throws it, which is what the editor's code reads.
  const error = new Error(data.message || 'Request failed');
  if (data.status) error.response = { status: data.status, data: data.body ?? { message: data.message } };
  call.reject(error);
});

export const tell = (message) => webview?.postMessage(message);

export const call = (method, args = {}) => new Promise((resolve, reject) => {
  const id = nextId++;
  waiting.set(id, { resolve, reject });
  tell({ type: 'call', id, method, args });
});

export const onHost = (listener) => {
  listeners.add(listener);
  return () => listeners.delete(listener);
};
