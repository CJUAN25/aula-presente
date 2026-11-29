import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

bool get supportsAttendanceQr =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

abstract interface class AttendanceProximity {
  Future<void> prepare({required bool teacher});
  Future<void> advertise(String signal);
  Future<String> find(String digest);
  Future<void> stop();
}

class AndroidAttendanceProximity implements AttendanceProximity {
  const AndroidAttendanceProximity();

  static const _channel = MethodChannel('aula_presente/attendance_proximity');

  @override
  Future<void> prepare({required bool teacher}) =>
      _channel.invokeMethod<void>('prepare', {'teacher': teacher});

  @override
  Future<void> advertise(String signal) =>
      _channel.invokeMethod<void>('advertise', {'uuid': signal});

  @override
  Future<String> find(String digest) async =>
      (await _channel.invokeMethod<String>('find', {'digest': digest}))!;

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');
}
