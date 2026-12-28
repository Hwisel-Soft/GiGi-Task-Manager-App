# GiGi tests

Run all of them before every TestFlight upload, and don't upload unless the last line is `PASS`:

```bash
Tests/run.sh
```

| Suite | What it covers |
|---|---|
| logic | Task paths, reminders, sync between two pretend devices, streaks and stars, Siri actions, time zones, clock changes, data from the App Store version |
| purchases | Buying, refunds, Ask to Buy and failed payments, in Xcode's local test store |
| paths | Taps through adding, booking, the calendar, waiting, the "session ended" popup and closing the app, on a large iPhone |
| screens | Every screen on a small iPhone: dark mode, large text, Greek, Pro and free, and an accessibility scan |

Tests use private storage and a pretend iCloud (`GiGi/Store/Env.swift`), so they never touch real tasks.
The switches they use exist only in debug builds.

## Not covered: check on real devices

- Siri by voice, and the microphone buttons
- Sync between a real iPhone and Mac, and how soon the widget picks up a change made on the Mac
- Buying and restoring Pro through TestFlight, and Pro ending when a subscription runs out
- The Mac app's screens (its logic is the same code). To try them safely, build `GiGiMac` with
  `PRODUCT_BUNDLE_IDENTIFIER=com.johnnassar.GiGi.audit CODE_SIGNING_ALLOWED=NO` and launch it with `GIGI_UI_TEST=1`.
  Never run a test copy under the real ID: it would clear your real reminders.

`testFreeUntilBought` skips its last check once a simulator has used the free year.
Erase "GiGi Test Store" to run it again.
