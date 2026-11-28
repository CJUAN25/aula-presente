import '../../schedule/domain/academic_date.dart';
import '../application/semester_attendance_calculator.dart';
import 'attendance_mode.dart';
import 'attendance_occurrence.dart';
import 'attendance_record.dart';
import 'attendance_session.dart';

class SemesterStudent {
  const SemesterStudent({
    required this.name,
    required this.dates,
    required this.records,
  });

  final String name;
  final Set<AcademicDate>? dates;
  final List<AttendanceRecord> records;
}

class SemesterAttendance {
  const SemesterAttendance({
    required this.courseId,
    required this.mode,
    required this.occurrences,
    required this.statuses,
    required this.students,
    required this.readAt,
    this.publicationIncomplete = false,
  });

  final String courseId;
  final AttendanceMode mode;
  final List<AttendanceOccurrence> occurrences;
  final Map<String, AttendanceSessionStatus> statuses;
  final List<SemesterStudent> students;
  final DateTime readAt;
  final bool publicationIncomplete;

  SemesterAttendanceSummary courseProgress() =>
      SemesterAttendanceCalculator.calculate(
        courseId: courseId,
        mode: mode,
        occurrences: occurrences,
        eligibleOccurrenceIds: occurrences.map((item) => item.id).toSet(),
        records: const [],
        statuses: statuses,
        now: readAt,
      );

  SemesterAttendanceSummary? calculate(
    SemesterStudent student, {
    AcademicDate? from,
    AcademicDate? through,
  }) {
    final dates = student.dates;
    if (dates == null) return null;
    final selected = [
      for (final item in occurrences)
        if ((from == null || item.effectiveDate.compareTo(from) >= 0) &&
            (through == null || item.effectiveDate.compareTo(through) <= 0))
          item,
    ];
    final eligible = {
      for (final item in selected)
        if (dates.contains(item.effectiveDate)) item.id,
    };
    final known = occurrences.map((item) => item.id).toSet();
    if (student.records.any((row) => !known.contains(row.sessionId))) {
      return null;
    }
    final selectedIds = selected.map((item) => item.id).toSet();
    if (student.records.any(
      (row) =>
          selectedIds.contains(row.sessionId) &&
          !eligible.contains(row.sessionId),
    )) {
      return null;
    }
    return SemesterAttendanceCalculator.calculate(
      courseId: courseId,
      mode: mode,
      occurrences: selected,
      eligibleOccurrenceIds: eligible,
      records: student.records.where((row) => eligible.contains(row.sessionId)),
      statuses: statuses,
      now: readAt,
    );
  }
}
