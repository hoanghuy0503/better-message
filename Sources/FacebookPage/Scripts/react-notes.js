// Answers two questions that the page's elements leave open. Runs in the page's own world, and only reads.
//
// Facebook builds its page with React, which keeps notes about every part of it. The outermost element leads to
// them, but only for scripts in the page's own world. This one looks at marks and times, not at names or messages.

const noteOn = (element, name) => element[Object.keys(element).find((key) => key.startsWith(name))];

// Goes from the outermost element down to the given ones. For each of them, returns its own note and the ones
// around it: { note, around: { note, around: … } }.
function notesFor(elements) {
  const found = new Map(elements.map((element) => [element, null]));
  const way = new Set();
  for (let element of elements) {
    for (; element && !way.has(element); element = element.parentElement) way.add(element);
  }

  const search = (note, around) => {
    for (; note; note = note.sibling) {
      const element = note.stateNode;
      if (element instanceof Element && !way.has(element)) continue;
      const here = { note, around };
      if (found.has(element)) found.set(element, here);
      search(note.child, here);
    }
  };
  const page = [...way].find((element) => noteOn(element, '__reactContainer$'));
  if (page) search(noteOn(page, '__reactContainer$').stateNode?.current?.child, null);
  return found;
}

// Does this message box belong to this chat? Asked by message-box.js. The address is no proof, because it changes
// before the chat on the page does. But Facebook gives every chat a new view with a box of its own, and in the
// notes that view is marked with the chat's id. The event carries an id, and cancelling it means yes.
window.addEventListener(SETTINGS.ownerEvent, (event) => {
  for (let at = notesFor([event.target]).get(event.target); at; at = at.around) {
    if (at.note.key === event.detail) event.preventDefault();
  }
}, true);

// When was the last message of each chat sent? The label says "1m" for almost two minutes, but the page makes it
// from the exact time.
function exactTimes() {
  const links = [...document.querySelectorAll(PAGE.chatLinks)];
  const labels = links.map((link) => link.querySelector(PAGE.timeLabel));
  const notes = notesFor(labels.filter(Boolean));
  return links.map((link, index) => {
    for (let at = notes.get(labels[index]); at && at.note.stateNode !== link; at = at.around) {
      const time = at.note.memoizedProps?.[PAGE.exactTime];
      if (time instanceof Date) return time.getTime();
    }
    return null;
  });
}

// Asked by chat-list-observer.js, which does without an answer if Facebook ever changes this. Then an error must not
// end up in Facebook's own reports, every second.
window.addEventListener(SETTINGS.timesQuestion, () => {
  try {
    window.dispatchEvent(new CustomEvent(SETTINGS.timesAnswer, { detail: JSON.stringify(exactTimes()) }));
  } catch { /* No answer. */ }
});
