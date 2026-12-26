// Keeps the worker that handles end-to-end encrypted chats alive. Runs in the page's own world, before
// any page script.
//
// Facebook runs those chats in a shared worker. Because the page also asks to be isolated from other
// windows, WebKit gives that worker a process of its own, and ends a process without a page whenever
// memory is tight. Seen on macOS 27.2: it ended 836 times in five minutes, and each time the worker
// had to start from nothing.
//
// Without shared workers, Facebook uses a worker inside the page's own process, which WebKit keeps.
// This app shows a single page, so there is nothing to share.

delete window.SharedWorker;
