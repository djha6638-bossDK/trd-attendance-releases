class FirestorePaths {
  FirestorePaths._();

  static const String staff = 'staff';
  static const String attendance = 'attendance';

  /// One document per employee id. The document id is the upper-case
  /// employee id, so two accounts can never claim the same id.
  static const String employeeIds = 'empIds';

  /// One attendance document per staff member per day.
  static String attendanceId(String dateKey, String uid) => '${dateKey}_$uid';
}
