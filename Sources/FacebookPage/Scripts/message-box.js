// Puts a message from the app's private composer into Facebook's message box, and tells the app where typing on
// the page goes. Runs in an isolated content world.
//
// The app presses Enter itself, with a real key event. That event takes a moment to arrive, and by then another
// chat may be open. So Enter has to pass a check here before Facebook sees it.

const bridge = window.webkit.messageHandlers[SETTINGS.handler];

// --- The box

const openPath = () => location.pathname.replace(/\/?$/, '/');

// If there are two boxes, one of them is for something else, such as changing an old message.
function findBox() {
  const boxes = [...document.querySelectorAll(PAGE.messageBox)].filter((box) => box.getClientRects().length > 0);
  return boxes.length === 1 ? boxes[0] : null;
}

// See message-box-owner.js.
function belongsTo(path, box) {
  const id = path.split('/').at(-2);
  return !box.dispatchEvent(new CustomEvent(SETTINGS.ownerEvent, { detail: id, cancelable: true }));
}

// The box of this chat, or the reason why there is none for certain.
function boxFor(path) {
  if (openPath() !== path) return 'chatChanged';
  const box = findBox();
  return box && belongsTo(path, box) ? box : 'noMessageBox';
}

// The text in the box, or null if there is something in it that this script does not know.
function textIn(box) {
  // Encrypted chats only send the first paragraph.
  if (box.childElementCount > 1) return null;
  let text = '';
  const walker = document.createTreeWalker(box, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT);
  for (let node = walker.nextNode(); node; node = walker.nextNode()) {
    if (node.nodeType === Node.TEXT_NODE) text += node.data;
    else if (node.localName === 'br') text += '\n';
    else if (!['p', 'span'].includes(node.localName)) return null;
  }
  // A line break at the very end only gives the last line its height.
  return text.replace(/\n$/, '');
}

function focus(box) {
  box.focus({ preventScroll: true });
  return document.activeElement === box;
}

// Facebook's editor treats these commands like typing.
function type(text) {
  text.split('\n').forEach((line, index) => {
    if (index > 0) document.execCommand('insertLineBreak');
    if (line) document.execCommand('insertText', false, line);
  });
}

// Only for a box that was empty before, so that everything in it came from here.
function clear(box) {
  if (!box.isConnected || textIn(box) === '' || !focus(box)) return;
  getSelection().selectAllChildren(box);
  document.execCommand('delete');
}

// --- Sending

// The message that waits for Enter: { text, path, box, outcome, settle }.
let message = null;
// Stays true if Enter never came. Whenever it does come, it must not send anything else.
let isEnterExpected = false;

// Why Enter would not send exactly this message to exactly this chat, or null.
function obstacle({ text, path, box }) {
  const rightBox = boxFor(path);
  if (rightBox !== box) return typeof rightBox === 'string' ? rightBox : 'noMessageBox';
  const isReady = document.activeElement === box && textIn(box) === text && !box.hasAttribute(PAGE.openNameList);
  return isReady ? null : 'refused';
}

// Enter has no effect until Facebook has taken note of the text. In the same step it swaps the button next to the
// box: "like" becomes "send". An attached file has swapped it before, so this does not wait long.
function reactionTo(box) {
  return new Promise((resolve) => {
    const observer = new MutationObserver((changes) => {
      if (changes.some(({ target }) => !box.contains(target))) done();
    });
    function done() { observer.disconnect(); resolve(); }
    observer.observe(box.closest(PAGE.messageBoxArea) ?? box, { childList: true, subtree: true });
    setTimeout(done, 400);
  });
}

