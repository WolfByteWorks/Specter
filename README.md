<p align="center">
  <img src="docs/images/app-icon.png" width="160" alt="Specter app icon">
</p>

<h1 align="center">Specter<sup>™</sup></h1>

<p align="center"><b>Keeps Bluetooth headphones and speakers awake on your Mac.</b></p>

Many Bluetooth speakers and headphones go to sleep after a few minutes of silence, then cut off the start of the next sound or drop the connection. Specter<sup>™</sup> sits in the menu bar and plays a one-second tone too low and quiet to hear (25 Hz at -50 dB) every few minutes so they stay connected and ready. It is a real signal rather than pure digital silence, because some soundbars (such as the JBL BAR 1000) ignore silence and go to standby anyway. You hear nothing, and it uses next to no power.

<p align="center">
  <img src="docs/images/menu.png" width="420" alt="Specter menu: Running every 1 min, Pause, interval choices, Menu Bar Icon (GhostDragon, Ember, Snow), About Specter, Check for Updates, Quit Specter">
</p>

## Features

- Lives in the menu bar; no Dock icon, no windows in your way.
- Plays an inaudible one-second tone every 1, 5 or 8 minutes (your choice is remembered).
- At most every 5 minutes, while the tone plays, tells the speaker "playing" for a few seconds, so speakers that shut off 10 minutes after a pause stay on. It skips this when no Bluetooth audio device is connected. Specter shows briefly as the Now Playing app, and macOS may show its volume pop-up then.
- Right-click the icon to pause or resume instantly.
- Full-color icon while running, grey while paused:
  <img src="docs/images/menubar-running.png" height="28" alt="Running icon"> running, <img src="docs/images/menubar-paused.png" height="28" alt="Paused icon"> paused
