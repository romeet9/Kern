<img src=".github/kern-icon.png" width="128" alt="Kern's icon: a glass disc on a sunrise horizon">

# Kern

A small, quiet web browser for the Mac, with Claude in the side panel.

> **Kern is a fork of [Search](https://github.com/driceroland/Search), the browser made by [Office Commun](https://officecommun.com).** Nearly everything that makes it a good browser is their work. Kern changes the look, adds a Claude panel, and goes by its own name and icon. It isn't made, endorsed or supported by Office Commun, or by Anthropic, who make Claude. Please report problems with Kern here.

**[Download Kern](https://github.com/romeet9/Kern/releases/latest)** · macOS 14 or later, on a Mac with Apple silicon · free

Kern isn't signed with an Apple developer certificate, so macOS stops it the first time. Move it to Applications and open it once, then go to System Settings › Privacy & Security and choose **Open Anyway**. If you'd rather not, [build it yourself](#building-it). Chrome extensions need macOS 15.4 or later.

## What Kern adds

- **Claude beside the page.** A side panel that talks to the Claude Code already on your Mac, with your own sign-in there. Ask about the page you're on, or ask it to do something: it shows each step, and Kern asks you before anything that matters.
- **Your chats, kept.** Earlier conversations are in the panel, on your Mac.
- **New colours.** A palette per space, picked from a field of dots, with the Mac's glass behind the sidebar and the Claude panel. Each can be turned off in Settings.
- **A simpler Settings,** in plain words, with the rest behind Advanced.
- **A small player** at the foot of the sidebar for whatever is playing.

## What comes from Search

One field for addresses and searches, tabs down the left or across the top, spaces, split view, reading mode, an ad blocker, hiding parts of a page, floating video, passwords in the keychain, private tabs, and Chrome extensions on WebKit's own engine. No account and no telemetry. Their [README](https://github.com/driceroland/Search#readme) describes all of it.

## What Kern leaves out

- **Automatic updates.** Search's update feed would replace Kern with Search, so Kern never reads it. New versions are on this page.
- **News by email and the iPhone beta.** Those lists are Office Commun's. Kern sends nothing to them.
- **Sync with iCloud.** It needs an Apple developer certificate, which Kern doesn't have.

Kern keeps its own settings and data in `~/Library/Application Support/Kern/`, apart from Search's, so both can be installed.

## Privacy

Your history, tabs and bookmarks stay on your Mac, and passwords are in your macOS keychain. When you use the Claude panel, what you ask and what Claude reads from the page goes to Anthropic through Claude Code, under your account's terms. Without the panel, nothing is sent to Claude.

## Building it

You need macOS 14 or later and a Swift 6 toolchain (Xcode 16, or the Command Line Tools).

```sh
./build.sh
```

This makes `build/Kern.app`, signed only for your own Mac.

Inside the code, the main module, the `SEARCH_…` variables and a few file names still say Search. That keeps it easy to bring in Office Commun's later changes. [CONTRIBUTING.md](CONTRIBUTING.md) covers the tests.

## License

MIT, the same as Search. The original code is © 2026 Office Commun, and their notice stays in [LICENSE](LICENSE). "Search" and its icon are theirs; Kern uses its own. Other people's work in the app is listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
