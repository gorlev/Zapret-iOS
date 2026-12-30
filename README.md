<div align="center">

<img src="docs/images/icon.png" width="112" height="112" alt="Zapret for iOS icon">

# Zapret for iOS

**Open the sites your network blocks, with one switch.**<br>
A native iPhone and iPad app for [zapret](https://github.com/bol-van/zapret)'s DPI bypass. No server, no account.

[![Latest release](https://img.shields.io/github/v/release/gorlev/Zapret-iOS?color=0B7285&label=release)](https://github.com/gorlev/Zapret-iOS/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/gorlev/Zapret-iOS/total?color=0B7285)](https://github.com/gorlev/Zapret-iOS/releases)
[![iOS 26+](https://img.shields.io/badge/iOS-26%2B-000000?logo=apple&logoColor=white)](#install)
[![License: MIT](https://img.shields.io/badge/License-MIT-0B7285)](LICENSE)

[Website](https://gorlev.github.io/zapret-apple/) · [Install](#install) · [Getting started](#getting-started) · [Privacy](#privacy) · [Limitations](#limitations) · [Changelog](CHANGELOG.md) · [ZapretMac](https://github.com/gorlev/ZapretMac)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/hero-dark.webp">
  <img src="docs/images/hero-light.webp" alt="Zapret on iPad with the strategy cards, and on iPhone with the bypass on" width="820">
</picture>

</div>

## What it does

Some networks block websites with deep packet inspection (DPI): a filter reads the site's name in the first packets of a connection and cuts it off. zapret's `tpws` reshapes those packets so the filter finds no name, while the website sees a normal connection.

<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/how-dark.svg">
  <img src="docs/images/how-light.svg" alt="Without Zapret, the filter reads the site's name and cuts the connection. With Zapret, the name passes the filter in two pieces and the site gets all of it." width="720">
</picture>
</div>

Zapret for iOS runs `tpws` inside a **local VPN** on your device, so it works in every app. No VPN server is involved: traffic leaves through your own network.

## Features

- **One switch**, also in Control Center, on a Home Screen or Lock Screen widget, and through Siri, Shortcuts, and the Action button.
- **Ten built-in strategies** in plain words, or your own, built from `tpws` options in a form that checks them.
- **Find a Strategy** says what kind of block you have, tests every strategy on your sites, and ranks what works.
- **All sites or your own list**, with domains, IP ranges, subscriptions to community lists, and exceptions that are never touched.
- **Encrypted DNS** through Cloudflare or Google, so DNS blocks do not apply either.
- **Calls and games keep working:** their UDP traffic goes directly to the network.
- **Fits your networks:** another strategy on mobile data, and Wi-Fi networks where the bypass stays off.
- **iPhone and iPad:** light and dark, the largest text sizes, VoiceOver, and [eight languages](#languages).

<details>
<summary><b>All features</b></summary>

**Turn it on**
- **One switch** on the Overview page, in **Control Center**, on a **Home Screen or Lock Screen widget**, or from **Siri, Shortcuts, and the Action button**. Shortcuts can also choose the strategy and ask whether the bypass is on.
- **Every app** goes through the bypass, over IPv4 and IPv6, with no proxy settings.
- **Calls and games keep working:** their UDP traffic goes directly to the network. You can turn that off.
- **Encrypted DNS** uses DNS over HTTPS while the bypass is on.
- **Keep the bypass on:** iOS turns it back on by itself after a dropped connection or a network change. Name the Wi-Fi networks where it should stay off, such as the one at work.
- **Share with your network:** a computer, tablet, or TV on the same Wi-Fi can use the bypass through a SOCKS5 address, with a QR code to scan.

**Choose a strategy**
- **Ten built-in strategies** taken from zapret, each explained in plain words, from a simple split to TLS records, disorder, out-of-band bytes, and HTTP header tricks.
- **Your own strategies** built from `tpws` options in a form: split positions, TLS records, disorder, OOB, ports, protocols, and where changes start and stop. Every option is checked against `tpws`'s own rules before you save. Copy and paste flags between devices.
- **Find a Strategy** opens one or more blocked sites with every strategy and ranks what works, fastest first.
  - The *Thorough* scan runs the same `tpws` matrix as zapret's `blockcheck.sh`, testing TLS 1.3 and TLS 1.2 separately and repeating each try if you ask.
  - Before testing, it says what kind of block it found: a DNS block, an IP block, or a filter on the site name.
  - The screen stays on during a scan. If you leave the app, the scan ends and your own strategy comes back.
- **Another strategy on mobile data**, for a mobile provider that filters differently from your home network.
- **Know when it stops working:** if you turn it on, Zapret opens one or two of your sites in the background and sends a notification when your strategy no longer opens them. One tap leads to *Find a Strategy*.

**Pick the sites**
- **All sites or My list.** *Never Touch* keeps banks, or sites a strategy breaks, out of the bypass.
- **Domains and IP ranges** side by side. Paste many at once, import text files, and undo any change.
- **Subscriptions** to zapret-style host lists and IP lists by URL (gzip too), refreshed daily. Well-known community lists are one tap away.
- **Add blocked sites automatically:** `tpws` adds a site to its own list after a few failed connections. You can review the list, move entries, or clear it.

**See what happens**
- **Check a site** opens an address through the bypass and shows whether it loads, answers with an error of its own, or is blocked.
- **Live log** of `tpws` output and of the tunnel itself, filterable by site or errors, with the exact command to copy.
- **Statistics:** how long the bypass has been running, connections, sites seen, and how much was downloaded and uploaded.
- **Problem report:** if it does not work for you, *Settings → Help* makes a text with your settings and the last log lines to copy or share. Site names, IP addresses, and Wi-Fi names are taken out first.

**Keep your setup**
- **Backup:** export settings, strategies, sites, and subscriptions to one file and import it on another device. The same file works in ZapretMac.
- **Update notice:** a line on the Overview page says when a new release is out. You can turn it off.

**A real iOS app**
- A short introduction on the first start explains the bypass and iOS's VPN question.
- SwiftUI on iOS 26: tabs on iPhone, a sidebar on iPad, Liquid Glass, haptics, and swipe actions.
- Light and dark mode, an accent color you choose, large text sizes, and VoiceOver.
- No account, no server, no telemetry.

</details>

<table>
  <tr>
    <td width="33%"><img src="docs/images/finder.webp" alt="Find a Strategy: the kind of block and a ranked list of working strategies"></td>
    <td width="33%"><img src="docs/images/sites.webp" alt="Sites: a personal list and the automatic list switch"></td>
    <td width="33%"><img src="docs/images/settings.webp" alt="Settings: accent color and start options"></td>
  </tr>
  <tr>
    <td align="center"><sub><b>Find a Strategy</b></sub></td>
    <td align="center"><sub><b>Sites</b></sub></td>
    <td align="center"><sub><b>Settings</b></sub></td>
  </tr>
</table>

## Install

You need **iOS 26** or later and a **paid Apple Developer Program membership**. Zapret is not on the App Store, and a free Apple ID will not work: Apple does not let one sign the VPN extension the bypass runs in.

### Option 1: Sideload the IPA

1. Download the IPA from the [latest release](https://github.com/gorlev/Zapret-iOS/releases/latest). It is signed *ad hoc*, without a certificate, so you sign it with your own.
2. Sign and install it with **your paid developer certificate**, using one of these:
   - **[Preen](https://github.com/gorlev/Preen)**, a Mac app by the same author. Import your certificate and profile under *Signing*. Signing in with an Apple ID is not enough here, because it does not turn on Network Extensions.
   - [Feather](https://github.com/khcrysalis/Feather), [Sideloadly](https://sideloadly.io), or [AltStore](https://altstore.io).
3. Keep these capabilities for the app and both extensions (`ZapretTunnel` and `ZapretWidgets`):
   - **Network Extensions → Packet Tunnel**
   - **App Groups**, with any group name
   - **Access Wi-Fi Information**, for the app only. It is optional and lets Settings offer the Wi-Fi you are on.

If the switch does not start, look at **Log → Tunnel**: a missing capability shows up there. Shared "wildcard" certificates usually lack them.

### Option 2: Build from source

You need a Mac with **Xcode 26** or later, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`), and your developer account added in Xcode. Connect your iPhone or iPad with a cable, turn on **Developer Mode**, then:

```bash
git clone https://github.com/gorlev/Zapret-iOS.git
cd Zapret-iOS
ZAPRET_BUNDLE_ID=com.yourname.zapret tools/build-ipa.sh --install
```

The script builds the engines, signs the app with your team, and installs it. `ZAPRET_BUNDLE_ID` must be one your account can register; `TEAM_ID=…` picks the team when you have more than one. The provisioning profile lasts a year: run the command again to renew it.

## Getting started

1. **Turn it on.** Tap the round switch. The first time, iOS asks to **add a VPN configuration**: allow it. A VPN icon appears in the status bar.
2. **Check a blocked site.** Type its address under *Check a site*. If it still does not open, use **Find a Strategy** (at the top of the Strategies page) and tap **Use** next to a strategy that works.
3. **Make it quick.** Add the **Zapret** control to Control Center, or the widget to your Home Screen.

To touch only some sites, switch *Sites* to **My list** and add them on the Sites page.

## Privacy

- **Everything stays on your device.** There are no analytics, no account, and no server. iOS shows a VPN because that is the only way to reach every app's traffic.
- **The app itself connects only for** list downloads you add, the sites you test (with a DNS lookup of them), encrypted DNS to the provider you pick, and a daily check for a new release on GitHub, which you can turn off. If you turn on *Tell me when my strategy stops working*, it also opens one or two of your sites about every 30 minutes and after a network change, and `iana.org` when one of them fails.
- **The name of the Wi-Fi you are on** is read only while Settings is open, and kept only if you add it to the list without the bypass.
- **A problem report** goes nowhere by itself. Site names, IP addresses, and Wi-Fi names are replaced before you see it.
- **Built from source.** The repository contains no prebuilt binaries.

## Limitations

- **UDP is not bypassed.** zapret's UDP engine, `nfqws`, cannot run on iOS. A network that blocks calls or games still does. QUIC is refused, and apps fall back to TCP.
- **IP blocks** cannot be bypassed by `tpws`. *Find a Strategy* tells you when that is the problem.
- **Strategies depend on your network.** What works on one provider may not work on another.
- **One VPN at a time.** Turning on another VPN turns Zapret off.
- **Memory.** iOS gives a VPN extension about 50 MB, so the app warns when your lists hold more than about 250,000 entries.
- **Shortcuts and Control Center** need the bypass to have been turned on once in the app.
- **On mobile data**, the strategy changes by itself only with *Keep the bypass on*. Without it, it changes the next time you open the app.

## Development

<details>
<summary><b>How it works</b></summary>

```
                ┌─────────────────── ZapretTunnel (Network Extension) ───────────────────┐
  Any app ──►   │  utun  ──►  hev-socks5-tunnel  ──►  tpws (SOCKS5, 127.0.0.1)  ──►     │ ──►  Internet
                │             (IP packets → TCP)       (zapret: reshaped first packets)  │
                └─────────────────────────────────────────────────────────────────────────┘
```

- **The app** (`App/`) is the interface. Before each start it writes the strategy and the site list files into a shared App Group container, then starts the VPN through `NETunnelProviderManager`.
- **The tunnel** (`Tunnel/`) is an `NEPacketTunnelProvider`. It runs `tpws` on a thread as a SOCKS5 proxy on `127.0.0.1`, finds the tunnel's `utun` file descriptor, and runs [hev-socks5-tunnel](https://github.com/heiher/hev-socks5-tunnel), which turns the tunnel's IP packets back into TCP connections and hands them to `tpws`. UDP goes from there straight to the network, except QUIC and plain DNS, which are refused. The extension's own sockets skip the tunnel, so `tpws`'s connections go straight to the network.
- **DNS** is DNS over HTTPS, set in the tunnel's network settings. Lookups are TCP, so they go through `tpws` like everything else.
- **`tpws` starts once per extension process**, so changing the strategy or the lists restarts the tunnel (about two seconds). *Find a Strategy* uses the same restart for every try.
- **The widget and Control Center control** (`Widgets/`) and the **App Intents** (`Intents/`) start and stop the same VPN configuration without opening the app.

</details>

<details>
<summary><b>Code and checks</b></summary>

```
App/            the app (SwiftUI): introduction, pages, Find a Strategy, site lists, settings
Tunnel/         the Packet Tunnel extension: starts tpws and hev-socks5-tunnel
Widgets/        the Home Screen / Lock Screen widget and the Control Center control
Intents/        App Intents for Siri, Shortcuts, and the Action button
Shared/         code in every target: presets, strategies, tunnel settings, list files
Native/         the iOS glue for the C engines (headers, a wordexp shim)
Localization/   translations, one JSON file per language
Icon/           the app icon (Icon Composer) and accent color
Vendor/         zapret's sources (tpws) and hev-socks5-tunnel
tools/          build scripts, localization tools, logic checks
project.yml     the XcodeGen spec; the Xcode project is generated, never committed
```

| Check | Command |
|---|---|
| Simulator build | `xcodegen generate && xcodebuild -project ZapretiOS.xcodeproj -scheme ZapretiOS -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath build/DD CODE_SIGNING_ALLOWED=NO build` |
| All logic checks | `tools/check.sh` |
| Find a Strategy logic only | `tools/check-finder.sh` |
| What a problem report leaves out | `tools/check-report.sh` |
| Translations | `python3 tools/l10n.py check` |
| Signed IPA for your iPhone | `tools/build-ipa.sh` |
| Ad hoc IPA for a release (checked for personal paths) | `tools/build-sideload-ipa.sh` |

Debug builds have sample states for screenshots: launch with `ZAPRET_DEMO=on` for a running bypass, `ZAPRET_WATCH_SAMPLE=stopped` for the warning that a strategy stopped working, `ZAPRET_WELCOME=0|1|2` for the introduction's pages, or `ZAPRET_FINDER_SAMPLE=start|progress|verdict` for Find a Strategy.

Every push to `main` and every pull request runs the logic checks, the translation check, and a simulator build on GitHub Actions.

</details>

## Languages

English, Türkçe, Deutsch, Español, Italiano, Français, Português (Brasil), and Русский. To improve a translation, see [Localization/BRIEF.md](Localization/BRIEF.md) for the tone and terms.

## Contributing

Bug reports, strategy reports, translations, and code are welcome: read [CONTRIBUTING.md](CONTRIBUTING.md), ask in [Discussions](https://github.com/gorlev/Zapret-iOS/discussions), or open an [issue](https://github.com/gorlev/Zapret-iOS/issues/new/choose). Report security problems [privately](SECURITY.md).

## Credits and license

The bypass itself is the work of **[zapret](https://github.com/bol-van/zapret)** by bol-van. Packets reach it through **[hev-socks5-tunnel](https://github.com/heiher/hev-socks5-tunnel)** by heiher. This app is not affiliated with either project. Its strategies, list logic, and translations come from its Mac sibling, **[ZapretMac](https://github.com/gorlev/ZapretMac)**.

Released under the [MIT License](LICENSE). The vendored [zapret](Vendor/zapret/LICENSE.txt) and [hev-socks5-tunnel](Vendor/hev-socks5-tunnel/LICENSE) are MIT-licensed too. You are responsible for following the laws that apply where you use it.
