class AppConstants {
  AppConstants._();

  static const String appName = 'TRD Attendance';
  static const String appVersion = '0.5.0';
  static const String appTagline = 'Staff attendance, simplified.';

  /// Shown in the app-info dialog and the home drawer footer.
  static const String developerName = 'DHIRAJ KR. JHA';
  static const String developerEmail = 'djha6638@gmail.com';

  /// Internal email domain used to turn an employee id into a Firebase Auth
  /// email. The domain is intentionally non-deliverable: staff log in with
  /// their employee id + password, not with an inbox.
  static const String loginEmailDomain = 'staff.kir.example';

  /// In-app updates are distributed as GitHub Releases (APK assets) from
  /// this public repository. The update check reads the latest release from
  /// the unauthenticated GitHub API — no token is needed or shipped.
  static const String githubRepoOwner = 'djha6638-bossDK';
  static const String githubRepoName = 'trd-attendance-releases';
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/djha6638-bossDK/trd-attendance-releases/releases/latest';

  static const String defaultCountryCode = '+91';

  /// Employee IDs that receive the admin role at signup (test admin access).
  /// Mirrored in firestore.rules — keep both places in sync. Remove entries
  /// here (and in rules, then redeploy rules) before wider distribution.
  static const Set<String> adminEmpIds = {'123'};

  static bool isAdminEmpId(String empId) =>
      adminEmpIds.contains(empId.trim().toUpperCase());
}
