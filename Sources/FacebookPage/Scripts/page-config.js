// Everything Better Message assumes about Facebook's page. If the page changes, start here.
//
// Rules: no hashed class names, and text patterns must cover English and Vietnamese.
// "UNVERIFIED" marks an assumption nobody has checked on the live page yet.
// Tools/describe-chat-list.js prints the real structure without any names or messages.

const PAGE = Object.freeze({
  // Chat rows are links to /messages/t/<id>/, or /messages/e2ee/t/<id>/ when encrypted.
  chatLinks: 'a[href*="/t/"]',
  threadPath: /^\/messages\/(?:e2ee\/)?t\/[A-Za-z0-9._-]+\/?$/,
  threadPathInText: /\/messages\/(?:e2ee\/)?t\/[A-Za-z0-9._-]+/,

  // Inside a row: the name, then the last message, then its age.
  textBlock: '[dir="auto"]',
  timeLabel: 'abbr, time',
  separator: /^[\s·•]*[·•][\s·•]*$/,

  // An unread chat shows its last message in bold.
  boldWeight: 600,

  ownMessage: /^(?:You|Bạn)\s*:/i,

  // UNVERIFIED: how a muted chat is marked. Facebook may use an icon without any label.
  labelled: '[aria-label], [title], img[alt]',
  mutedLabel: /\bmuted\b|\bnotifications? (?:are |is )?off\b|đã tắt (?:thông báo|tiếng)/i,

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
