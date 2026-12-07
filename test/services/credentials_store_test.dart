import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/services/credentials_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('save and load round-trips credentials', () async {
    final store = CredentialsStore();

    await store.save(empId: ' KIR777 ', password: 'secret9');
    final loaded = await store.load();

    expect(loaded?.empId, 'KIR777');
    expect(loaded?.password, 'secret9');
  });

  test('load returns null when nothing is saved', () async {
    final store = CredentialsStore();

    expect(await store.load(), isNull);
  });

  test('clearPassword keeps the employee id but drops the password', () async {
    final store = CredentialsStore();

    await store.save(empId: 'KIR777', password: 'secret9');
    await store.clearPassword();

    final loaded = await store.load();
    expect(loaded?.empId, 'KIR777');
    expect(loaded?.password, isEmpty);
  });

  test('auto login attempt can be claimed only once per launch', () {
    final store = CredentialsStore();

    expect(store.claimAutoLoginAttempt(), isTrue);
    expect(store.claimAutoLoginAttempt(), isFalse);
  });
}
