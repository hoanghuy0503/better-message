// Tells message-box.js whether a message box belongs to a chat. The address is no proof, because it changes
// before the chat on the page does.
//
// Facebook builds its page with React, which leaves notes on the page's elements. Facebook gives every chat a
// new view with a box of its own, and in the notes that view is marked with the chat's id. Only scripts in the
// page's own world can see the notes, so this one runs there. It reads nothing but these marks.

const noteOn = (element, name) => element[Object.keys(element).find((key) => key.startsWith(name))];

function marksAround(box) {
  const marks = [];
  for (let node = noteOn(box, '__reactFiber$'); node; node = node.return) marks.push(node.key);
  if (marks.length > 0) return marks;

  // React can also keep its notes to itself. Then only the element around the whole page leads to them.
  let root = box;
  while (root && !noteOn(root, '__reactContainer$')) root = root.parentElement;
  return root ? marksOnTheWay(noteOn(root, '__reactContainer$').stateNode?.current?.child, box, []) ?? [] : [];
}

function marksOnTheWay(node, box, marks) {
  for (; node; node = node.sibling) {
    const element = node.stateNode;
    if (element === box) return marks;
    if (element instanceof Element && !element.contains(box)) continue;
    const found = marksOnTheWay(node.child, box, [...marks, node.key]);
    if (found) return found;
  }
  return null;
}

// The event carries a chat's id. Cancelling it means "yes, the box belongs to that chat".
window.addEventListener(SETTINGS.ownerEvent, (event) => {
  if (marksAround(event.target).includes(event.detail)) event.preventDefault();
}, true);
