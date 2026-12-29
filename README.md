<p align="center"><img src="docs/images/icon.png" width="128" alt="Wrasse app icon, a small blue reef fish"></p>
<h1 align="center">Wrasse</h1>
<p align="center"><b>The Mac cleaner that can't go online.</b><br>
Free up disk space, remove apps completely, and clear out what deleted apps left behind.</p>

<p align="center">
  <a href="https://github.com/abhishekkajla230/wrasse/releases/latest/download/Wrasse.dmg"><b>Download for Mac</b></a> ·
  <a href="#install">Install guide</a> ·
  <a href="#check-it-yourself">Check it yourself</a> ·
  <a href="https://abhishekkajla230.github.io/wrasse/">Website</a>
</p>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/results-dark.png">
  <img src="docs/images/results-light.png" alt="Wrasse scan results showing app caches, leftovers from deleted apps and developer files, each marked Safe or Check first">
</picture>
<p align="center"><sub>Pictures show sample data.</sub></p>

## Your data stays on your Mac

A cleaner has to look around your files, so you should be able to trust it.

- **macOS blocks it from the internet.** When Wrasse opens, it asks macOS to refuse it all network access. Wrasse can't undo that while it's running.
- **It looks at names, sizes and dates.** It doesn't open your documents, photos or messages.
- **There's no account, ads, tracking or usage reports.**
- **You can check all of this.** The source code is public, and [here's how](#check-it-yourself).

## What it does

| | |
|---|---|
| **Clean** | Finds app caches, old logs, old installers, developer files and big files you've forgotten. |
| **Leftovers** | Finds files that stayed behind after you deleted an app. |
| **Uninstall** | Removes an app together with its settings, caches and saved data. |
| **Space** | Shows which folders use the most storage. |
| **Live status** | Shows processor, memory and disk use, and says in plain English if something needs attention. |
| **Undo** | Puts things back where they were, as long as they're still in the Trash. |

Every item tells you what it is, why it's listed and what happens if you remove it. Wrasse ticks only the ones marked **Safe**. The rest wait for you. After cleaning, it suggests what to do next.

## Install

You need **macOS 14 Sonoma or later**, on Apple silicon or Intel. So far it has been tested on Apple silicon only.

1. **[Download Wrasse.dmg](https://github.com/abhishekkajla230/wrasse/releases/latest/download/Wrasse.dmg)** and open it.
2. Drag **Wrasse** onto **Applications**.
3. Open Wrasse. The first time, macOS says it can't check the app. Click **Done**.
4. Go to **System Settings > Privacy & Security**, scroll down to Security and click **Open Anyway**. You only do this once per version.

**Why the warning?** Apple shows it for apps that haven't been through its paid developer program, and Wrasse hasn't. Apple's advice is to override it only if you trust the source, so [check the download](#check-it-yourself) first if you like. See [Apple's guide](https://support.apple.com/en-us/102445).

**Optional:** for a deeper scan, turn on Full Disk Access when Wrasse offers it. macOS may ask you to do that again after an update.

## Check it yourself

You don't have to take our word for any of this.

**The download was built from this code.** GitHub builds each release from the public source and signs a record of it. With [GitHub's command-line tool](https://cli.github.com):

```bash
gh attestation verify ~/Downloads/Wrasse.dmg --repo abhishekkajla230/wrasse
```

**It has no connections.** With Wrasse open, this lists any it has. It should print nothing:

```bash
lsof -nP -a -i -c Wrasse
```

**The code says the same.** The internet block is in [NetworkLock.swift](Sources/WrasseCore/NetworkLock.swift), and the rules for what it may never touch are in [SafetyGuard.swift](Sources/WrasseCore/SafetyGuard.swift). Every build also [fails if the app contains network functions](offline-check.sh).

The Help menu and the Privacy page have links to this page. Those open in your web browser, which does go online.

## What it never touches

Passwords and keychains, password managers and wallets, Mail, Messages, Safari data, photo and music libraries, iCloud and other cloud folders, and anything that belongs to macOS.

Two checks protect these: once when scanning, and again just before anything moves. [The tests](Sources/WrasseChecks/main.swift) try to break those rules on every build.

## Questions

<details><summary><b>Is it safe to delete caches on a Mac?</b></summary>

Usually, yes. Apps rebuild them when needed, so some may open a little slower once. Wrasse skips caches of apps that are open, and marks the few that can hold something useful as "Check first".
</details>

<details><summary><b>I cleaned, but my free space didn't change. Why?</b></summary>

Things go to the Trash first so you can undo. Click <b>Free the space now</b> to delete what Wrasse moved. It leaves the rest of your Trash alone.
</details>

<details><summary><b>How do I remove files left behind by an app I already deleted?</b></summary>

Click <b>Scan my Mac</b> and open <b>Leftovers from deleted apps</b>.
</details>

<details><summary><b>How do updates work?</b></summary>

Wrasse can't go online, so it can't check for updates. To hear about new versions, choose <b>Watch > Custom > Releases</b> at the top of this page.
</details>

<details><summary><b>How do I remove Wrasse?</b></summary>

Drag it from Applications to the Trash. Its undo list is in <code>~/Library/Application Support/Wrasse</code>.
</details>

## Found a problem?

[Tell us here](https://github.com/abhishekkajla230/wrasse/issues/new/choose). If something was listed that shouldn't be, please include its name and what Wrasse said about it.

## Build it yourself

You need Apple's command line tools (`xcode-select --install`).

```bash
git clone https://github.com/abhishekkajla230/wrasse.git && cd wrasse && ./build.sh && open dist/Wrasse.app
```

## Terms

Free to download and use. The code is public so you can check it, but it isn't open source: please don't republish it or build products from it. See [LICENSE](LICENSE).

Wrasse is named after the cleaner wrasse, a small reef fish that keeps bigger fish healthy. It isn't affiliated with Apple.
