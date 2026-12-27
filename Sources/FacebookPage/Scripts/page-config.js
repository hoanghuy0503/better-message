// Everything Better Message assumes about Facebook's page. If the page changes, start here.
//
// Rules: no hashed class names, and text patterns must cover English and Vietnamese.
// "UNVERIFIED" marks an assumption nobody has checked on the live page yet.
// Tools/describe-page.js prints the real structure without any names or messages.

const PAGE = Object.freeze({
  // The bar across the top of every Facebook page. The login page uses the same role for its left
  // half, so this must only be hidden on message pages.
  topBar: '[role="banner"]:not([role="main"] *)',
  // Inside the bar: the button that closes a photo or video. It is always there, next to the logo in
  // the left corner, but marked as hidden while nothing is open. Read in Facebook's own scripts.
  closeButton: '> :first-child [role="button"]:not([aria-hidden="true"])',
  // The page leaves this much room for the bar. Facebook sets it on the root element and again on
  // elements that switch between light and dark.
  topBarHeight: '--header-height',
  usualTopBarHeight: '56px',
  topBarHeightOwners: ':root, .__fb-light-mode, .__fb-dark-mode',
  // An invisible message for screen readers, placed right after the app. Without the bar the app
  // fills the window, so this ends up just below it and makes the page scroll by one pixel.
  announcement: 'body > div > div > [role="alert"]',

  // The feed's address shows either the login form or the feed. The feed's top bar has menus, and
  // arrives seconds before the rest of the page.
  loginForm: 'input[type="password"], input[name="pass"]',
  topBarMenus: '[role="banner"] [role="navigation"]',

  // Where the main chat list is shown. Folders such as /messages/requests/ show other chats.
  chatListPath: /^\/messages(?:\/?$|\/(?:new|t|e2ee\/t)(?:\/|$))/,
  // Chat rows are links to /messages/t/<id>/, or /messages/e2ee/t/<id>/ when encrypted.
  chatLinks: 'a[href*="/t/"]',
  threadPath: /^\/messages\/(?:e2ee\/)?t\/[A-Za-z0-9._-]+\/?$/,
  threadPathInText: /\/messages\/(?:e2ee\/)?t\/[A-Za-z0-9._-]+/,
  // Facebook removes chat rows that are more than about 1000 pixels outside the visible part of the
  // list. At half that distance they are certainly still there.
  keptDistance: 500,

  // Inside a row: the name, then the last message, then its age.
  textBlock: '[dir="auto"]',
  timeLabel: 'abbr, time',
  separator: /^[\s·•]*[·•][\s·•]*$/,

  // An unread chat shows its last message in bold.
  boldWeight: 600,

  // "You: hello". Invisible marks surround the words when writing directions are mixed.
  ownMessage: /^\p{Cf}*(?:You|Bạn)\p{Cf}*\s*:/iu,
  // "You sent a photo." Friends also start sentences like this, but those chats are unread. "You missed an
  // audio call from Alice." is news, not something the user did. UNVERIFIED: how Vietnamese words it.
  ownAction: /^\p{Cf}*(?:You|Bạn)\s(?!missed\s|(?:đã\s|bị\s)*(?:bỏ\s)?(?:lỡ|nhỡ)\s)/iu,

  // A muted chat has a crossed-out bell in its row. Its label is translated, its shape is not.
  // Read in Facebook's own scripts. UNVERIFIED on a muted chat, and so is the Vietnamese label.
  mutedIcon: 'svg path[d^="M2.5 6c0-.322"]',
  labelled: '[aria-label], [title], img[alt]',
  mutedLabel: /\bmuted\b|\bnotifications? (?:are |is )?off\b|đã tắt (?:thông báo|tiếng)/i,

  // Facebook offers calls only to browsers it knows by name, and it does not know this app. Whoever tries to
  // call sees a dialog with the button "Install Chrome". That name is the same in every language.
  // UNVERIFIED for incoming calls. The dialog may name the caller, but guessing the chat by a name could open
  // the wrong one.
  dialogButtons: '[role="dialog"] :is(a, button, [role="button"], [role="link"])',
  refusedCall: /\bChrome\b/,

  // UNVERIFIED: whether the list shows "typing…" in place of the last message.
  typing: /(?:\bis typing|\bare typing|đang nhập|đang soạn tin)\s*(?:…|\.{3})?$/i,

  // Time labels, as [pattern, minutes per unit]. Unknown labels are simply not used.
  ages: [
    [/^(?:just )?now$|^vừa xong$|^bây giờ$/i, 0],
    [/^(\d+)\s*(?:m|mins?|minutes?|phút)(?: ago| trước)?$/i, 1],
    [/^(\d+)\s*(?:h|hrs?|hours?|giờ|tiếng)(?: ago| trước)?$/i, 60],
    [/^(\d+)\s*(?:d|days?|ngày)(?: ago| trước)?$/i, 1440],
    [/^(\d+)\s*(?:w|wks?|weeks?|tuần)(?: ago| trước)?$/i, 10080],
    [/^(\d+)\s*(?:y|yrs?|years?|năm)(?: ago| trước)?$/i, 525600],
  ],
});
