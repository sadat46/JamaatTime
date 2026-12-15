import 'package:flutter_test/flutter_test.dart';
import 'package:jamaat_time/services/notifications/fcm/fcm_token_repository.dart';
import 'package:jamaat_time/services/notifications/fcm/fcm_token_write_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DateTime now;
  late FcmTokenWriteGate gate;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 12, 15, 9);
    gate = FcmTokenWriteGate(now: () => now);
  });

  String sig({String target = 'device:abc', String token = 't1'}) =>
      FcmTokenWriteGate.signature(target: target, token: token, locale: 'bn');

  test('first write always goes through', () async {
    expect(await gate.shouldWrite(sig()), isTrue);
  });

  test('same token is skipped until the refresh window passes', () async {
    await gate.markWritten(sig());
    expect(await gate.shouldWrite(sig()), isFalse);

    now = now.add(const Duration(days: 6, hours: 23));
    expect(await gate.shouldWrite(sig()), isFalse);

    now = now.add(const Duration(hours: 1));
    expect(await gate.shouldWrite(sig()), isTrue);
  });

  test('a new token, locale or target writes immediately', () async {
    await gate.markWritten(sig());
    expect(await gate.shouldWrite(sig(token: 't2')), isTrue);
    expect(await gate.shouldWrite(sig(target: 'user:u1')), isTrue);
    expect(
      await gate.shouldWrite(
        FcmTokenWriteGate.signature(
          target: 'device:abc',
          token: 't1',
          locale: 'en',
        ),
      ),
      isTrue,
    );
  });

  test('a clock moved backwards forces a write', () async {
    await gate.markWritten(sig());
    now = now.subtract(const Duration(days: 1));
    expect(await gate.shouldWrite(sig()), isTrue);
  });

  test('user token key is stable per installation across token rotation', () {
    final a = FcmTokenRepository.userTokenKey(
      token: 'old',
      installationId: 'inst-1',
    );
    final b = FcmTokenRepository.userTokenKey(
      token: 'new',
      installationId: 'inst-1',
    );
    expect(a, b);
    expect(a, matches(RegExp(r'^[0-9a-f]{20}$')));
    expect(
      FcmTokenRepository.userTokenKey(token: 'new', installationId: 'inst-2'),
      isNot(a),
    );
  });
}