// Returns "ready" once Enter would send the message, or else the reason why nothing was changed.
async function prepareMessage(text, path) {
  message = null;
  const box = boxFor(path);
  if (typeof box === 'string') return box;
  // The text can still be there if the chat changed during an earlier attempt.
  const isThere = textIn(box) === text;
  if (!isThere && textIn(box) !== '') return 'occupied';
  if (!focus(box)) return 'refused';

  let reaction = null;
  if (!isThere) {
    reaction = reactionTo(box);
    getSelection().selectAllChildren(box);
    getSelection().collapseToEnd();
    type(text);
  }
  await null; // Facebook's editor changes the page as soon as this function pauses.
  // With the caret behind "@name", Facebook would open a list of names, and Enter would choose from it.
  const hasMoved = new Promise((resolve) => {
    document.addEventListener('selectionchange', resolve, { once: true });
    setTimeout(resolve, 100);
  });
  getSelection().collapse(box, 0);
  await Promise.all([reaction, hasMoved]);

  const next = { text, path, box };
  const problem = obstacle(next);
  if (problem) {
    clear(box);
    return problem;
  }
  next.outcome = new Promise((resolve) => { next.settle = resolve; });
  message = next;
  isEnterExpected = true;
  return 'ready';
}

// Returns "sent", or else the reason why the message was not sent.
async function finishMessage() {
  const { box, outcome } = message;
  const isLate = new Promise((resolve) => setTimeout(resolve, 2000, 'refused'));
  const result = await Promise.race([outcome, isLate]);
  message = null;
  if (result !== 'sent') clear(box);
  return result;
}

// Returns "ready" if a file that is pasted now goes into this chat's box.
function prepareToPaste(path) {
  const box = boxFor(path);
  if (typeof box === 'string') return box;
  return focus(box) ? 'ready' : 'refused';
}

window.addEventListener('keydown', (event) => {
  if (!isEnterExpected || event.key !== 'Enter') return;
  isEnterExpected = false;
  const problem = message ? obstacle(message) : 'refused';
  if (problem) {
    event.preventDefault();
    event.stopImmediatePropagation();
    message?.settle(problem);
    return;
  }
  // Facebook empties the box in the moment it takes the message, even if the chat closes right after.
  const { box, settle } = message;
  const observer = new MutationObserver(() => { if (textIn(box) === '') done('sent'); });
  function done(result) { observer.disconnect(); settle(result); }
  observer.observe(box, { childList: true, subtree: true, characterData: true });
  setTimeout(done, 1000, 'refused');
}, true);

// --- Where typing goes

// Facebook moves the focus into its box by itself, for example when a chat opens, a reply starts or a file has been
// chosen. The app has to know whether it was the user, because others can see when someone types there.
let chosenBox = null;
let focused = null;

// Only hide-typing.js cancels this event, and only if others will not see when the user types.
const isTypingVisible = () => window.dispatchEvent(new CustomEvent(SETTINGS.typingEvent, { cancelable: true }));

function reportFocus() {
  const element = focused = document.activeElement;
  if (!PAGE.anyThreadPath.test(location.pathname)) return;
  let place = 'nothing';
  if (element?.matches(PAGE.messageBox)) {
    bridge.postMessage({ kind: 'typing', isVisible: isTypingVisible() });
    // A second box that already has text in it is for changing an old message.
    const isForOldMessage = !findBox() && textIn(element) !== '';
    place = element === chosenBox ? 'messageBox' : isForOldMessage ? 'elsewhere' : 'unasked';
  } else if (element?.closest(PAGE.otherInput)) {
    place = 'elsewhere';
  }
  bridge.postMessage({ kind: 'textFocus', place });
}

// The user went back to the private composer.
function forgetChosenBox() { chosenBox = null; }

window.addEventListener('focusin', reportFocus, true);
window.addEventListener('focusout', reportFocus, true);
// An element that is removed, for example with its dialog, loses the focus without any event.
new MutationObserver(() => { if (focused?.isConnected === false) reportFocus(); })
  .observe(document, { childList: true, subtree: true });
window.addEventListener('pointerdown', (event) => {
  if (!event.isTrusted) return;
  const elements = document.elementsFromPoint(event.clientX, event.clientY);
  const box = elements.find((element) => element.matches(PAGE.messageBox));
  if (!box) return;
  chosenBox = box;
  // If the box has the focus already, nothing else would tell.
  setTimeout(reportFocus);
}, true);
reportFocus();

// --- Called by the app

Object.assign(window.betterMessage ??= {}, { prepareMessage, finishMessage, prepareToPaste, forgetChosenBox });
