import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jamaat_time/models/jamaat_location.dart';
import 'package:jamaat_time/screens/welcome_screen.dart';
import 'package:jamaat_time/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final settings = SettingsService();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // SettingsService holds on to its first preferences instance.
    await settings.setJamaatLocation(JamaatLocation.empty);
  });

  Future<void> pumpWelcome(WidgetTester tester, VoidCallback onCompleted) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(home: WelcomeScreen(onCompleted: onCompleted)),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('new users start on Dhaka Cantt and it is saved on finish', (
    tester,
  ) async {
    var completed = false;
    await pumpWelcome(tester, () => completed = true);
    expect(find.text('Dhaka Cantt'), findsOneWidget);
    expect(
      (await settings.getJamaatLocation()).source,
      JamaatSource.none,
      reason: 'the default is not stored before the user finishes',
    );

    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();

    expect(completed, isTrue);
    final saved = await settings.getJamaatLocation();
    expect(saved.source, JamaatSource.serverMosque);
    expect(saved.city, 'Dhaka Cantt');
  });

  testWidgets('an earlier choice is kept', (tester) async {
    await settings.setJamaatLocation(
      const JamaatLocation(
        source: JamaatSource.serverMosque,
        city: 'Savar Cantt',
        locationName: 'Savar Cantt',
      ),
    );
    await pumpWelcome(tester, () {});
    expect(find.text('Savar Cantt'), findsOneWidget);

    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect((await settings.getJamaatLocation()).city, 'Savar Cantt');
  });
}
