// Describes how Facebook builds its messages page, without names, messages, links or pictures.
//
// Use it to check the assumptions in Sources/FacebookPage/Scripts/page-config.js, or to report a
// problem without sharing your chats:
//
//   1. In Better Message, choose View > Allow Web Inspector Until Quit.
//   2. In Safari, turn on Settings > Advanced > Show features for web developers.
//   3. In Safari, open Develop > (your Mac) > Better Message > www.facebook.com.
//   4. Paste this file into the Console and press Return.
//   5. Read the result yourself before you share it.
(() => {
  // Only these interface words are printed. Every other word becomes □, every number #, and every
  // emoji or unusual sign ◇.
  let words = new Set(`muted mute unmute notification notifications off unread read mark as message messages active
    now menu more options pinned pin seen sent delivered typing minute minutes hour hours day days week weeks ago you
    đã tắt bật thông báo tiếng chưa đọc đánh dấu là tin nhắn đang hoạt động ghim xem gửi tùy chọn khác nhập soạn phút
    giờ ngày tuần trước vừa xong bạn`.split(/\s+/));
  const redact = (text) => text.trim()
    .replace(/[\u200d\ufe0e\ufe0f]/g, '') // Invisible parts of emoji.
    .replace(/[\p{L}\p{M}\p{N}_]+/gu, (word) =>
      words.has(word.toLowerCase()) ? word : /^\d+$/.test(word) ? '#' : '□')
    .replace(/[^\p{L}\p{M}\s□#.,:;!?…·•'"()/+-]+/gu, '◇');

  function describe(node, depth) {
    const indent = '  '.repeat(depth);
    if (node.nodeType === Node.TEXT_NODE) {
      if (!node.data.trim()) return [];
      const weight = getComputedStyle(node.parentElement).fontWeight;
      const box = node.parentElement.getBoundingClientRect();
      return [`${indent}text "${redact(node.data)}" weight=${weight} size=${Math.round(box.width)}x${Math.round(box.height)}`];
    }
    if (node.nodeType !== Node.ELEMENT_NODE) return [];

    const notes = ['role', 'dir', 'aria-hidden', 'aria-current', 'data-visualcompletion']
      .filter((name) => node.hasAttribute(name)).map((name) => `${name}=${redact(node.getAttribute(name))}`);
    for (const name of ['aria-label', 'title', 'alt']) {
      if (node.getAttribute(name)) notes.push(`${name}="${redact(node.getAttribute(name))}"`);
    }
    if (node.matches('a[href*="google.com"]')) notes.push('to=google');
    // The shape of an icon says nothing about a person, and may be all that marks a muted chat.
    if (node.localName === 'path') notes.push(`shape=${(node.getAttribute('d') ?? '').slice(0, 32)}`);

    const children = [...node.childNodes].flatMap((child) => describe(child, notes.length ? depth + 1 : depth));
    return notes.length ? [`${indent}${node.localName} ${notes.join(' ')}`, ...children] : children;
  }

  const links = [...document.querySelectorAll('a[href*="/t/"]')].filter((link) => link.textContent.trim());
  const root = document.documentElement;
  const bars = [...document.querySelectorAll('[role="banner"]')].map((bar) => bar.checkVisibility() ? 'shown' : 'hidden');
  const main = document.querySelector('[role="main"]')?.getBoundingClientRect();
  const report = [
    `chat links: ${links.length}, language: ${root.lang}`,
    `top bar: ${bars.join(' ') || 'none'}, room for it: ${getComputedStyle(root).getPropertyValue('--header-height')}`,
    `message boxes: ${document.querySelectorAll('[role="textbox"][contenteditable="true"]').length}`,
    `window: ${innerWidth}x${innerHeight}, page: ${root.clientWidth}x${root.scrollHeight}, `
      + `conversation: from ${Math.round(main?.top)} to ${Math.round(main?.bottom)}`,
    ...links.slice(0, 8).flatMap((link, index) =>
      [`--- row ${index + 1}`, ...describe(link.closest('[role="row"], li') ?? link, 0)]),
  ];

  // A dialog, for example the one that appears after an attempt to call. It contains no messages, so more
  // interface words can be printed.
  words = new Set(`incoming call calls calling missed audio voice video chat room group join get install chrome browser
    supported support not is isn t couldn make to on by our your this feature app phone use now close answer accept
    decline ignore cuộc gọi đến nhỡ thoại nhóm trình duyệt hỗ trợ không ứng dụng điện máy cài đặt dùng đóng trả lời từ
    chối bỏ qua`.split(/\s+/));
  const dialogs = [...document.querySelectorAll('[role="dialog"]')].filter((dialog) => dialog.checkVisibility());
  dialogs.forEach((dialog, index) => {
    report.push(`--- dialog ${index + 1}`, ...describe(dialog, 0).slice(0, 80));
  });

  console.log(report.join('\n'));
  return report.join('\n');
})();
