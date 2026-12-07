import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/data/cache/cache_keys.dart';
import 'package:staff_attendance/data/cache/key_value_store.dart';
import 'package:staff_attendance/data/cache/local_cache.dart';
import 'package:staff_attendance/data/models/attendance_record.dart';
import 'package:staff_attendance/data/models/staff.dart';

void main() {
  late InMemoryKeyValueStore store;
  late LocalCache cache;

  setUp(() {
    store = InMemoryKeyValueStore();
    cache = LocalCache(store);
  });

  test('round-trips a staff profile with metadata', () async {
    const staff = Staff(
      uid: 'uid-1',
      empId: 'KIR001',
      name: 'Rahul Kumar',
      designation: 'Technician',
      phone: '+919000000001',
      role: 'staff',
      active: true,
      mustChangePassword: false,
    );
    final savedAt = DateTime.utc(2026, 12, 6, 4, 30);

    await cache.write<Staff>(
      CacheKeys.staff(staff.uid),
      staff,
      encode: (value) => value.toJson(),
      pending: true,
      savedAt: savedAt,
    );

    final cached = await cache.read<Staff?>(
      CacheKeys.staff(staff.uid),
      (data) => Staff.fromJson(Map<String, dynamic>.from(data! as Map)),
    );

    expect(cached, isNotNull);
    expect(cached!.value!.uid, 'uid-1');
    expect(cached.value!.name, 'Rahul Kumar');
    expect(cached.value!.active, isTrue);
    expect(cached.pending, isTrue);
    expect(cached.savedAt, savedAt);
  });

  test('distinguishes a cached "not marked" day from a cache miss', () async {
    final key = CacheKeys.today('uid-1', '2026-12-06');

    await cache.write<AttendanceRecord?>(
      key,
      null,
      encode: (value) => value?.toJson(),
    );

    final cached = await cache.read<AttendanceRecord?>(
      key,
      (data) => data == null
          ? null
          : AttendanceRecord.fromJson(data as Map<String, dynamic>),
    );
    final missing = await cache.read<AttendanceRecord?>(
      CacheKeys.today('uid-1', '2026-12-07'),
      (data) => data == null
          ? null
          : AttendanceRecord.fromJson(data as Map<String, dynamic>),
    );

    expect(cached, isNotNull);
    expect(cached!.value, isNull);
    expect(missing, isNull);
  });

  test('reports stale entries at the TTL boundary', () async {
    final savedAt = DateTime.utc(2026, 12, 6, 6);
    final key = CacheKeys.staff('uid-1');

    await cache.write<Staff>(
      key,
      const Staff(
        uid: 'uid-1',
        empId: 'KIR001',
        name: 'Rahul Kumar',
        designation: 'Technician',
        phone: '',
        role: 'staff',
        active: true,
        mustChangePassword: false,
      ),
      encode: (value) => value.toJson(),
      savedAt: savedAt,
    );

    final cached = await cache.read<Staff?>(
      key,
      (data) => Staff.fromJson(Map<String, dynamic>.from(data! as Map)),
    );

    expect(
      cached!.isStale(
        const Duration(hours: 24),
        now: savedAt.add(const Duration(hours: 23)),
      ),
      isFalse,
    );
    expect(
      cached.isStale(
        const Duration(hours: 24),
        now: savedAt.add(const Duration(hours: 24)),
      ),
      isTrue,
    );
    expect(
      cached.isStale(
        const Duration(hours: 24),
        now: savedAt.add(const Duration(hours: 30)),
      ),
      isTrue,
    );
  });

  test('markSynced clears pending without changing the saved data', () async {
    final key = CacheKeys.today('uid-1', '2026-12-06');
    final savedAt = DateTime.utc(2026, 12, 6, 6);

    await cache.write<AttendanceRecord?>(
      key,
      AttendanceRecord(
        id: '2026-12-06_uid-1',
        uid: 'uid-1',
        phone: '',
        empId: 'KIR001',
        staffName: 'Rahul Kumar',
        date: '2026-12-06',
        status: AttendanceStatus.onDuty,
        station: 'Main gate',
        remark: null,
        markedAt: savedAt,
        updatedAt: savedAt,
        source: 'self',
      ),
      encode: (value) => value?.toJson(),
      pending: true,
      savedAt: savedAt,
    );

    await cache.markSynced(key);

    final cached = await cache.read<AttendanceRecord?>(
      key,
      (data) => data == null
          ? null
          : AttendanceRecord.fromJson(data as Map<String, dynamic>),
    );
    expect(cached!.pending, isFalse);
    expect(cached.value!.station, 'Main gate');
    expect(cached.savedAt, savedAt);
  });

  test('lists pending attendance keys per user', () async {
    await cache.write<AttendanceRecord?>(
      CacheKeys.today('uid-1', '2026-12-06'),
      null,
      encode: (value) => value?.toJson(),
      pending: true,
    );
    await cache.write<AttendanceRecord?>(
      CacheKeys.today('uid-2', '2026-12-06'),
      null,
      encode: (value) => value?.toJson(),
      pending: true,
    );

    expect(await cache.pendingKeysFor('uid-1'), [
      CacheKeys.today('uid-1', '2026-12-06'),
    ]);
  });

  test('ignores corrupt cache entries', () async {
    final key = CacheKeys.staff('uid-1');
    await store.setString(key, 'not json');

    final cached = await cache.read<Staff?>(
      key,
      (data) => Staff.fromJson(Map<String, dynamic>.from(data! as Map)),
    );

    expect(cached, isNull);
  });

  test('prunes old days, old months and older schema keys', () async {
    final now = DateTime(2026, 12, 6);
    final keptDay = CacheKeys.today('uid-1', '2026-12-01');
    final oldDay = CacheKeys.today('uid-1', '2026-11-01');
    final keptMonth = CacheKeys.month('uid-1', '2026-06');
    final oldMonth = CacheKeys.month('uid-1', '2024-01');
    final staffKey = CacheKeys.staff('uid-1');
    const legacyKey = 'trd.cache.v0.staff.uid-1';

    for (final key in [
      keptDay,
      oldDay,
      keptMonth,
      oldMonth,
      staffKey,
      legacyKey,
    ]) {
      await store.setString(key, '{}');
    }

    await cache.prune(now: now);

    expect(await store.getString(keptDay), isNotNull);
    expect(await store.getString(oldDay), isNull);
    expect(await store.getString(keptMonth), isNotNull);
    expect(await store.getString(oldMonth), isNull);
    expect(await store.getString(staffKey), isNotNull);
    expect(await store.getString(legacyKey), isNull);
  });
}
