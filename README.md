# Better Message

A small macOS app that shows Facebook's messages page in its own window, without the rest of Facebook.

> **Unofficial.** Better Message is an independent project. It is not affiliated with, endorsed by or
> supported by Meta. Facebook can change its site or its rules at any time. Use it at your own risk.

**Status: early development, no release yet.** Everything under "What it does" works with a real account and
Facebook in English. With Facebook in Vietnamese, the app has only been tested with invented chats.

## What it does

- Shows your messages and nothing else. Facebook's top bar is hidden, and the news feed is replaced by
  your messages.
- Notifies you of new messages with sender, preview and sound, and of missed calls, even while the window is
  closed. Closing the window only hides it: click the Dock icon to get it back, and press Cmd+Q to quit.
- Shows the number of unread chats on the Dock icon.
- Opens links in your default browser. That includes profiles, posts and other Facebook pages.
- Sends files and pictures that you choose, paste or drop, and saves files from chats to your Downloads folder.
- Hands calls to your browser. **Call in Browser** (⇧⌘C) opens the current chat in Chrome, or in your default
  browser if Chrome is not installed, and you start the call there.
- Recovers by itself after a crash or a lost connection, and tells you while messages cannot arrive.
- Opens when you log in, if you turn on **Better Message → Open at Login**. Its window stays closed.
- Remembers its window and zoom (⌘+ and ⌘−), and reloads with ⌘R.
- Speaks English and Vietnamese, and works with Facebook in both languages.

**To log out or switch accounts**, turn on **View → Show Facebook's Top Bar**. The account menu is there.

**To hide when you are typing**, turn on **Better Message → Hide Typing Indicator**. The page loads again, and from
then on others do not see "typing…" while you write. [How it works](#hide-typing-indicator)

**To hide when you are active**, use Facebook's own setting: click ••• above your chats, then **Preferences →
Active Status**. Facebook and Messenger each have their own, so check the apps on your phone as well.

### Hide Typing Indicator

Facebook can switch "typing…" off for a single chat, and its page looks that up before it reports that you are
typing. While this option is on, the app makes the answer "off" for every chat, so the page reports nothing. No
other part of Facebook's code is changed, and no traffic is blocked or altered.

- It only works in this app. Others still see when you type on your phone or in a browser.
- You still see when others are typing.
- Facebook can change its page at any time. If the app can no longer change the answer, it notices before you type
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

## Install
1. Download the .dmg from Releases and drag Better Message to Applications.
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

You need macOS 14 or later and Xcode 16 or later. There are no other dependencies. GitHub builds the app and runs
its tests with Xcode 16 on macOS 15 and with Xcode 27 on macOS 27. It has only been used with real chats on
macOS 27, and nothing has been tried on macOS 14.

| Command | What it does |
| --- | --- |
| `./build.sh` | Builds `build/Better Message.app` with an ad-hoc signature |
| `./build.sh install` | Builds the app and copies it to `/Applications` |
| `./build.sh test` | Runs the tests. They need no Facebook account and no network |
| `./build.sh dmg` | Packages the app as a `.dmg` with a SHA-256 checksum |

### Make a release

1. Set `CFBundleShortVersionString` in `App/Info.plist`, commit, and push a matching tag, such as `v0.1.0`.
2. GitHub Actions runs the tests, builds the `.dmg` and its checksum, and attaches them to a draft release.
3. Check the draft and publish it yourself. Nothing is public before that.

## Privacy

- You log in on Facebook's own page. The app never reads your password, codes or cookies.
- WebKit keeps you logged in, inside the app's own container: `~/Library/Containers/io.github.better-message`.
  macOS guards that folder from other apps. To erase everything, log out, quit the app and delete it.
- Message text is used only in memory, to show a notification. The app gets the last message of a chat only while
  it is unread, or while the chat is open and you are not using the window. For every other chat it only gets the
  time of the last message and a scrambled fingerprint, which tell it when something has changed.
- macOS keeps notifications in Notification Center until you clear them. Turn on
  **Better Message → Hide Message Previews** to show only the sender's name.
- macOS lets the app read only the files that you choose, paste or drop, and save only to your Downloads folder.
  It saves files only from Facebook's page and servers, and macOS checks them when you open them, as with any
  download.
- Links open at their real address. The app skips the Facebook page that normally sits in between, which
  records the click and also warns about some harmful sites.
- There is no telemetry and no update check. All network traffic comes from Facebook's page, and
  Facebook sees what it would see in any browser.
- The app never acts for you, with one exception: if the [private field](#hide-typing-indicator) appears and you
  press Enter in it, the app sends that message through Facebook's own box. Until then the text stays in memory
  and is never written to disk.
- The app uses no unofficial Facebook API and does not pose as another browser.

## Limitations

- Releases are not notarized by Apple and run on Apple Silicon only.
- The app relies on how Facebook builds its page. A redesign can break notifications, the badge, the hidden
  top bar or Hide Typing Indicator until the app is updated.
- The badge looks at the 20 chats at the top of the list, or a few less in a small window, because
  Facebook's page does not hold the others. Muted chats do not count. If you leave the list on a filter
  such as Groups, only those chats count after a minute or two.
- The app takes about 1.1 GB of memory, with its window open or closed. Nearly all of that is Facebook's page; the
  app itself takes about 35 MB (measured on an M1 Pro with macOS 27).
- When you close the window, or do not use it for a minute or two, the chat list goes back to its top. New
  messages appear there, and further down the app could not see them.
- On a computer, Facebook restores encrypted chats only with a PIN, a 40-character code or a one-time code
  from your phone. If **Restore now** answers "Something isn't working", your account may not have a PIN yet.
  [Create one](https://www.facebook.com/help/messenger-app/479091330683112) in the Messenger app on your
  phone, then restore in Better Message.
- Voice and video calls do not work in the app. Facebook offers them only to browsers that it knows by name, and
  the app does not pretend to be one. Use **Call in Browser**; you need to be logged in to Facebook there.
- The app cannot tell you that someone is calling. In tests with real calls, Facebook's page showed nothing
  while it rang. The app only announces the missed call afterwards, so keep your phone nearby.
- When someone sends the same message again before you have read the first one, such as 👍 and then 👍 again, the
  notification takes about four seconds. Only a time has changed on the page then, and the app first makes sure that
  no other text follows. Two within a second count as one.
- Passkeys and security keys will probably not work for login, because macOS reserves them for browsers
  and for a website's own apps. Use your password and a code.

## Report a problem without sharing your chats

Please do not post screenshots or copied page content. `Tools/describe-page.js` describes how the page is
built, with every name, message, link and picture left out. Its first lines explain how to run it. Read the
result yourself before you share it.

Please report vulnerabilities [privately](SECURITY.md). If you want to change something yourself, start with
[CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
