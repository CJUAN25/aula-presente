import '../domain/attendance_mode.dart';
import '../domain/attendance_occurrence.dart';
import '../domain/attendance_record.dart';
import '../domain/attendance_session.dart';
import '../../schedule/domain/academic_date.dart';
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
    this.futureUnits = 0,
    this.openUnits = 0,
    this.publicationPendingUnits = 0,
    this.performedUnits = 0,
  });

  final int scheduledUnits;
  final int recordedUnits;
  final int countedAbsenceUnits;
  final int justifiedUnits;
  final int inReviewUnits;
  final int pendingUnits;
  final int excludedUnits;
  final int futureUnits;
  final int openUnits;
  final int publicationPendingUnits;
  final int performedUnits;

  int get presentUnits => recordedUnits - countedAbsenceUnits - justifiedUnits;
  double? get absencePercent =>
      scheduledUnits == 0 ? null : countedAbsenceUnits * 100 / scheduledUnits;
  bool get thresholdReached =>
      scheduledUnits > 0 && countedAbsenceUnits * 5 >= scheduledUnits;
  int get remainingWholeUnits =>
      (scheduledUnits ~/ 5 - countedAbsenceUnits).clamp(0, scheduledUnits);
  int get excessUnits =>
      (countedAbsenceUnits - scheduledUnits ~/ 5).clamp(0, recordedUnits);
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
    Map<String, AttendanceSessionStatus> statuses = const {},
    DateTime? now,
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
    var future = 0;
    var open = 0;
    var waiting = 0;
    var performed = 0;
    final localNow = (now ?? DateTime.now()).toUtc().subtract(
      const Duration(hours: 5),
    );
    final today = AcademicDate.fromDateTime(localNow);
    final minute = localNow.hour * 60 + localNow.minute;
    final included = <AttendanceRecord>[];
    for (final id in eligibleOccurrenceIds) {
      final occurrence = byId[id]!;
      final units = mode == AttendanceMode.meeting
          ? 1
          : occurrence.durationMinutes;
      final record = unique[id];
      final status = statuses[id];
      if (occurrence.kind == AttendanceOccurrenceKind.cancelled ||
          status == AttendanceSessionStatus.voided ||
          status == AttendanceSessionStatus.voiding ||
          status == AttendanceSessionStatus.restoring ||
          record?.result == AttendanceSessionResult.voided) {
        excluded += units;
        continue;
      }
      scheduled += units;
      if (status == AttendanceSessionStatus.finalized ||
          (status == null && record != null)) {
        performed += units;
      }
      if (status == AttendanceSessionStatus.inProgress) {
        open += units;
      } else if (record != null) {
        if (record.unitCount != units ||
            record.effectiveDate != occurrence.effectiveDate ||
            record.startMinute != occurrence.startMinute ||
            record.endMinute != occurrence.endMinute) {
          throw StateError('Published result disagrees with the calendar.');
        }
        included.add(record);
      } else if (status == AttendanceSessionStatus.finalized ||
          status == AttendanceSessionStatus.closing) {
        waiting += units;
      } else if (occurrence.effectiveDate.compareTo(today) > 0 ||
          (occurrence.effectiveDate == today &&
              occurrence.startMinute > minute)) {
        future += units;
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
      futureUnits: future,
      openUnits: open,
      publicationPendingUnits: waiting,
      performedUnits: performed,
    );
  }
}
