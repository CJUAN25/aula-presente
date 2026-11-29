import 'package:aula_presente/features/attendance/data/android_attendance_proximity.dart';
import 'package:aula_presente/features/attendance/domain/attendance_check_in.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const signal = '12345678-1234-4123-8123-123456789abc';

  test(
    'adaptador Android espera el resultado de la radio y propaga errores',
    () async {
      const channel = MethodChannel('aula_presente/attendance_proximity');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'advertise') {
          throw PlatformException(code: 'unsupported');
        }
        return call.method == 'find' ? signal : null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      const radio = AndroidAttendanceProximity();
      await radio.prepare(teacher: false);
      await expectLater(
        radio.advertise(signal),
        throwsA(isA<PlatformException>()),
      );
      expect(await radio.find(checkInHash(signal)), signal);
      await radio.stop();
      expect(calls.map((call) => call.method), [
        'prepare',
        'advertise',
        'find',
        'stop',
      ]);
      expect(calls.first.arguments, {'teacher': false});
      expect(calls[2].arguments, {'digest': checkInHash(signal)});
    },
  );

  test('QR versionado y vector autenticado coinciden con Firestore', () {
    final qr = AttendanceQr(
      courseId: 'c11-room',
      occurrenceId: 'effective|class',
      scope: 'hour|07:00-08:00',
      windowId: 'a' * 32,
      slot: 0,
      opticalSecret: '0' * 32,
      signalHash: checkInHash(signal),
    );
    final encoded = qr.encode();
    expect(encoded, isNot(contains(signal)));
    final decoded = AttendanceQr.parse(encoded, 'c11-room')!;
    expect(decoded.scope, 'hour|07:00-08:00');
    expect(
      decoded.proof('c11-student-0', signal),
      '22b0d8460502134621a4ff4c73bbf28fe9b29a878dbc6b2ffaabc345c3ff6a7c',
    );
    expect(AttendanceQr.parse(encoded, 'another-course'), isNull);
    expect(
      AttendanceQr.parse(encoded.replaceFirst('AP11/1', 'AP11/2'), 'c11-room'),
      isNull,
    );
    expect(
      AttendanceQr.parse(encoded.replaceFirst(',0,', ',8,'), 'c11-room'),
      isNull,
    );
    expect(AttendanceQr.parse('AP11/1:{', 'c11-room'), isNull);
    expect(AttendanceQr.parse('AP11/1:${'x' * 800}', 'c11-room'), isNull);
    expect(AttendanceQr.parse('https://example.test', 'c11-room'), isNull);
  });

  test('ventana usa ocho secretos de 128 bits y una señal UUID v4', () {
    final first = CheckInCredentials.generate();
    final second = CheckInCredentials.generate();
    expect(first.id.length, 32);
    expect(
      first.signal,
      matches(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ),
    );
    expect(first.secrets.toSet().length, 8);
    expect(first.secrets, everyElement(matches(r'^[0-9a-f]{32}$')));
    expect(second.signal, isNot(first.signal));
    expect(second.id, isNot(first.id));
  });
}
