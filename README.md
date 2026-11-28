# MacRemote

Control your Mac from your iPhone like a remote: volume, mute, play/pause, brightness,
sleep, lock, display off, restart, shut down, plus a live status panel (battery, CPU, memory, uptime).

Two apps live in one Xcode project:

| Target | Runs on | What it does |
| --- | --- | --- |
| `MacRemote` | iPhone (iOS 17+) | The remote |
| `MacRemoteHelper` | Mac (macOS 14+) | Menu bar app that receives commands |

The iPhone finds the Mac automatically on the same Wi-Fi (Bonjour). For use outside the home,
install [Tailscale](https://tailscale.com) on both devices — the Mac reports its Tailscale address
when you pair, and the iPhone falls back to it when the Mac isn't on the local network.

## Setup

### 1. Mac side
```bash
scripts/install-mac.sh
```
This builds the helper, copies it to `/Applications` and opens it. A remote icon appears in the
menu bar. Allow **Accessibility** when asked (needed for play/pause only).
Turn on **Open at login** in the menu so it is always running.

### 2. iPhone side
1. Open `MacRemote.xcodeproj` in Xcode.
2. Select the **MacRemote** target → *Signing & Capabilities* → choose your Team (a free Apple ID works).
3. Plug in the iPhone, pick it as the run destination, press **Run**.
4. First run only: on the iPhone, *Settings → General → VPN & Device Management* → trust your developer certificate.
5. Open the app, tap your Mac, type the 6-digit PIN shown in the Mac's menu bar.

> With a free Apple ID, apps installed from Xcode expire after 7 days — just press Run again.

## Language
English and Turkish. The app follows the phone's language; you can also pick one per app in
*iOS Settings → MacRemote → Language*.

## Security
- Pairing uses a one-time 6-digit PIN; after 5 wrong tries the Mac makes a new PIN.
- Each paired iPhone gets its own 256-bit token (iPhone Keychain).
- Every session is authenticated with HMAC-SHA256 and all traffic is encrypted with AES-GCM
  using a fresh per-session key. Remove a device from the Mac's menu to revoke it.

## Check that everything builds
```bash
scripts/check-build.sh   # builds both targets without signing, logs in build/
```

## Project layout
```
Shared/   protocol, crypto, framing (both targets)
iOS/      iPhone app (SwiftUI)
Mac/      menu bar helper (SwiftUI + AppKit)
Config/   Info.plist extras (Bonjour, permissions)
tools/    scripts that generated the project, icons and string catalogs
```

## License
MIT
