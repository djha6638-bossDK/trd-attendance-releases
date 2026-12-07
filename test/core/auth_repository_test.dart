import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/data/repositories/auth_repository.dart';

void main() {
  group('AuthRepository employee id mapping', () {
    test('maps an employee id to the internal login email', () {
      expect(
        AuthRepository.emailForEmpId(' kir001 '),
        'kir001@staff.kir.example',
      );
      expect(
        AuthRepository.emailForEmpId('KIR-001'),
        'kir-001@staff.kir.example',
      );
    });

    test('rejects an empty employee id', () {
      expect(
        () => AuthRepository.emailForEmpId('   '),
        throwsA(isA<AuthException>()),
      );
    });
  });
}
