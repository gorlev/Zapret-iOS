# Changelog

All notable changes to Zapret for iOS are recorded here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.1] - 2026-12-31

### Fixed

- Videos in Instagram, and other apps, no longer freeze on networks without IPv6. The tunnel offered IPv6 there, so apps could wait on dead connections instead of using IPv4.
- **Problem report:** Wi-Fi and site names are taken out in every spelling: with or without accents, and in capitals with the Turkish İ and I.

## [1.1.0] - 2026-12-30

### Added

- **Calls and games:** voice and video calls and online games can work while the bypass is on. Their UDP goes directly to the network, with a switch in Settings. QUIC stays off, so sites still go through the bypass.
- **Mobile data strategy:** use another strategy on mobile data than on Wi-Fi.
- **Wi-Fi networks without the bypass:** name networks on which the bypass stays off. Settings offers the one you are on.
- **Strategy watch:** a notification and a card on Overview when your strategy stops opening your sites.
- **Backup:** export settings, strategies, sites, and subscriptions to one file and import them again. ZapretMac's files work too.
- **Downloaded and uploaded** amounts on Overview.
- **Shortcuts and Siri:** choose a strategy, or ask whether the bypass is on.
- **Update notice:** a line on Overview when a new version is out. You can turn it off.
- **Introduction** on the first start, also in Settings → About, and a launch animation.
- **Problem report:** Settings → Help makes a text you can send to the developer when Zapret does not work for you. Site names, IP addresses, and Wi-Fi names are taken out, and nothing is sent by itself.
- **HTTP sites:** Check a site and Find a Strategy also work with plain `http://` addresses.

### Changed

- Find a Strategy is at the top of the Strategies page, and keeps the screen on while it tests.
- UDP that the bypass does not carry is refused at once, so apps fall back to TCP faster.
- Buttons and switches are easier to see in dark mode.
- iPad: the introduction sits in the middle of the screen, Sites keeps a readable width, Find a Strategy has more room, and texts name the device correctly. ⌘N makes a new strategy and ⌘, opens Settings.
- Every page works with the largest text sizes.
- VoiceOver says what is on, what works, and when the bypass changes. Swipe and menu actions are available to it too.
- Accent color names are translated.

### Fixed

- Find a Strategy no longer crashes when it shows its result in Turkish, or in other languages when exactly one strategy works.
- Control Center and Siri start your own strategy after a scan, not the last one tested.
- Leaving Zapret during a scan ends it cleanly and puts your strategy back.
- Scans and restarts no longer get in the way of Keep the bypass on.
- A redirect to a provider's block page no longer counts as an open site, and a site's own error is no longer shown as a block.
- Settings changed while the bypass is off also apply when it is started from Control Center or Siri.
- The log file stays small.

## [1.0.0] - 2026-11-26

The first release: one switch, ten built-in strategies and your own, Find a Strategy, site lists and subscriptions, encrypted DNS, a widget, a Control Center switch, Shortcuts, and eight languages.

[Unreleased]: https://github.com/gorlev/Zapret-iOS/compare/v1.1.1...HEAD
[1.1.1]: https://github.com/gorlev/Zapret-iOS/compare/v1.1.0...v1.1.1
[1.1.0]: https://github.com/gorlev/Zapret-iOS/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/gorlev/Zapret-iOS/releases/tag/v1.0.0
