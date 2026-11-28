# Synco for Mac

A menu-bar app that lets Synco on your phone control this Mac. It also serves the iPhone / iPad web app.

← [Synco overview and all downloads](https://github.com/AKmahim/synco) · [Android](https://github.com/AKmahim/synco-android) · [Mac](https://github.com/AKmahim/synco-mac) · [Windows](https://github.com/AKmahim/synco-windows)

- [Install](#install)
- [Permissions](#permissions)
- [Preferences](#preferences)
- [iPhone & iPad](#iphone--ipad)
- [Troubleshooting](#troubleshooting)
- [Build from source](#build-from-source)
- [Project structure](#project-structure)

## Install

**Requires** macOS 14 Sonoma or newer, on Apple Silicon or Intel.

1. Download `Synco-<version>-macOS.dmg` from the [latest release](https://github.com/AKmahim/synco-mac/releases/latest). All platforms: [Synco releases](https://github.com/AKmahim/synco/releases/latest).
2. Open the DMG and drag **Synco** into **Applications**.
3. Open Synco from Applications. Synco isn't notarized by Apple, so the first time macOS blocks it:
   - Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the Synco message.
   - Confirm with **Open**. You only need to do this once.

Synco then shows its Preferences window and an icon in the menu bar. Closing the window keeps Synco running. Use the menu-bar icon to reopen Preferences or quit.

## Permissions

macOS asks for these the first time. You can change them later in **System Settings → Privacy & Security**:

| Permission | Why | Required? |
|---|---|---|
| **Accessibility** | Move the pointer, click and type | Yes. Without it, input from the phone is ignored and the phone shows a warning. |
| **Local Network** | Let phones find the Mac automatically (Bonjour) | Recommended. Phones can still connect by IP or QR code without it. |
| **Bluetooth** | Connect Android phones over Bluetooth | Only for Bluetooth |
| **Automation → System Events** | Restart, shut down or log out from the phone | Asked the first time you use those actions |

> If you rebuild Synco from source, macOS treats each build as a new app. Turn **Synco** off and on again under **Accessibility** (or remove it with **−** and add it back).

## Preferences

| Setting | What it does |
|---|---|
| **Name & IP · Show QR Code** | QR code for the Android app (**+ → Scan QR Code**). It connects without typing the IP or code. |
| **iPhone & iPad · iPhone QR** | QR code that opens the [web app](#iphone--ipad) on an iPhone |
| Recent Device | The last phone that connected |
| Launch upon Startup | Start Synco automatically when you log in |
| Require Authentication | Phones must enter the 6-digit **Connection Code** (on by default) |
| New Code | Generates a new code. Phones that saved the old code must enter the new one. |
| Silent Mode | Stops advertising over Bonjour and Bluetooth. Phones that know the address can still connect. |
| Status | Wi-Fi, Bluetooth and web-app listeners, and connected devices |

## iPhone & iPad

Synco serves a web app, so iPhone and iPad need no App Store app:

1. Click **iPhone QR** in Preferences.
2. Scan it with the iPhone **Camera** and open the link in Safari.
3. Tap **Share → Add to Home Screen**.

The link looks like `http://My-MacBook-Air.local:47391/?code=123456`. It uses the Mac's Bonjour name (System Settings → General → Sharing → **Local hostname**), so it keeps working when the Mac's IP address changes. If you rename the local hostname, scan the QR code again.

The web app has the same trackpad gestures and panels as the Android app. Because it's a web page, it needs the same Wi-Fi network (no Bluetooth), can't vibrate, and copying from the Mac to the iPhone needs one extra tap on **Copy**.

## Troubleshooting

| Problem | Fix |
|---|---|
| Phone connects but the pointer doesn't move | Allow Synco under **Accessibility**. After an update or rebuild, toggle it off and on. |
| Mac doesn't appear on the phone | Same Wi-Fi network? Allow **Local Network** for Synco, or connect with the QR code or by IP. Guest Wi-Fi often blocks devices from seeing each other. |
| iPhone link stops loading | Some routers block Bonjour `.local` names. Use the IP address shown under the iPhone QR code instead. |
| "Synco can't be opened" | See [Install](#install): **Privacy & Security → Open Anyway**. |
| Restart / Shut Down does nothing | Allow Synco to control **System Events** under **Privacy & Security → Automation**. |

## Build from source

**Needs** macOS 14+ and the Xcode command-line tools (`xcode-select --install`). Full Xcode isn't required.

```bash
cd mac
./build.sh                    # → build/Synco.app (universal: Apple Silicon + Intel)
./build.sh --install --run    # copy to /Applications and launch
```

`build.sh` compiles with SwiftPM, assembles the `.app` bundle (Info.plist, icon, the `Web/` folder) and signs it ad-hoc. To share a build without Gatekeeper warnings, sign it with a Developer ID and notarize it.

The DMG for releases is made by [`scripts/make-release.sh`](https://github.com/AKmahim/synco/blob/main/scripts/make-release.sh) in the main Synco repo.

## Project structure

```
mac/
├── build.sh                 Build + bundle + sign
├── Package.swift            SwiftPM package (target "Synco")
├── Support/
│   ├── Info.plist           Bundle info and permission descriptions
│   └── make-icon.swift      Renders the app, web and Windows icons
├── Web/                     iPhone / iPad web app (source of truth; synco-windows embeds a copy)
│   ├── index.html · app.css · app.js · manifest.webmanifest · sw.js
│   └── icons/
└── Sources/Synco/
    ├── SyncoApp.swift       Menu-bar app, Preferences window
    ├── AppModel.swift       Settings, status, IP / Bonjour name, QR payloads
    ├── Server/              TCP, Bluetooth LE, HTTP + WebSocket servers, sessions, commands
    ├── Input/               CGEvent mouse / keyboard injection, key codes
    ├── System/              Apps, clipboard, power actions, active-window watcher
    └── UI/PreferencesView.swift
```
