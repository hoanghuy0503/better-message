# Security

## Report a vulnerability

Please do not open a public issue. On GitHub, use **Security and quality → Report a vulnerability** in this
repository. Only you and the maintainer can read such a report.

Never send your password, codes, cookies or chats, not even privately. Invented names and messages are enough to
explain a problem.

Only the latest version gets security fixes. An answer can take a few days.

These would be vulnerabilities, for example:

- Chats, cookies or passwords end up somewhere they should not be, such as in a log, in a file or on the network.
- A message is sent, or a chat is opened, without the user asking for it.
- A page that is not on `facebook.com` can send something to the app or open in its window.
- A chat, a link or a file can start another program, or can write outside of the Downloads folder.

Problems with Facebook itself belong to [Meta](https://bugbounty.meta.com/).

## How the app protects you

- **Limited by macOS.** The app runs in the App Sandbox with the hardened runtime. It may use the network, read files
  that you choose and save files to your Downloads folder. It has no access to the camera or the microphone.
- **Only Facebook in the window.** The window shows pages over HTTPS from `facebook.com` and its subdomains. Everything
  else opens in your browser. Parts of a page can come from other servers, as in any browser.
- **Little contact with the page.** The scripts that report to the app run in a world of their own, which the page
  cannot reach. The app accepts their messages only from the main frame of a Facebook page, checks every field, and
  drops whatever it does not know. Addresses of chats are taken apart and put together again.
- **Cleaned text.** Names and messages lose control characters and those that reverse the direction of text. They
  could disguise a sender or a file.
- **Checked downloads.** The app saves files only from Facebook's page and servers, and never replaces one that is
  already there. macOS checks them when you open them for the first time, as with any download.
- **Nothing extra.** There are no dependencies, no telemetry and no updates in the background. The app's scripts are
  part of the signed program.

[Privacy](README.md#privacy) lists what the app does with your data.

## What the app cannot protect you from

- Releases are not signed with an Apple developer account, so macOS cannot tell you who built them. Download the app
  only from this repository's Releases page and [check the download](README.md#check-the-download), or
  [build it yourself](README.md#build-from-source).
- Facebook sees what it sees in any browser.
- Whoever can use your Mac account can also open the app and read your chats.
