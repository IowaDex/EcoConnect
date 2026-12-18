import 'package:eco_connect/app.dart';
import 'package:eco_connect/core/models/waste_category.dart';
import 'package:eco_connect/features/auth/models/user.dart';
import 'package:eco_connect/features/waste/screens/waste_guide_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every category lists what is allowed and what is not', () {
    for (final category in WasteCategory.values) {
      expect(category.allowed, isNotEmpty, reason: '${category.name} allowed');
      expect(
        category.notAllowed,
        isNotEmpty,
        reason: '${category.name} notAllowed',
      );
      for (final item in category.allowed) {
        expect(category.notAllowed, isNot(contains(item)));
      }
    }
  });

  test('the waste guide stays readable before verification', () {
    expect(
      authRedirect(
        initialized: true,
        role: UserRole.user,
        location: '/waste-guide',
      ),
      isNull,
    );
    expect(
      authRedirect(
        initialized: true,
        role: UserRole.user,
        location: '/waste-guide',
        restrictedResident: true,
      ),
      isNull,
    );
    // An unverified resident still cannot upload waste.
    expect(
      authRedirect(
        initialized: true,
        role: UserRole.user,
        location: '/waste-upload',
        restrictedResident: true,
      ),
      '/user',
    );
  });

  testWidgets('the guide shows both lists for every category', (tester) async {
    tester.view.physicalSize = const Size(1000, 9000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: WasteGuideScreen(initialCategory: WasteCategory.recyclable),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Waste guide'), findsOneWidget);
    expect(find.text('ALLOWED'), findsNWidgets(WasteCategory.values.length));
    expect(
      find.text('NOT ALLOWED'),
      findsNWidgets(WasteCategory.values.length),
    );
    for (final category in WasteCategory.values) {
      // A category name can also appear inside another category's list
      // ("Electronic waste" is not allowed under Residual).
      expect(find.text(category.label), findsAtLeastNWidgets(1));
      expect(find.text(category.allowed.first), findsOneWidget);
      expect(find.text(category.notAllowed.first), findsOneWidget);
    }
  });
}
