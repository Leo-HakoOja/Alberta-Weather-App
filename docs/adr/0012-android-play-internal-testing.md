# Android ships through Google Play internal testing, built by Codemagic

> **Status:** Decided 2026-12-19, not yet built. Operator approved the one-time
> US$25 Play Console fee (decision record:
> [decision-01](../decisions/decision-01-play-console-fee.md)).

## What the operator asked for

His father is on Android and has been left out of testing. He should install
and get updates as easily as the iPhone testers do through TestFlight. Android
also becomes a habit, because the next app (the F-150 EEC sniffer companion)
runs on an Android phone.

## Options

Costs at about 1.437 CAD per USD (mid-market, 2026-12-13).

1. **Google Play internal testing.** US$25 once (about CA$37 with card
   exchange). The tester opens one opt-in link, installs from the Play Store,
   and Play updates the app on its own. Only listed testers can get it. Same
   listing and signing key as the eventual Play launch.
2. **Firebase App Distribution.** Free, but needs a Firebase (Google Cloud)
   project. The tester turns on "install unknown apps" and taps install on
   every build.
3. **GitHub Releases APK plus Obtainium.** Free. The tester sideloads
   Obtainium, a third-party app; updates are mostly in the background on
   Android 12 and later, not guaranteed. The APK is public to anyone.

## Decision

Option 1. A new Codemagic workflow builds a signed app bundle and uploads it
to the Play internal testing track, beside `ios-testflight`.

- Application id `ca.hakooja.albertaweather`, the iOS bundle id.
- Release builds are signed with an upload key (PKCS12, made with openssl, no
  JDK needed; `CN=Alberta Weather upload`, valid to 2056, SHA-256
  `60:73:89:E9:6F:51:C2:78:A3:97:A5:54:86:A0:A3:B2:6A:89:FB:57:98:77:9F:55:AB:FA:BA:DF:03:4B:98:CB`;
  kept in `~/.config/android-upload/` and as Codemagic keystore
  `albertaweather_upload`); Play App Signing holds the
  app signing key, so a lost upload key can be reset through Play support.
- The workflow runs on `mac_mini_m2`. From 2026-12-16 Codemagic's free plan is
  250 M2 minutes a month, shared with iOS (about 4 to 5 minutes a build), and
  Linux has none. Codemagic says 250 free Linux minutes arrive early in 2027:
  move this workflow to `linux_x2` then, and iOS keeps the M2 minutes.
- Proven by a manual build on a branch first, then triggered on push to
  `main` alongside iOS.

## Why

The free options are not equal in quality: the tester taps through every
update and changes a security setting. Google's developer verification goes
worldwide from January 2027, after which sideloaded apps from unverified
developers need a special mode in developer options, so the free routes would
need a verified developer identity anyway. The fee also buys the Play launch.

## Consequences

- Every push to `main` spends build minutes on both platforms: about 10 to 12
  M2 minutes, so about 20 pushes a month fit until Android moves to Linux.
- A new personal Play account needs a closed test with 12 testers for 14 days
  before production. Internal testing has no such gate; this is a launch-day
  item, not a tester item.
- Play shows the developer name on a public listing only once the app goes to
  production; internal testing is not public.
- The EEC sniffer app, used on the operator's own phone, can install over adb
  and needs none of this until it has other users.
