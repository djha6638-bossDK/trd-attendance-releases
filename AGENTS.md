# Project instructions — TRD Attendance (Staff Attendance KIR)

## Release workflow (IMPORTANT)

- NEVER bump the app version, build a release APK, create a GitHub
  repository/release, or publish anything without the user's explicit
  approval in the current conversation.
- When the user approves a change for release, do ALL of these steps:
  1. Bump the version in BOTH places to the same `X.Y.Z`:
     - `pubspec.yaml` → `version: X.Y.Z+N` (increment build number `N`)
     - `lib/core/app_constants.dart` → `appVersion`
     The in-app updater compares `appVersion` against the GitHub release
     tag (`vX.Y.Z`), so the two MUST match.
  2. Run `flutter analyze` and `flutter test`; fix any issues first.
     Flutter CLI: `C:\flutter\bin\flutter.bat`
  3. Build: `flutter build apk --release`
  4. Copy the APK to `dist\TRD-Attendance-vX.Y.Z.apk` (`dist/` is best-effort;
     the release asset name matters).
  5. Publish a PUBLIC GitHub release in repo
     `djha6638-bossDK/trd-attendance-releases`:
     `gh release create vX.Y.Z dist\TRD-Attendance-vX.Y.Z.apk --title "TRD Attendance vX.Y.Z" --notes "<what changed, short>"`
     Installed apps poll `AppConstants.latestReleaseApiUrl` and download the
     APK asset named like `TRD-Attendance-vX.Y.Z.apk`.
  6. Verify with `gh release view vX.Y.Z`.
- Signing: release builds use the debug key for sideload distribution.
  Keep this unless the user explicitly asks for a proper keystore —
  changing signing keys breaks in-app updates for installed users.

## App facts

- In-app updates (see `lib/services/update_service.dart`): GitHub latest
  release → newer-than check → home-top update card → download with
  progress → Android installer via the `com.kir.staffattendance/updater`
  platform channel in `MainActivity.kt`. Dismissed versions are stored in
  the key-value store and never re-prompted.
- Attendance reminders are on-device local notifications (no server, no
  paid plan). Settings live in `ReminderService` (SharedPreferences via
  `KeyValueStore`, per user, defaults 9:30 AM + 11:30 AM IST). Days with an
  existing record (including future leave) and the weekly rest day are
  skipped.
- Weekly rest day: `Staff.restDay` is `monday`…`sunday` or `not_fixed`.
  That weekday auto-marks Rest when the app opens/resumes.
- Language of user-facing replies: Roman Hinglish (see global rules).
