class FirestorePaths {
  FirestorePaths._();

  static const String staff = 'staff';
  static const String attendance = 'attendance';
  static const String appSettings = 'appSettings';
  static const String mainSettingsDoc = 'main';
  static const String attendanceRequests = 'attendanceRequests';
  static const String staffDirectory = 'staffDirectory';

  /// One document per employee id. The document id is the upper-case
  /// employee id, so two accounts can never claim the same id.
  static const String employeeIds = 'empIds';

  /// One attendance document per staff member per day.
  static String attendanceId(String dateKey, String uid) => '${dateKey}_$uid';

  /// One attendance-request document per staff member per date.
  static String attendanceRequestId(String dateKey, String uid) =>
      '${dateKey}_$uid';
}
