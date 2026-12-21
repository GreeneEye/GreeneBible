# Greene Bible — Privacy & App Store Prep Notes

*Last updated for v1.0.0.*

## Data collected by this app: NONE

Greene Bible is intentionally **offline-first**:

- **Scripture text** ships inside the app bundle (KJV) and downloads from our
  own GitHub releases; no account, no sign-in, no server of ours.
- **Analytics:** none. No SDKs are linked. No crash reporting SDK is linked.
- **Network usage:** only two outbound calls, both initiated by user action:
  1. GitHub Releases API + asset downloads when a user taps "Get" on a translation.
  2. Nothing else — Verse of the Day, search, plans, and read-aloud are all local.
- **Notifications:** local (UNCalendarNotificationTrigger) only; no push service.
- **Tracking:** none. No ATT prompt is needed because there is no tracking.

### App Store Connect privacy labels to declare
- Data Not Collected (no data linked to the user, not collected at all).
- Purpose strings: none required.

## Release checklist for v1.x device builds
- [x] Signing: personal team wired in `project.yml` (Xcode auto-manages profiles).
- [x] Version: `MARKETING_VERSION` set per phase; bump before each TestFlight build.
- [ ] First physical-device pass on the iPhone 16 Pro Max (touch, VoiceOver, Dynamic Type).
- [ ] Screenshots for App Store listing (if distributing beyond TestFlight).
- [ ] Privacy policy URL if/when any data is ever added.

## License notes for bundled content
- All six translations are public domain (pre-1900 works + eBible.org public-domain releases).
- Strong's lexicon JSON adapted from kjvstudy.org, **ISC license** — attribution string
  ships inside the app (`StrongLexiconService.attribution`, shown on lexicon detail screens).