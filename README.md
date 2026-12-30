<p align="center">
  <img src=".github/kern-icon.png" alt="Kern's icon: a glass disc on a sunrise horizon" width="128" height="128">
</p>

<h1 align="center">Kern</h1>

<p align="center">
  A small, quiet web browser for the Mac, with Claude beside the page.<br>
  Free and open source. A fork of <a href="https://github.com/driceroland/Search">Search</a> by <a href="https://officecommun.com">Office Commun</a>.
</p>

<p align="center">
  <a href="https://github.com/romeet9/Kern/releases/latest"><b>Download for macOS</b></a> ·
  <a href="CHANGELOG.md">What's new</a> ·
  <a href="#coming-from-arc">Coming from Arc</a> ·
  <a href="#keyboard">Keyboard</a> ·
  <a href="https://github.com/romeet9/Kern/issues">Report a problem</a>
</p>

<p align="center">
  <a href="https://github.com/romeet9/Kern/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/romeet9/Kern?label=release"></a>
  <img alt="macOS 14 or later, Apple silicon" src="https://img.shields.io/badge/macOS-14%2B%20·%20Apple%20silicon-lightgrey">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/github/license/romeet9/Kern"></a>
</p>

<p align="center">
  <img src=".github/kern-window.jpg" alt="Kern's window: tabs and pinned sites down the left, a Wikipedia page in the middle, and the Claude panel on the right" width="760">
</p>

Kern keeps your tabs down the side and gives the rest of the window to the page. Claude sits next to it, so you can ask about what you're reading, or have it do something there and watch each step. Every space gets its own colour, with the Mac's own glass behind it.

It runs on WebKit, the engine already inside every Mac, so there's no second browser engine to download and keep updated.

