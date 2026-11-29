import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

const checkInWindowSeconds = 120;
const checkInSlotSeconds = 15;
const checkInSlotCount = checkInWindowSeconds ~/ checkInSlotSeconds;
const meetingCheckInScope = 'meeting';

String checkInHash(String value) =>
    sha256.convert(utf8.encode(value)).toString();

class AttendanceQr {
  const AttendanceQr({
    required this.courseId,
    required this.occurrenceId,
    required this.scope,
    required this.windowId,
    required this.slot,
    required this.opticalSecret,
    required this.signalHash,
  });

  final String courseId;
  final String occurrenceId;
  final String scope;
  final String windowId;
  final int slot;
  final String opticalSecret;
  final String signalHash;

  static final _id = RegExp(r'^[^/\s\x00-\x1f]{1,160}$');
  static final _hex32 = RegExp(r'^[0-9a-f]{32}$');
  static final _hex64 = RegExp(r'^[0-9a-f]{64}$');

  static AttendanceQr? parse(String raw, String expectedCourse) {
    if (raw.length > 760 || !raw.startsWith('AP11/1:')) return null;
    try {
      final payload = jsonDecode(raw.substring(7));
      if (payload case [
        String course,
        String occurrence,
        String scope,
        String window,
        int slot,
        String secret,
        String digest,
      ]) {
        if (course != expectedCourse ||
            ![course, occurrence, scope].every(_id.hasMatch) ||
            !_hex32.hasMatch(window) ||
            !_hex32.hasMatch(secret) ||
            !_hex64.hasMatch(digest) ||
            slot < 0 ||
            slot >= checkInSlotCount) {
          return null;
        }
        return AttendanceQr(
          courseId: course,
          occurrenceId: occurrence,
          scope: scope,
          windowId: window,
          slot: slot,
          opticalSecret: secret,
          signalHash: digest,
        );
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  String encode() =>
      'AP11/1:${jsonEncode([courseId, occurrenceId, scope, windowId, slot, opticalSecret, signalHash])}';

  String proof(String uid, String signal) =>
      checkInHash('AP11/1|$uid|$windowId|$opticalSecret|$signal');
}

class CheckInCredentials {
  CheckInCredentials.generate() {
    final random = Random.secure();
    String hex() => List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    id = hex();
    final raw = hex();
    final variant = (8 + random.nextInt(4)).toRadixString(16);
    signal =
        '${raw.substring(0, 8)}-${raw.substring(8, 12)}-4${raw.substring(13, 16)}-$variant${raw.substring(17, 20)}-${raw.substring(20)}';
    secrets = List.unmodifiable(List.generate(checkInSlotCount, (_) => hex()));
  }

  late final String id;
  late final String signal;
  late final List<String> secrets;
}

class CheckInWindow {
  const CheckInWindow({
    required this.openedAt,
    required this.startMinute,
    required this.endMinute,
  });
  final DateTime openedAt;
  final int startMinute;
  final int endMinute;
}

class CheckInReceipt {
  const CheckInReceipt(this.startMinute, this.endMinute, this.state);
  final int startMinute;
  final int endMinute;
  final String state;
}

abstract interface class AttendanceCheckIn {
  Future<CheckInWindow> open(
    String courseId,
    String occurrence,
    String scope,
    CheckInCredentials credentials,
  );
  Future<bool> isOpen(String courseId, String occurrence, String window);
  Future<void> close(String courseId, String occurrence, String window);
  Stream<int> watch(String courseId, String occurrence, String scope);
  Future<void> recover(String courseId, String occurrence);
  Stream<CheckInReceipt> observeReceipt(AttendanceQr qr);
  Future<CheckInReceipt?> findReceipt(AttendanceQr qr);
  Future<CheckInReceipt> submit(AttendanceQr qr, String signal);
}
