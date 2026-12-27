// Replaces window.Notification, which always refuses in a WKWebView: asking for permission returns
// "denied". Runs in the page's own world, before any page script.
//
// It only hands the notification to chat-list-observer.js. Nothing native is reachable from here. A
// click on the notification is not reported to the page: for a call, it would mean "answer".

const { CustomEvent, JSON, Promise } = window;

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

  #isOpen = true;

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

    window.dispatchEvent(new CustomEvent(SETTINGS.notifyEvent, {
      // A string, because objects do not cross content worlds intact.
      detail: JSON.stringify({ title: this.title, body: this.body, path: threadPathIn(options) }),
    }));
    Promise.resolve().then(() => this.#fire('show'));
  }

  close() {
    if (this.#isOpen) this.#fire('close');
    this.#isOpen = false;
  }

  #fire(type) {
    const event = new Event(type, { cancelable: true });
    this.dispatchEvent(event);
    if (typeof this[`on${type}`] === 'function') this[`on${type}`](event);
  }
}

Object.defineProperty(window, 'Notification', {
  value: Notification, writable: true, configurable: true, enumerable: false,
});
