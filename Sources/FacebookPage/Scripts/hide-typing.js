// Keeps Facebook from telling others that the user is typing. Runs in the page's own world, before any page script,
// and only while the user has turned this on.
//
// Facebook can switch typing off for a single chat. Before its page reports typing, it asks a function of its own
// whether that is the case for the open chat. This script lets that function say yes for every chat, so the page
// itself decides to report nothing. Nothing is blocked, and no message is read or changed on its way.

const QUESTION = 'mwIsTypingIndicatorDisabledForThread';
let isDefined = false;
let isAnswered = false;

// The function is a module of its own. Facebook's page defines a module by calling "__d" with its name, the modules it
// needs, and its code, which runs when the module is used for the first time.
let define;
Object.defineProperty(window, '__d', {
  configurable: true,
  enumerable: true,
  get: () => define,
  set(original) { define = typeof original === 'function' ? watching(original) : original; },
});

function watching(original) {
  return function (name, needs, code, ...rest) {
    if (name === QUESTION && typeof code === 'function') {
      code = answering(code);
      isDefined = true;
      // From here on, the page has its own "__d" back.
      Object.defineProperty(window, '__d', { configurable: true, enumerable: true, writable: true, value: original });
    }
    return original.call(this, name, needs, code, ...rest);
  };
}

function answering(code) {
  function answered(...given) {
    const result = code.apply(this, given);
    // One of the things the code is given is the module itself.
    const module = given.find((value) => value?.id === QUESTION);
    if (typeof module?.exports?.default === 'function') {
      module.exports.default = async () => true;
      isAnswered = true;
    }
    return result;
  }
  // Facebook's loader looks at the number of parameters.
  return Object.defineProperty(answered, 'length', { value: code.length });
}

// Cancelling the event means "yes, typing stays hidden".
window.addEventListener(SETTINGS.typingEvent, (event) => {
  // Otherwise the code would only run when the user starts to type, which is too late to find out.
  if (isDefined) window.require(QUESTION);
  if (isAnswered) event.preventDefault();
});
