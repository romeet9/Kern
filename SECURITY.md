# Security

Kern handles your passwords, your history and every page you open, so a hole in it matters more than most bugs. If you find one, please report it privately first.

## How to report

On GitHub, open the repository's **Security** tab and choose [**Report a vulnerability**](https://github.com/romeet9/Kern/security/advisories/new). Say what you found, where in the code, and how to see it happen. Please don't try it on other people's accounts or data, and don't open a public issue about it until a fix is out.

Kern is a fork of [Search](https://github.com/driceroland/Search). If the problem is also in Search, please [report it to Office Commun](https://github.com/driceroland/Search/security/advisories/new) as well.

Kern doesn't update itself yet, so a fix reaches people only when they install the new version from this page.

## What counts

Anything that lets a web page, an extension, another app or someone on the
network do more than they should: read files, passwords, cookies or
history, get around a permission, open another app without asking, or
change the app itself. Its keychain items, its
extensions layer, the Claude panel and `./bench` are all in scope.

A site that doesn't work, or an extension that behaves differently from
Chrome, is a bug rather than a security problem: open an
[issue](https://github.com/romeet9/Kern/issues) for those.
