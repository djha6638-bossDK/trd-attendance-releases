import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff_attendance/app/theme.dart';
import 'package:staff_attendance/data/models/staff.dart';
import 'package:staff_attendance/providers/auth_providers.dart';
import 'package:staff_attendance/providers/firebase_providers.dart';
import 'package:staff_attendance/screens/splash/splash_screen.dart';

void main() {
  testWidgets('splash background fills the whole screen', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final authController = StreamController<User?>();
    addTearDown(authController.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((ref) => authController.stream),
          currentStaffProvider.overrideWith(
            (ref) => Completer<Staff?>().future,
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const SplashScreen()),
      ),
    );
    await tester.pump();

    expect(
      tester.getSize(find.byKey(const Key('splash-background'))),
      const Size(400, 800),
    );
  });
}
