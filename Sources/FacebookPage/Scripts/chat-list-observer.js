// Watches the chat list and refused calls, and reports them to the app. Runs in an isolated content world: page
// scripts cannot see or call anything here.
//
// This file only describes what the page shows. Every decision about what is new is made in Swift
// (NotificationEngine). The text of a chat leaves the page only while it is unread, or while it is open and the
// window is not in use.

const bridge = window.webkit.messageHandlers[SETTINGS.handler];
const MAX_ROWS = 200;
const MAX_NAME = 100;
const MAX_PREVIEW = 300;

// The page can keep the keyboard focus while nobody sees it, for example when the display is off.
const isInUse = () => document.hasFocus() && !document.hidden;

// --- Reading one row

function threadPathOf(link) {
  if (link.origin !== location.origin || !PAGE.threadPath.test(link.pathname)) return null;
  return link.pathname.replace(/\/?$/, '/');
}

// Text meant only for screen readers is squeezed into a box of a pixel or less.
function isVisuallyHidden(element) {
  const box = element.getBoundingClientRect();
  return box.width <= 1 || box.height <= 1;
}

// An emoji has its own element with normal weight, even inside bold text, so everything around it
// within the same piece of text counts too.
function isBold(element, container) {
  for (; container.contains(element); element = element.parentElement) {
    if (Number(getComputedStyle(element).fontWeight) >= PAGE.boldWeight) return true;
  }
  return false;
}

// Splits a row into its visible pieces of text: the name, then the last message.
function textBlocksIn(link, timeLabel) {
  const blocks = [];
  let current = null;
  const walker = document.createTreeWalker(link, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT);

  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    if (timeLabel?.contains(node)) continue;
    const parent = node.parentElement;
    let textBlock = parent.closest(PAGE.textBlock);
    if (!link.contains(textBlock)) textBlock = null;

    let text;
    if (node.nodeType === Node.TEXT_NODE) {
      text = node.data;
    } else if (node.localName === 'img' && node.alt && textBlock) {
      text = node.alt; // Emoji inside text are images.
    } else {
      continue;
    }

    if (PAGE.separator.test(text)) { current = null; continue; }
    const container = textBlock ?? parent;
    if (current?.container !== container) {
      if (!text.trim() || isVisuallyHidden(parent)) continue;
      current = { container, text: '', isBold: false };
      blocks.push(current);
    }
    current.text += text;
    if (text.trim() && isBold(parent, container)) current.isBold = true;
  }

  for (const block of blocks) block.text = block.text.replace(/\s+/g, ' ').trim();
  return blocks;
}

function ageInMinutes(label) {
  for (const [pattern, minutes] of PAGE.ages) {
    const match = label?.trim().match(pattern);
    if (match) return minutes * Number(match[1] ?? 0);
  }
  return null;
}

function isMuted(link) {
  const row = link.closest('[role="row"], li') ?? link;
  if (row.querySelector(PAGE.mutedIcon)) return true;
  return [row, ...row.querySelectorAll(PAGE.labelled)].some((element) =>
    ['aria-label', 'title', 'alt'].some((name) => PAGE.mutedLabel.test(element.getAttribute(name) ?? '')));
}

// A salted 53-bit hash. Native code compares it to notice a new message in a chat without being
// given the text. The algorithm is cyrb53 by bryc, public domain: https://github.com/bryc/code
function keyFor(text) {
  let a = 0xdeadbeef, b = 0x41c6ce57;
  for (const char of SETTINGS.salt + text) {
    const code = char.codePointAt(0);
    a = Math.imul(a ^ code, 2654435761);
    b = Math.imul(b ^ code, 1597334677);
  }
  a = Math.imul(a ^ (a >>> 16), 2246822507) ^ Math.imul(b ^ (b >>> 13), 3266489909);
  b = Math.imul(b ^ (b >>> 16), 2246822507) ^ Math.imul(a ^ (a >>> 13), 3266489909);
  return (4294967296 * (2097151 & b) + (a >>> 0)).toString(36);
}

function readRow(link, path, sentAt) {
  const timeLabel = link.querySelector(PAGE.timeLabel);
  const blocks = textBlocksIn(link, timeLabel);
  let age = ageInMinutes(timeLabel?.textContent) ?? ageInMinutes(timeLabel?.getAttribute('aria-label'));
  if (!timeLabel && blocks.length > 2) {
    age = ageInMinutes(blocks.at(-1).text);
    if (age !== null) blocks.pop();
  }
  const [name, ...message] = blocks;
  if (!name || message.length === 0) return null;

  const preview = message.map((block) => block.text).join(' ');
  if (PAGE.typing.test(preview)) return null;

  const unread = message.some((block) => block.isBold);
  const isOpen = path === location.pathname.replace(/\/?$/, '/');
  // The open chat may count as read while nobody is looking, so the app still needs its text then.
  const needsText = unread || (isOpen && !isInUse());
  return {
    path,
    unread,
    muted: isMuted(link),
    own: PAGE.ownMessage.test(preview) || (!unread && PAGE.ownAction.test(preview)),
    key: keyFor(preview),
    age,
    sentAt,
    name: needsText ? name.text.slice(0, MAX_NAME) : '',
    preview: needsText ? preview.slice(0, MAX_PREVIEW) : '',
  };
}

