# Better Message

A small macOS app that shows Facebook's messages page in its own window, without the rest of Facebook.

> **Unofficial.** Better Message is an independent project. It is not affiliated with, endorsed by or
> supported by Meta. Facebook can change its site or its rules at any time. Use it at your own risk.

**Status: early development, no release yet.** The window, login and notifications exist. Hiding the
top bar, blocking the news feed, opening links in your browser, the unread badge, downloads, launch at
login and the private composer are still to come.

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

You need macOS 14 or later and Xcode 16 or later. There are no other dependencies. So far it has only
been built and tested with Xcode 27 on macOS 27.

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
- Message text is used only in memory, to show a notification. The text of chats you have already read
  never leaves the web page; the app only gets a scrambled fingerprint that tells it something changed.
- macOS keeps notifications in Notification Center until you clear them. Turn on
  **Better Message → Hide Message Previews** to show only the sender's name.
- There is no telemetry and no update check. All network traffic comes from Facebook's page, and
  Facebook sees what it would see in any browser.
- The app never sends a message or acts for you. It uses no unofficial API and does not pose as another browser.

## Limitations

- Releases are not notarized by Apple and run on Apple Silicon only.
- The app reads Facebook's page to notice new messages, so a redesign can break notifications until it is updated.
- Muted chats may still notify you. How Facebook marks them has not been confirmed yet.
- The same words sent twice in a row to a chat you have not read produce one notification.
- Passkeys and security keys will probably not work for login, because macOS reserves them for browsers
  and for a website's own apps. Use your password and a code.

## Report a problem without sharing your chats

Please do not post screenshots or copied page content. `Tools/describe-chat-list.js` describes how the
chat list is built with every name, message, link and picture left out. Its first lines explain how to run
it. Read the result yourself before you share it.

## License

[MIT](LICENSE)
