<div align="center">

<img src="docs/icon.png" width="128" height="128" alt="The icon of Better Message">

# Better Message

**Your Facebook messages in their own Mac window. No news feed, no distractions.**

[![Latest release](https://img.shields.io/github/v/release/hoanghuy0503/better-message?label=release&color=f1633a)](https://github.com/hoanghuy0503/better-message/releases/latest)
[![Tests](https://github.com/hoanghuy0503/better-message/actions/workflows/test.yml/badge.svg?branch=main)](https://github.com/hoanghuy0503/better-message/actions/workflows/test.yml)
![macOS 14 or later](https://img.shields.io/badge/macOS-14_or_later-4a5568)
![Apple Silicon](https://img.shields.io/badge/Mac-Apple_Silicon-4a5568)
![Swift 6](https://img.shields.io/badge/Swift-6-f05138)
[![License: MIT](https://img.shields.io/badge/license-MIT-2a9d62)](LICENSE)

[**Download for Mac**](https://github.com/hoanghuy0503/better-message/releases/latest) ·
[What it does](#what-it-does) ·
[Install](#install) ·
[Privacy](#privacy) ·
[Limitations](#limitations)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/window-dark.webp">
  <img src="docs/window-light.webp" alt="The window of Better Message: a list of chats next to an open conversation. A notification announces a new message, and the Dock icon counts two unread chats.">
</picture>

<sub>All people and messages in this picture are invented. Facebook's own page looks a little different.</sub>

</div>

> [!IMPORTANT]
> **Unofficial.** Better Message is an independent project. It is not affiliated with, endorsed by or
> supported by Meta. Facebook can change its site or its rules at any time. Use it at your own risk.

## Why?

Meta closed [its Messenger app for the Mac](https://techcrunch.com/2025/12/15/facebook-messengers-desktop-app-is-no-more/)
in December 2025 and [messenger.com](https://www.techcrunch.com/2026/02/19/meta-is-shutting-down-messengers-standalone-website/)
in April 2026. What is left on a Mac is a page on facebook.com, one click away from the news feed.

Better Message gives that page a window, a Dock icon and notifications of its own, and leaves out the rest of
Facebook.

## What it does

- 💬 **Only your messages.** Facebook's top bar is hidden, and the news feed is replaced by your messages.
- 🔔 **Notifications** of new messages with sender, preview and sound, and of missed calls, even while the window is
  closed.
- 🔴 **Unread chats** are counted on the Dock icon.
- 🤫 **No "typing…"** for others while you write, if you want. [How it works](#hide-typing-indicator)
- 📎 **Files and pictures** can be chosen, pasted or dropped. Files from chats go to your Downloads folder.
- 🔗 **Links** open in your default browser. That includes profiles, posts and other Facebook pages.
- 📞 **Calls** go to your browser. **Call in Browser** (⇧⌘C) opens the current chat in Chrome, or in your default
  browser if Chrome is not installed, and you start the call there.
- 🛟 **It recovers by itself** after a crash or a lost connection, and tells you while messages cannot arrive.
- 🌏 **English and Vietnamese**, for the app itself and for Facebook's page.

Everything here works with a real account and Facebook in English. With Facebook in Vietnamese, the app has only been
tested with invented chats.

### Tips

| You want to… | Do this |
| --- | --- |
| Get messages without a window in the way | Close the window. That only hides it: the Dock icon brings it back, and ⌘Q quits |
| Have the app ready after you log in | Turn on **Better Message → Open at Login**. Its window stays closed |
| Hide when you are typing | Turn on **Better Message → Hide Typing Indicator** |
| Hide when you are active | Use Facebook's own setting: click ••• above your chats, then **Preferences → Active Status**. Facebook and Messenger each have their own, so check the apps on your phone as well |
| Keep message text out of notifications | Turn on **Better Message → Hide Message Previews**. They then show only the sender's name |
| Log out or switch accounts | Turn on **View → Show Facebook's Top Bar**. The account menu is there |
| Change the size of the text, or reload | ⌘+ and ⌘−, or ⌘R. The app remembers its window and zoom |

### Hide Typing Indicator

Turn on **Better Message → Hide Typing Indicator**. The page loads again, and from then on others do not see "typing…"
while you write.

- It only works in this app. Others still see when you type on your phone or in a browser.
- You still see when others are typing.

<details>
<summary><b>How it works, and what happens when Facebook changes its page</b></summary>

Facebook can switch "typing…" off for a single chat, and its page looks that up before it reports that you are
typing. While this option is on, the app makes the answer "off" for every chat, so the page reports nothing. No
other part of Facebook's code is changed, and no traffic is blocked or altered.

Facebook can change its page at any time. If the app can no longer change the answer, it notices before you type
and shows a private field below the page. If Facebook stops looking up the answer, the app cannot notice, and
others see you typing again.

**The private field** keeps what you write to itself until you press Enter. Then the app puts the text into Facebook's
own box and sends it once. Others may see "typing…" for that moment. Shift+Enter starts a new line. As it has not been
needed yet, it has only been tested outside of real chats.

- Facebook's own box is still there. If you write in it, others can see that you are typing. The line below the
  private field turns orange to remind you.
- Every chat keeps its own draft, and a draft can only be sent to that chat. If another chat opens in the meantime,
  or the app cannot tell for certain which box belongs to the chat, it sends nothing, keeps your text and tells
  you why.
- Drafts exist only in memory. They are gone when you quit the app.
- To answer a certain message, choose **Reply** on the page as usual. Pictures and files wait in Facebook's own box
  and go along with your next message. "@name" is sent as plain text.
- Facebook marks a chat as read only while its page has the keyboard. The app lends it the keyboard for a moment, but
  not while you are writing. Until you have sent the message, the chat can stay unread.

</details>

## Install
1. Download the .dmg from [Releases](https://github.com/hoanghuy0503/better-message/releases/latest) and drag Better Message to Applications.
2. Open the app. macOS will block it because it is not notarized by Apple. Click Done.
3. Go to System Settings → Privacy & Security, scroll down and click Open Anyway.
4. Confirm with your password or Touch ID.

You may need to repeat steps 2–4 after installing a new version.
Only download from this repository's Releases page. If you prefer, build from source instead.

### Check the download

Each release has a `.sha256` file next to the `.dmg`. Download both, then run this in the same folder:

```bash
shasum -a 256 -c Better-Message-*.dmg.sha256
```

## Build from source

Better Message is written in Swift, with AppKit and WKWebView. There is no Electron in it, and there are no other
dependencies: macOS 14 or later and Xcode 16 or later are enough.

GitHub builds the app and runs its tests with Xcode 16 on macOS 15 and with Xcode 27 on macOS 27. It has only been
used with real chats on macOS 27, and nothing has been tried on macOS 14.

| Command | What it does |
| --- | --- |
| `./build.sh` | Builds `build/Better Message.app` with an ad-hoc signature |
| `./build.sh install` | Builds the app and copies it to `/Applications` |
| `./build.sh test` | Runs the tests. They need no Facebook account and no network |
| `./build.sh dmg` | Packages the app as a `.dmg` with a SHA-256 checksum |

### Make a release

1. Set `CFBundleShortVersionString` in `App/Info.plist`, commit, and push a matching tag, such as `v0.1.0`.
2. GitHub Actions runs the tests, builds the `.dmg` and its checksum, and attaches them to a draft release.
3. Check the draft, add what is new, and publish it yourself. Nothing is public before that.

## Privacy

There is no telemetry and no update check. All network traffic comes from Facebook's page, and Facebook sees what it
would see in any browser.

- 🔑 **Your login.** You log in on Facebook's own page. The app never reads your password, codes or cookies. WebKit
  keeps you logged in, inside the app's own container: `~/Library/Containers/io.github.better-message`. macOS guards
  that folder from other apps. To erase everything, log out, quit the app and delete it.
- 💬 **Your messages.** Message text is used only in memory, to show a notification. The app gets the last message of
  a chat only while it is unread, or while the chat is open and you are not using the window. For every other chat it
  only gets the time of the last message and a scrambled fingerprint, which tell it when something has changed.
- 🔔 **Your notifications.** macOS keeps them in Notification Center until you clear them. Turn on
  **Better Message → Hide Message Previews** to show only the sender's name.
- 📁 **Your files.** macOS lets the app read only the files that you choose, paste or drop, and save only to your
  Downloads folder. It saves files only from Facebook's page and servers, and macOS checks them when you open them, as
  with any download.
- 🔗 **Your clicks.** Links open at their real address. The app skips the Facebook page that normally sits in between,
  which records the click and also warns about some harmful sites.
- ✋ **Your say.** The app never acts for you, with one exception: if the [private field](#hide-typing-indicator)
  appears and you press Enter in it, the app sends that message through Facebook's own box. Until then the text stays
  in memory and is never written to disk.
- 🧩 **No tricks.** The app uses no unofficial Facebook API and does not pose as another browser.

## Limitations

- **Releases** run on Apple Silicon only and are not notarized by Apple. [Install](#install) explains how to open the
  app anyway.
- **Login.** Passkeys and security keys will probably not work, because macOS reserves them for browsers and for a
  website's own apps. Use your password and a code.
- **Encrypted chats.** On a computer, Facebook restores them only with a PIN, a 40-character code or a one-time code
  from your phone. If **Restore now** answers "Something isn't working", your account may not have a PIN yet.
  [Create one](https://www.facebook.com/help/messenger-app/479091330683112) in the Messenger app on your
  phone, then restore in Better Message.
- **Calls.** Voice and video calls do not work in the app. Facebook offers them only to browsers that it knows by
  name, and the app does not pretend to be one. Use **Call in Browser**; you need to be logged in to Facebook there.
- **Incoming calls.** The app cannot tell you that someone is calling. In tests with real calls, Facebook's page
  showed nothing while it rang. The app only announces the missed call afterwards, so keep your phone nearby.
- **Changes by Facebook.** The app relies on how Facebook builds its page. A redesign can break notifications, the
  badge, the hidden top bar or Hide Typing Indicator until the app is updated.
- **Memory.** The app takes about 1.1 GB, with its window open or closed. Nearly all of that is Facebook's page; the
  app itself takes about 35 MB (measured on an M1 Pro with macOS 27).

<details>
<summary><b>The fine print about the badge, the chat list and repeated messages</b></summary>

- The badge looks at the 20 chats at the top of the list, or a few less in a small window, because
  Facebook's page does not hold the others. Muted chats do not count. If you leave the list on a filter
  such as Groups, only those chats count after a minute or two.
- When you close the window, or do not use it for a minute or two, the chat list goes back to its top. New
  messages appear there, and further down the app could not see them.
- When someone sends the same message again before you have read the first one, such as 👍 and then 👍 again, the
  notification takes about four seconds. Only a time has changed on the page then, and the app first makes sure that
  no other text follows. Two within a second count as one.

</details>

## Report a problem without sharing your chats

Please do not post screenshots or copied page content. `Tools/describe-page.js` describes how the page is
built, with every name, message, link and picture left out. Its first lines explain how to run it. Read the
result yourself before you share it.

Please report vulnerabilities [privately](SECURITY.md).

## Contribute

Ideas and changes are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md). And if Better Message is useful to you,
a ⭐ helps others to find it.

## License

[MIT](LICENSE)
