// Replaces window.Notification, which always refuses in a WKWebView: asking for permission returns
// "denied". Runs in the page's own world, before any page script.
//
// It only hands the notification to chat-list-observer.js. Nothing native is reachable from here.

const { CustomEvent, JSON, Math, Promise } = window;
const instances = new Map();
// Not 1, 2, 3…: a notification left over from an earlier run must not match a new one.
let nextID = Math.floor(Math.random() * 2 ** 40);

function threadPathIn(options) {
  // Facebook's payload format is unknown, so accept a chat address wherever it appears.
  try {
    const text = JSON.stringify([options.data, options.tag]).replaceAll('\\', '');
    return text.match(PAGE.threadPathInText)?.[0] ?? null;
  } catch {
    return null;
  }
}

class Notification extends EventTarget {
  static get permission() { return 'granted'; }
  static get maxActions() { return 0; }
  static requestPermission(callback) {
    if (typeof callback === 'function') callback('granted');
    return Promise.resolve('granted');
  }

  #id = nextID++;

  constructor(title, options = {}) {
    if (arguments.length === 0) throw new TypeError('Not enough arguments');
    super();
    options ??= {};
    this.title = String(title);
    this.body = String(options.body ?? '');
    this.tag = String(options.tag ?? '');
    this.icon = String(options.icon ?? '');
    this.lang = String(options.lang ?? '');
    this.dir = options.dir ?? 'auto';
    this.data = options.data ?? null;
    this.silent = options.silent ?? null;
    this.requireInteraction = Boolean(options.requireInteraction);
    this.onclick = this.onshow = this.onclose = this.onerror = null;

    instances.set(this.#id, this);
    window.dispatchEvent(new CustomEvent(SETTINGS.notifyEvent, {
      // A string, because objects do not cross content worlds intact.
      detail: JSON.stringify({ id: this.#id, title: this.title, body: this.body, path: threadPathIn(options) }),
    }));
    Promise.resolve().then(() => this.#fire('show'));
  }

  close() {
    if (instances.delete(this.#id)) this.#fire('close');
  }

  #fire(type) {
    const event = new Event(type, { cancelable: true });
    this.dispatchEvent(event);
    if (typeof this[`on${type}`] === 'function') this[`on${type}`](event);
  }

  static {
    window.addEventListener(SETTINGS.clickEvent, (event) => instances.get(event.detail)?.#fire('click'));
  }
}

Object.defineProperty(window, 'Notification', {
  value: Notification, writable: true, configurable: true, enumerable: false,
});
