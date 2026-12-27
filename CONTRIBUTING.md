# Contributing

Bug reports, fixes and translations are welcome. For bigger changes, please open an issue first, so that nobody works
for nothing. Report vulnerabilities [privately](SECURITY.md).

## Never share personal data

This matters more than any feature. Issues, commits and pull requests are public, and stay so even after you
delete them.

- No screenshots of a real account, no real names, messages, chat addresses or profile links.
- No cookies, recorded network traffic or saved Facebook pages, and none of Facebook's own code.
- Tests use invented people and short ids, such as "Alice Example" and `1001`.

[Report a problem without sharing your chats](README.md#report-a-problem-without-sharing-your-chats) explains how to
describe Facebook's page safely.

## What the app will not do

These rules keep accounts and chats safe. Changes that break them cannot be accepted.

- Read, log, store or transmit cookies, passwords or chats. Message text is only used in memory, for notifications and
  for the private field.
- Send messages or act for the user. The only exceptions follow a clear action by the user: opening a chat from a
  notification, and sending from the private field.
- Connect to any server on its own. There is no telemetry and no update check.
- Use unofficial APIs, pose as another browser, or block or change Facebook's network traffic.
- Get in the way of a login, a two-factor code or a checkpoint.
- Depend on third-party packages.

If you copy code from somewhere else, name the source and its license, and keep the notices it requires. Code under
the GPL or AGPL cannot be used here.

## Build and test

```bash
./build.sh test
```

This runs all tests. They need no Facebook account and no network: the real scripts run in a real web view, against
[an invented page](Tests/FacebookPageTests/Fixtures/messages.html). The [README](README.md#build-from-source) lists
the other commands. GitHub runs the same tests for every pull request.

## Where things are

| Folder | What is in it |
| --- | --- |
| `Sources/BetterMessageCore` | The rules, without any user interface: addresses, new messages, unread chats, drafts |
| `Sources/FacebookPage` | Everything that knows how Facebook's page is built, including the scripts |
| `Sources/BetterMessage` | The app itself: window, menus, notifications |
| `App` | Icon, permissions and translations |

**When Facebook changes its page**, start with
[page-config.js](Sources/FacebookPage/Scripts/page-config.js). It holds every assumption about the page.

- Do not use Facebook's class names. They are random and change all the time.
- Patterns for text have to cover Facebook in English and Vietnamese.
- Mark what nobody has seen on the real page yet with `UNVERIFIED`.

## Before you open a pull request

- `./build.sh test` passes, and new rules have a test.
- Text in the app exists in English and in `App/vi.lproj/Localizable.strings`. A test finds missing translations.
- Code, comments and documents are in English.
- Say what you have tried with a real account and what you have not. Do not add pictures of it.

Your contribution is published under the [MIT License](LICENSE).
