import '../domain/attendance_mode.dart';
import '../domain/attendance_occurrence.dart';
import '../domain/attendance_record.dart';
import '../domain/attendance_session.dart';
import 'attendance_course_summary_calculator.dart';

/// A calculation over a complete, authorized set of occurrences and results.
class SemesterAttendanceSummary {
  const SemesterAttendanceSummary({
    required this.scheduledUnits,
    required this.recordedUnits,
    required this.countedAbsenceUnits,
    required this.justifiedUnits,
    required this.inReviewUnits,
    required this.pendingUnits,
    required this.excludedUnits,
  });

  final int scheduledUnits;
  final int recordedUnits;
  final int countedAbsenceUnits;
  final int justifiedUnits;
  final int inReviewUnits;
  final int pendingUnits;
  final int excludedUnits;

  int get presentUnits => recordedUnits - countedAbsenceUnits - justifiedUnits;
  double? get absencePercent =>
      scheduledUnits == 0 ? null : countedAbsenceUnits * 100 / scheduledUnits;
  bool get thresholdReached =>
      scheduledUnits > 0 && countedAbsenceUnits * 5 >= scheduledUnits;
  int get remainingWholeUnits =>
      (scheduledUnits ~/ 5 - countedAbsenceUnits).clamp(0, scheduledUnits);
}

class SemesterAttendanceCalculator {
  const SemesterAttendanceCalculator._();

  /// [eligibleOccurrenceIds] must come from the complete enrollment timeline.
  /// A voided published record excludes its occurrence until restoration.
  static SemesterAttendanceSummary calculate({
    required String courseId,
    required AttendanceMode mode,
    required Iterable<AttendanceOccurrence> occurrences,
    required Set<String> eligibleOccurrenceIds,
    required Iterable<AttendanceRecord> records,
  }) {
    final byId = <String, AttendanceOccurrence>{};
    for (final occurrence in occurrences) {
      if (occurrence.courseId != courseId ||
          occurrence.durationMinutes <= 0 ||
          byId.containsKey(occurrence.id)) {
        throw ArgumentError('Invalid or duplicate occurrence.');
      }
      byId[occurrence.id] = occurrence;
    }
    if (!byId.keys.toSet().containsAll(eligibleOccurrenceIds)) {
      throw ArgumentError('Eligibility references an unknown occurrence.');
    }
    final unique = <String, AttendanceRecord>{};
    for (final record in records) {
      if (record.visibility != AttendanceRecordVisibility.published) continue;
      final occurrence = byId[record.sessionId];
      if (record.courseId != courseId ||
          occurrence == null ||
          record.mode != mode ||
          !eligibleOccurrenceIds.contains(record.sessionId)) {
        throw ArgumentError(
          'Published result does not match the eligible course.',
        );
      }
      if (unique.containsKey(record.sessionId)) {
        throw StateError('Repeated occurrence in published results.');
      }
      unique[record.sessionId] = record;
    }
    var scheduled = 0;
    var excluded = 0;
    final included = <AttendanceRecord>[];
    for (final id in eligibleOccurrenceIds) {
      final occurrence = byId[id]!;
      final units = mode == AttendanceMode.meeting
          ? 1
          : occurrence.durationMinutes;
      final record = unique[id];
      if (occurrence.kind == AttendanceOccurrenceKind.cancelled ||
          record?.result == AttendanceSessionResult.voided) {
        excluded += units;
        continue;
      }
      scheduled += units;
      if (record != null) {
        if (record.unitCount != units ||
            record.effectiveDate != occurrence.effectiveDate ||
            record.startMinute != occurrence.startMinute ||
            record.endMinute != occurrence.endMinute) {
          throw StateError('Published result disagrees with the calendar.');
        }
        included.add(record);
      }
    }
    final result = AttendanceCourseSummaryCalculator.calculate(included);
    return SemesterAttendanceSummary(
      scheduledUnits: scheduled,
      recordedUnits: result.registeredUnits,
      countedAbsenceUnits: result.countedAbsenceUnits,
      justifiedUnits: result.justifiedUnits,
      inReviewUnits: result.inReviewUnits,
      pendingUnits: scheduled - result.registeredUnits,
      excludedUnits: excluded,
    );
  }
}
