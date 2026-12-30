# Contributing

Kern is a small fork of [Search](https://github.com/driceroland/Search) by Office Commun. Issues and pull requests about Kern are welcome here. If something is also wrong in Search itself, please tell them too, in their repository: most of the code is theirs.

## Before writing code

For anything beyond a small fix, open an issue first and say what you want to change and why.

## What fits

- **Small changes.** One thing per pull request, easy to read from start to finish.
- **No new dependencies,** and no engine but WebKit.
- **Nothing that phones home.** No analytics, and nothing new sent from the app without a clear switch.
- **The existing style.** Comments explain why, not what the next line does. No force-unwraps on anything that can fail.
- **A clean build,** with no new warnings.
- **No real keys or tokens** in code, tests, issues or logs. `gitleaks git --pre-commit --staged` with the repo's `.gitleaks.toml` catches most of them.

A pull request that changes what people see adds a line at the top of [CHANGELOG.md](CHANGELOG.md).

## Branches

`kern` is Kern. `main` is Search, as Office Commun publishes it, and is where their changes come in from. Send pull requests to `kern`.

## Names in the code

The app is Kern, but the main module, the `SEARCH_` variables, `Search.sdef` and the entitlements files keep their old names, so changes from Search are easy to bring in. Text that people read says Kern.

## Testing

Run `./build.sh` first. The live tests start `build/Kern.app` hidden, in a test world with its own settings and files, and never touch the Kern you use:

```sh
python3 Tests/split_view.py
```

The unit tests in `Tests/SearchTests` run with `swift test`, which needs Xcode. Some tests that came with the fork fail or need a particular setup, so compare with a build of the `kern` branch before blaming a change.

`./bench` drives a running copy from the shell (`./bench help`), and `./bench-mcp` lets a coding agent do the same with an isolated copy. To let an agent use the Kern you have open, turn on Settings › About › Developer › Let coding agents use Kern and give it `./search-mcp`; Kern asks you before each one connects.

## Saying something is faster, or touching what must stay fast

Tabs, the column, the address field, launch: put a before and after in the
pull request, better or worse, from the same Mac. Keep a build of `kern`
beside yours, and run each one twice, in turn:

```
PERF_APP=/path/to/kern/build/Kern.app python3 Tests/perf_many_tabs.py 100
python3 Tests/perf_many_tabs.py 100
```

`Tests/busy_tabs.py` does the same for pages that keep changing behind the
one in front, and `Tests/idle_energy.py` for doing nothing. Each runs in a
hidden test world of its own and never touches the Kern you use. Counts
and instructions say more than milliseconds, which move with whatever else
the Mac is doing.

## Reporting a bug

[Open an issue](https://github.com/romeet9/Kern/issues) with what you did, what you expected, what happened instead, and your macOS version. A crash log, if there is one, is at `~/Library/Application Support/Kern/crash.log`. It stays on your Mac unless you paste it into the issue yourself.

### A tab sometimes stays blank for several seconds

If you can still switch tabs while a new or waking tab waits, try the same page in Safari on the same network. One possible cause is **Auto proxy discovery**. When macOS looks for a proxy and the lookup times out, WebKit can spend seconds waiting before it asks for the page. An immediate retry can be fast because macOS remembers the failed lookup for a while.

Check [System Settings › Network › your connection › Details › Proxies](https://support.apple.com/guide/mac-help/change-proxy-settings-on-mac-mchlp2591/mac). Changes here affect every app using that network service. On a work or school network, check with the administrator first.

If Auto proxy discovery is on and you know the network doesn't need it, turn it off briefly and try several fresh tabs over a few minutes. Restore the original setting afterwards.

If you report a delay, include roughly how long the page stayed blank, whether it happened in a new or waking tab and what happened in Safari. Leave out private addresses and raw network logs.
