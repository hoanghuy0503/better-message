// Keeps the window to messages: hides Facebook's top bar, notices the news feed, and hands files and
// links to other pages to the app. Runs in the isolated content world, out of reach of page scripts.
//
// Which address is which kind of page is decided in Swift (URLPolicy). SETTINGS carries its lists.

const bridge = window.webkit.messageHandlers[SETTINGS.handler];

const isIn = (paths, { pathname }) =>
  paths.some((path) => pathname === path || pathname.startsWith(`${path}/`));

// Adds a style sheet that starts switched off, and returns the switch.
function addStyle(css) {
  const style = document.createElement('style');
  style.textContent = css;
  style.media = 'not all';
  document.documentElement.append(style);
  return (isOn) => { style.media = isOn ? 'all' : 'not all'; };
}

// --- The top bar

const setTopBarStyle = addStyle(`
  /* The button that closes a photo is part of the bar. While a photo is open, only that button shows. */
  ${PAGE.topBar}:not(:has(${PAGE.closeButton})) { display: none !important; }
  ${PAGE.topBar} * { visibility: hidden !important; ${PAGE.topBarHeight}: ${PAGE.usualTopBarHeight} !important; }
  ${PAGE.topBar} ${PAGE.closeButton}, ${PAGE.topBar} ${PAGE.closeButton} * { visibility: visible !important; }
  ${PAGE.topBarHeightOwners} { ${PAGE.topBarHeight}: 0px !important; }
  ${PAGE.announcement} { position: fixed !important; }
  /* No empty scroll bar next to the chat. The second :root outranks Facebook's own rule. */
  :root:root { overflow-y: auto !important; }
`);

let hidesTopBar = SETTINGS.hidesTopBar;

// --- The news feed

const setCurtain = addStyle('body { visibility: hidden !important; }');

let hasReportedFeed = false;
let curtainTimer;

// Without a login, Facebook shows its login form at the feed's address. That page is left alone.
function checkForFeed() {
  if (!isIn(SETTINGS.feedPaths, location) || document.querySelector(PAGE.loginForm)) {
    hasReportedFeed = false;
    setCurtain(false);
    return;
  }
  if (hasReportedFeed) return;
  setCurtain(true);
  // Until one or the other is there, the login form may still come.
  if (document.readyState === 'loading' && !document.querySelector(PAGE.topBarMenus)) return;

  hasReportedFeed = true;
  bridge.postMessage({ kind: 'feed' });
  // The app now loads the messages page. If that does not work, do not leave the window empty.
  clearTimeout(curtainTimer);
  curtainTimer = setTimeout(setCurtain, 5000, false);
}

// --- Links

// Facebook handles clicks itself, so a link to a profile would replace the chat without the app
// being asked. This listener comes first. Only real clicks count, not those made by a script.
window.addEventListener('click', (event) => {
  if (!event.isTrusted || !isIn(SETTINGS.messagePaths, location)) return;
  const link = event.target.closest?.('a[href]');
  if (!link || !/^https?:$/.test(link.protocol)) return;
  // WebKit ignores "download" on links to another server, and that is where files from chats are.
  const isFile = link.hasAttribute('download');
  const isFacebook = /(?:^|\.)facebook\.com$/.test(link.hostname);
  const staysHere = isFacebook && (isIn(SETTINGS.messagePaths, link) || isIn(SETTINGS.accountPaths, link));
  if (staysHere && !isFile) return;

  event.preventDefault();
  event.stopImmediatePropagation();
  bridge.postMessage({ kind: isFile ? 'file' : 'link', url: link.href });
}, true);

// --- "Download Image" in the context menu

let clickedImage = null;
window.addEventListener('contextmenu', ({ target }) => {
  clickedImage = target instanceof HTMLImageElement ? target.currentSrc : null;
}, true);

function saveImage() {
  if (!clickedImage) return;
  if (clickedImage.startsWith('https:')) {
    bridge.postMessage({ kind: 'file', url: clickedImage });
    return;
  }
  // An image that exists only in this page, such as one from an encrypted chat.
  const link = document.createElement('a');
  link.href = clickedImage;
  link.download = 'photo';
  link.click();
}

// --- Called by the app

// Called whenever the address changes, with or without a new document.
function update() {
  setTopBarStyle(hidesTopBar && isIn(SETTINGS.messagePaths, location));
  checkForFeed();
}

Object.assign(window.betterMessage ??= {}, {
  update,
  saveImage,
  setTopBarHidden(isHidden) { hidesTopBar = isHidden; update(); },
});

update();

if (isIn(SETTINGS.feedPaths, location)) {
  const observer = new MutationObserver(checkForFeed);
  observer.observe(document, { childList: true, subtree: true });
  document.addEventListener('DOMContentLoaded', () => { observer.disconnect(); checkForFeed(); });
}