// The exact time of each chat's last message, in the order of the links. Empty if unknown. See react-notes.js.
let answer = [];
window.addEventListener(SETTINGS.timesAnswer, (event) => { answer = JSON.parse(event.detail); });

function exactTimes() {
  answer = [];
  window.dispatchEvent(new CustomEvent(SETTINGS.timesQuestion));
  return answer;
}

// The element that scrolls the chat list, or null if all chats fit.
function scrollAreaOf(link) {
  for (let area = link?.parentElement; area && area !== document.body; area = area.parentElement) {
    if (area.scrollHeight > area.clientHeight && /auto|scroll/.test(getComputedStyle(area).overflowY)) return area;
  }
  return null;
}

function readChatList() {
  const rows = new Map();
  const times = exactTimes();
  let firstLink = null;
  for (const [index, link] of document.querySelectorAll(PAGE.chatLinks).entries()) {
    if (rows.size >= MAX_ROWS) break;
    const path = threadPathOf(link);
    // Links that open a new tab were pasted into a message; they are not part of the list.
    if (!path || rows.has(path) || link.target === '_blank') continue;
    const row = readRow(link, path, times[index] ?? null);
    if (!row) continue;
    firstLink ??= link;
    rows.set(path, row);
  }

  const area = scrollAreaOf(firstLink);
  // Neither the visible part nor the first row on the page is far from the start of the list.
  const isAtTop = !area || Math.max(area.scrollTop,
    firstLink.getBoundingClientRect().top - area.getBoundingClientRect().top + area.scrollTop) < PAGE.keptDistance;
  return { rows: [...rows.values()], isAtTop, area };
}

// --- Reporting changes

let lastReport = '';

function report() {
  if (!PAGE.chatListPath.test(location.pathname)) return;
  const { rows, isAtTop } = readChatList();
  const message = { kind: 'chatList', rows, isAtTop };
  const summary = JSON.stringify(message);
  if (summary === lastReport) return;
  lastReport = summary;
  bridge.postMessage(message);
}

let isScheduled = false;

function scheduleReport() {
  if (isScheduled) return;
  isScheduled = true;
  setTimeout(() => { isScheduled = false; report(); checkForCall(); }, 250);
}

new MutationObserver(scheduleReport).observe(document, {
  subtree: true, childList: true, characterData: true,
  // One emoji can turn into another by its "alt" alone.
  attributes: true, attributeFilter: ['class', 'href', 'aria-label', 'alt'],
});

// The same message sent again changes nothing on the page, only the exact time behind its label. While nobody sees the
// page, its timers wait for the next whole second. An interval close to a second would often miss it and take two.
let lastTimes = '';
setInterval(() => {
  if (!PAGE.chatListPath.test(location.pathname)) return;
  const times = exactTimes().join();
  if (times !== lastTimes) report();
  lastTimes = times;
}, 700);

// New messages appear at the top of the list. Further down, they would go unnoticed.
function showNewestChats() {
  const { area } = readChatList();
  if (area) area.scrollTop = 0;
}

// A window that does not have the keyboard can still be scrolled.
let idleMinutes = 0;
window.addEventListener('wheel', () => { idleMinutes = 0; }, { capture: true, passive: true });

setInterval(() => {
  // Styles can change without a DOM change, and the app needs to know the list is still being
  // watched, so report even if nothing happened.
  lastReport = '';
  report();
  idleMinutes = isInUse() ? 0 : idleMinutes + 1;
  if (idleMinutes > 1) showNewestChats();
}, 60_000);

// --- Calls

let wasCallRefused = false;

function checkForCall() {
  const buttons = [...document.querySelectorAll(PAGE.dialogButtons)];
  const isCallRefused = buttons.some((button) => PAGE.refusedCall.test(button.textContent));
  if (isCallRefused && !wasCallRefused) bridge.postMessage({ kind: 'refusedCall' });
  wasCallRefused = isCallRefused;
}

// --- Notifications from the page (see notification-shim.js)

window.addEventListener(SETTINGS.notifyEvent, (event) => {
  try {
    const { title, body, path } = JSON.parse(event.detail);
    bridge.postMessage({ kind: 'notification', title, body, path });
  } catch { /* Not from the shim. */ }
});

// --- Called by the app

Object.assign(window.betterMessage ??= {}, {
  showNewestChats,
  openThread(path) {
    const link = [...document.querySelectorAll(PAGE.chatLinks)].find((link) => threadPathOf(link) === path);
    link?.click();
    return Boolean(link);
  },
});
