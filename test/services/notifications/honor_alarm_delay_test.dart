import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jamaat_time/services/honor_power_service.dart';
import 'package:jamaat_time/services/notifications/notification_ids.dart';
import 'package:jamaat_time/services/notifications/notification_permission_service.dart';
import 'package:jamaat_time/services/notifications/reminders/prayer_end_reminder_scheduler.dart';
import 'package:jamaat_time/services/notifications/reminders/tahajjud_end_fajr_start_notification_scheduler.dart';
import 'package:jamaat_time/widgets/honor_app_launch_guide.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/localized_test_wrapper.dart';

void main() {
  setUpAll(tzdata.initializeTimeZones);

  group('schedule mode', () {
    test('only phones that hold exact alarms use the alarm-clock type', () {
      AndroidScheduleMode mode({required bool exact, required bool honor}) =>
          NotificationPermissionService.scheduleModeFor(
            exactAlarmsAvailable: exact,
            useAlarmClock: honor,
          );

      expect(mode(exact: true, honor: true), AndroidScheduleMode.alarmClock);
      expect(
        mode(exact: true, honor: false),
        AndroidScheduleMode.exactAllowWhileIdle,
      );
      // alarmClock throws without the exact-alarm permission.
      expect(
        mode(exact: false, honor: true),
        AndroidScheduleMode.inexactAllowWhileIdle,
      );
    });

    test('recognises Honor and Huawei only', () {
      bool affected(String manufacturer, String brand) =>
          HonorPowerService.isAffectedVendor(
            manufacturer: manufacturer,
            brand: brand,
          );

      expect(affected('HONOR', 'HONOR'), isTrue);
      expect(affected('HUAWEI', 'HONOR'), isTrue);
      expect(affected('HUAWEI', 'HUAWEI'), isTrue);
      expect(affected('samsung', 'samsung'), isFalse);
      expect(affected('OPPO', 'OPPO'), isFalse);
    });
  });

  group('fajr voice plan', () {
    late tz.Location dhaka;
    late List<Map<String, DateTime?>> days;

    setUp(() {
      dhaka = tz.getLocation('Asia/Dhaka');
      days = [
        for (var day = 1; day <= NotificationIds.horizonDays; day++)
          {'Fajr': tz.TZDateTime(dhaka, 2027, 1, day, 5, 20)},
      ];
    });

    ({Map<int, tz.TZDateTime> arm, Set<int> stale}) planAt(
      int hour,
      int minute, {
      int day = 1,
    }) => TahajjudEndFajrStartNotificationScheduler.planFajrVoice(
      days: days,
      now: tz.TZDateTime(dhaka, 2027, 1, day, hour, minute),
      location: dhaka,
    );

    test('a re-arm after Fajr leaves the held alarm alone', () {
      final before = planAt(4, 0);
      final heldId = before.arm.entries
          .singleWhere((e) => e.value.day == 1)
          .key;

      final after = planAt(5, 40);

      expect(after.arm.containsKey(heldId), isFalse);
      expect(after.stale, isNot(contains(heldId)));
      // Every other day keeps the id it already had.
      for (final entry in after.arm.entries) {
        expect(before.arm[entry.key], entry.value);
      }
      expect(after.arm, hasLength(6));
    });

    test('the id is released once the grace period is over', () {
      final heldId = NotificationIds.fajrVoiceFor(DateTime(2027, 1, 1));

      expect(planAt(7, 20).stale, isEmpty);
      expect(planAt(7, 21).stale, {heldId});
    });

    test('a full horizon uses every id exactly once', () {
      final plan = planAt(4, 0);

      expect(plan.arm.keys.toSet(), NotificationIds.allFajrVoiceIds.toSet());
      expect(plan.stale, isEmpty);
    });

    test('ids stay with their date when the day rolls over', () {
      final before = planAt(23, 0);
      days = [
        for (var day = 2; day <= 1 + NotificationIds.horizonDays; day++)
          {'Fajr': tz.TZDateTime(dhaka, 2027, 1, day, 5, 20)},
      ];
      final after = planAt(0, 5, day: 2);

      for (final entry in before.arm.entries) {
        expect(after.arm[entry.key], entry.value);
      }
    });
  });

  group('isha-end plan', () {
    late tz.Location dhaka;

    setUp(() => dhaka = tz.getLocation('Asia/Dhaka'));

    // Fajr moves one minute a day so each night's reminder is recognisable.
    List<Map<String, DateTime?>> daysFrom(int first, {int count = 7}) => [
      for (var day = first; day < first + count; day++)
        {
          'Fajr': tz.TZDateTime(dhaka, 2027, 1, day, 5, 20 + day),
          'Isha': tz.TZDateTime(dhaka, 2027, 1, day, 18, 40),
        },
    ];

    ({Map<int, DateTime> isha, Set<int> stale}) planAt(
      int day,
      int hour, {
      int count = 7,
    }) {
      final plan = PrayerEndReminderScheduler.planPrayerEnd(
        days: daysFrom(day, count: count),
        now: tz.TZDateTime(dhaka, 2027, 1, day, hour),
        location: dhaka,
      );
      return (
        isha: {
          for (final c in plan.candidates)
            if (c.prayerKey == 'Isha') c.id: c.scheduledTime,
        },
        stale: plan.stale,
      );
    }

    test('a re-arm after midnight keeps the reminder due that night', () {
      final tonight = tz.TZDateTime(dhaka, 2027, 1, 2, 5, 2);

      expect(planAt(1, 23).isha.values, contains(tonight));
      expect(planAt(2, 1).isha.values, contains(tonight));
    });

    test('a re-arm after midnight rewrites every id armed before it', () {
      final before = planAt(1, 23).isha;
      final after = planAt(2, 1).isha;

      expect(after.keys, containsAll(before.keys));
      expect(after.values.toSet(), hasLength(7));
    });

    test('a passed reminder is left alone, then cleaned up', () {
      final todayId = NotificationIds.prayerEndFor(0, 'Isha')!;

      final held = planAt(1, 6);
      expect(held.isha.keys, isNot(contains(todayId)));
      expect(held.stale, isEmpty);
      expect(planAt(1, 9).stale, {todayId});
    });

    test('a today-only caller still gets the coming night', () {
      expect(planAt(1, 20, count: 1).isha, {
        NotificationIds.prayerEndFor(1, 'Isha'): tz.TZDateTime(
          dhaka,
          2027,
          1,
          2,
          5,
          1,
        ),
      });
    });
  });

  testWidgets('the guide fits a small phone in both languages', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final code in ['en', 'bn']) {
      await tester.pumpWidget(
        wrapWithLocale(
          locale: Locale(code),
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => showHonorAppLaunchDialog(context),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final later = find.text(code == 'en' ? 'Later' : 'পরে');
      expect(find.byType(HonorAppLaunchSteps), findsOneWidget);
      expect(later, findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(later);
      await tester.pumpAndSettle();
    }
  });
}