> **Kern is a fork.** Nearly everything that makes it a good browser is the work of [Office Commun](https://officecommun.com), who make [Search](https://github.com/driceroland/Search). Kern changes the look, adds the Claude panel, and goes by its own name and icon. It isn't made, endorsed or supported by them, or by Anthropic, who make Claude. Please report problems with Kern here.

## Install

<p align="center">
  <a href="https://github.com/romeet9/Kern/releases/latest"><img alt="Download for Mac" src=".github/download.png" width="272" height="60"></a>
</p>

<p align="center">
  Unzip it and drag Kern to Applications.<br>
  Kern isn't signed with an Apple developer certificate, so macOS stops it the first time.<br>
  Open it once, then go to <b>System Settings › Privacy &amp; Security</b> and choose <b>Open Anyway</b>.
</p>

<p align="center">
  Would you rather not? <a href="#build-from-source">Build it yourself</a>.
</p>

## What Kern adds

| New in Kern | What it does |
|---|---|
| **Claude beside the page** | A side panel that uses the Claude Code already on your Mac, with your own sign-in. It shows each step, and asks you before anything that matters |
| **Your chats, kept** | Earlier conversations stay in the panel, saved on your Mac |
| **New colours** | A palette for each space, picked from a field of dots, with glass behind the sidebar and the Claude panel. Each can be turned off |
| **A simpler Settings** | Plain words first, with the rest behind Advanced |
| **A small player** | Whatever is playing, at the foot of the sidebar |

## Coming from Arc

Most of these come from Search. A few start switched off, and you'll find them in Settings.

| Arc feature | Kern |
|---|---|
| Spaces | ✅ Each with its own colour |
| Pinned tabs and favorites | ✅ |
| Folders | ✅ |
| Live folders | ✅ From any web feed |
| Auto-archive | ✅ Tabs Kern closes for you wait in History › Archived Tabs… |
| Command bar | ✅ One field for addresses, searches and open tabs |
| Little Arc | ✅ A small window for links from other apps |
| Split View | ✅ Up to four pages |
| Peek | ✅ |
| Picture in Picture | ✅ |
| Air Traffic Control | ✅ Send a site's links to a space |
| Profiles | ✅ |
| Boosts | Partly: hide parts of a page, or write your own CSS for a site |
| Developer Mode | ✅ |
| Private windows | ✅ As private tabs |
| Chrome extensions | ✅ On macOS 15.4 or later, through WebKit. Some may not work as they do in Chrome |
| Import from Arc | ✅ |
| Arc Max | Claude, in the side panel |
| Passkeys | Not in Kern: they need an Apple developer certificate |
| Easels | No |

## Import

Choose **File › Bring Things Over…** and pick your old browser.

- **Arc:** spaces and pinned tabs, plus open tabs, bookmarks, history and passwords.
- **Zen:** spaces and pinned tabs, plus open tabs, bookmarks and history.
- **Chrome, Dia, Brave, Edge, Vivaldi, Opera, Helium and others built on Chromium:** open tabs, bookmarks, history and, from most of them, passwords.
- **Firefox:** open tabs, bookmarks and history.
- **Safari and Orion:** bookmarks and history.

## Keyboard

You can change these in **Settings › Keyboard & Mouse › Keyboard shortcuts**. The ones you'll use most:

| Shortcut | Action |
|---|---|
| <kbd>⌘</kbd> <kbd>T</kbd> | New tab |
| <kbd>⌘</kbd> <kbd>L</kbd> | Edit the address |
| <kbd>⌘</kbd> <kbd>K</kbd> | Search your tabs |
| <kbd>⌘</kbd> <kbd>W</kbd> | Close tab |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>T</kbd> | Reopen closed tab |
| <kbd>⌘</kbd> <kbd>S</kbd> | Hide or show the sidebar |
| <kbd>⌃</kbd> <kbd>1</kbd>…<kbd>9</kbd> | Go to a space |
| <kbd>⌘</kbd> <kbd>1</kbd>…<kbd>9</kbd> | Go to a tab |
| <kbd>⌃</kbd> <kbd>Tab</kbd> | Switch to a recent tab |
| <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>N</kbd> | Split view |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>N</kbd> | New private tab |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>C</kbd> | Copy the address |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>R</kbd> | Reading mode |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>P</kbd> | Float the video |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>H</kbd> | Hide part of a page |
| <kbd>⌘</kbd> <kbd>Y</kbd> | History |
| <kbd>⌥</kbd> <kbd>⌘</kbd> <kbd>I</kbd> | Web Inspector |

## Privacy and security

Kern has no account and no telemetry. Your history, tabs and bookmarks are plain files in `~/Library/Application Support/Kern`, and passwords are in your Mac's keychain. An ad blocker stops ads and trackers before a page loads them.

When you use the Claude panel, what you ask and what Claude reads from the page goes to Anthropic through Claude Code, under your account's terms. If you never use it, nothing is sent to Claude.

To report a security problem privately, see [SECURITY.md](SECURITY.md).

## What Kern leaves out

- **Automatic updates.** Search's update feed would replace Kern with Search, so Kern never reads it. New versions appear on the [releases page](https://github.com/romeet9/Kern/releases).
- **iCloud sync.** Like passkeys, it needs an Apple developer certificate.
- **News by email and the iPhone beta.** Those lists belong to Office Commun, and Kern sends nothing to them.

Kern keeps its data apart from Search's, so you can have both installed.

## Build from source

    ./build.sh          # makes build/Kern.app, signed only for your own Mac

You need macOS 14 or later and a Swift 6 toolchain: Xcode 16, or the Command Line Tools.

Inside the code, the main module, the `SEARCH_…` variables and a few file names still say Search. That makes it easier to bring in Office Commun's later changes. [CONTRIBUTING.md](CONTRIBUTING.md) covers the tests and sending a change.

## License

MIT, the same as Search; see [LICENSE](LICENSE). The original code is © 2026 Office Commun. "Search" and its icon are theirs, and Kern uses its own. Other people's work in the app is listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Arc is a trademark of The Browser Company, and Kern isn't affiliated with it.

The picture shows Wikipedia's article on [sunrise](https://en.wikipedia.org/wiki/Sunrise), shared under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). The beach photo in it is by Nick Harris, under [CC BY 2.5](https://creativecommons.org/licenses/by/2.5).