- Three icon styles under **Menu Bar Icon** in the menu: **GhostDragon** (above), **Ember** <img src="docs/images/menubar-black.png" height="28" alt="Black icon"> and **Snow** <img src="docs/images/menubar-white.png" height="28" alt="White icon">, which matches the rest of your menu bar (black in a light menu bar).
- Updates itself automatically ([Sparkle](https://sparkle-project.org)).
- VoiceOver reads the icon as "Specter, running" or "Specter, paused", and animations respect Reduce Motion.

## Requirements

- macOS 13 Ventura or later
- A Mac with Apple silicon (M1 or newer)

## Install

1. Download `Specter_v<version>.zip` from the [latest release](../../releases/latest).
2. Unzip it and drag `Specter_v<version>.app` to your Applications folder.
3. Open it. From 01.04.12 Specter is signed with an Apple Developer ID and notarized by Apple, so macOS opens it without a warning.
4. The Specter icon appears in your menu bar and it starts running right away.

To start Specter when you log in, choose **Start at Login** in its menu.

## Use

- **Click** the icon for the menu: current state, Pause/Start, the interval, Menu Bar Icon, Start at Login, About, Check for Updates and Quit.
- **Right-click** the icon to pause or resume right away.
- **Menu Bar Icon** picks the icon style: GhostDragon, Ember or Snow. Your choice is saved.
- **Start at Login** makes Specter start when you log in (it also shows in System Settings > General > Login Items).
- **Check for Updates…** looks for a newer version now. Specter also checks once a day by itself, downloads updates in the background, then installs them and reopens. While paused, it waits until you resume.

<p align="center">
  <img src="docs/images/about.png" width="560" alt="About Specter window">
</p>

## Privacy

Specter collects nothing and sends nothing about you. The only network traffic is the update check, which downloads `appcast.xml` from this repository's GitHub releases. Each play is written to the macOS system log on your Mac only; to watch it (or use `log show --last 12h` in place of `log stream` for the past hours):

```bash
log stream --predicate 'subsystem == "works.wolfbyte.Specter"'
```

## Project layout

- `Sources/Specter/main.swift`: menu bar item, timer, playback, updates
- `Sources/Specter/BluetoothOutput.swift`: checks for a connected Bluetooth audio device
- `Sources/Specter/About.swift`: About window
- `Sources/KeepAlive/`: the timing rules, tested by `swift test` (`Tests/KeepAliveTests/`)
- `Resources/`: the keep-alive tone MP3, app icon, logo and About-card artwork, and the Chakra Petch / Oxanium fonts
- `Design/`: the full-size logo and color palette
- `docs/images/`: screenshots for this README

## Releasing an update (maintainers)

1. Raise `VERSION` and `BUILD` in `build.sh` and run it.
2. Create the GitHub release `v<version>` and upload the zip and `appcast.xml` from `Specter v<version>/`.

The app reads `releases/latest/download/appcast.xml`, so the newest release is always the update feed. Signing the feed needs the Sparkle private key. It's stored only in locked form (`Signing/sparkle-key.locked`, never in Keychain) and `build.sh` unlocks it with `scripts/sparkle-key.py`, which asks the Bitwarden SSH agent to sign with the "Specter Sparkle" key. So Bitwarden must be unlocked with its SSH agent turned on; nothing is copied or typed. Without the Specter Sparkle key, updates can't be published. `scripts/version-signature.py` then signs each download's version number with the same key and adds it to the feed as `wolfbyte:versionSignature`.

Developer ID signing needs the "Developer ID Application" certificate in the login Keychain, and notarization needs the notarytool profile `Specter-notary` (saved once with `xcrun notarytool store-credentials Specter-notary --apple-id <Apple ID> --team-id <Team ID>` and an app-specific password). Without the certificate, `build.sh` signs ad hoc and skips notarization.

## License

The code and the keep-alive tone file are under the MIT License (see [LICENSE](LICENSE)). The Specter<sup>™</sup> and WolfByte.Works<sup>™</sup> names, logos and artwork (the app icon, `Resources/Logo.png`, `Resources/MenuBarIcon.png`, `Resources/Branding/*.png` and `Design/`) are not covered by it. The fonts are under the SIL Open Font License (see `Resources/Branding/Fonts`), and Sparkle is under its own MIT license, which ships inside the app (`Contents/Resources/Licenses/Sparkle-LICENSE.txt`).

## Changelog

### 01.04.26 (build 28)
- The update feed now carries a signed version number, so an older build can't be passed off as a newer one. The app itself works as before.

### 01.04.24 (build 27)
- Updates install by themselves: Specter reopens once an update is downloaded, instead of waiting until you quit it.
- The 10-minute interval is now 8 minutes, and starting, resuming or changing the interval always tells the speaker "playing". Before, the wait between those could reach almost 15 minutes, long enough for some speakers to shut off. If you had 10 chosen, Specter now uses 8.
- No more volume pop-up when no Bluetooth audio device is connected.
- The system log keeps Specter's entries, and each says whether the speaker was told "playing".

### 01.04.22 (build 26)
- The macOS volume pop-up showed with every tone, even while music played. The tone still plays every interval, but Specter now tells the speaker "playing" at most every 5 minutes, so at the 1-minute interval the pop-up shows 12 times an hour instead of 60.
- The 15-minute interval is gone: it was longer than the 10 minutes some speakers wait after "paused" before shutting off. If you had it chosen, Specter now uses 10 minutes.

### 01.04.20 (build 25)
- Housekeeping, same behavior: right-click and the menu's Pause/Start share one action, and the build script says plainly when it couldn't sign the update feed.

### 01.04.18 (build 24)
- Tidier code, same behavior. Starting, resuming or changing the interval right after a tone can no longer end that tone's "playing" status early. If the tone file can't be opened, the log now says why.

### 01.04.16 (build 23)

- Speakers such as the JBL BAR 1000 shut off 10 minutes after the Mac tells them "paused", even with the keep-alive tone playing. Specter now tells the speaker "playing" for a few seconds with each tone.

### 01.04.14 (build 22)
- Keeps the speaker awake when Specter opens before the speaker connects (for example at login). The tone now always plays on the current output device instead of the one that was active when Specter started.

### 01.04.12 (build 21)
- Signed with Developer ID and notarized by Apple, so macOS opens Specter without the "unidentified developer" warning.

### 01.04.10 (build 20)
- The menu bar tooltip no longer pops up away from the menu bar over other apps. It now always reads "Specter"; whether it is running or paused is shown in the menu and by the icon.

### 01.04.08 (build 19)
- Keeps soundbars awake: the silence file is now a quiet 25 Hz tone you can't hear. Soundbars such as the JBL BAR 1000 ignored pure silence and went to standby after about 10 minutes.

### 01.04.06 (build 18)
- Start at Login option in the menu.

### 01.04.04 (build 17)
- First public release.
