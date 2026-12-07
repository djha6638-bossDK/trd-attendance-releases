import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/data/models/staff_directory_entry.dart';

void main() {
  test('parses admin and staff roles from directory data', () {
    final admin = StaffDirectoryEntry.fromMap({
      'name': 'Ashish Kumar',
      'designation': 'SSE/IC/TRD/KIR',
      'workingUnder': 'Sr.DEE/TRD/KIR',
      'gradePayLevel': '8',
      'role': 'admin',
    }, empId: '12129800326');

    expect(admin.isAdmin, isTrue);
    expect(admin.role, 'admin');
    expect(admin.name, 'Ashish Kumar');
    expect(admin.workingUnder, 'Sr.DEE/TRD/KIR');
    expect(admin.gradePayLevel, '8');
  });

  test('unknown or missing roles default to staff', () {
    expect(StaffDirectoryEntry.fromMap({'name': 'X'}).role, 'staff');
    expect(StaffDirectoryEntry.fromMap({'role': 'owner'}).isAdmin, isFalse);
  });

  test('emp id normalization trims and uppercases', () {
    expect(StaffDirectoryEntry.normalizeEmpId(' 504nps03792 '), '504NPS03792');
    expect(StaffDirectoryEntry.normalizeEmpId('1234'), '1234');
  });
}
