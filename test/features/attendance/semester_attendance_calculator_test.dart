import 'package:aula_presente/features/attendance/application/semester_attendance_calculator.dart';
import 'package:aula_presente/features/attendance/application/attendance_occurrence_resolver.dart';
import 'package:aula_presente/features/attendance/domain/attendance_calendar_change.dart';
import 'package:aula_presente/features/attendance/domain/attendance_mode.dart';
import 'package:aula_presente/features/attendance/domain/attendance_occurrence.dart';
import 'package:aula_presente/features/attendance/domain/attendance_record.dart';
import 'package:aula_presente/features/attendance/domain/attendance_session.dart';
import 'package:aula_presente/features/schedule/domain/academic_date.dart';
import 'package:aula_presente/features/schedule/domain/planned_meeting.dart';
import 'package:flutter_test/flutter_test.dart';

final date = AcademicDate(year: 2026, month: 11, day: 16);
AttendanceOccurrence occurrence(
  int id, {
  int duration = 60,
  bool cancelled = false,
}) => AttendanceOccurrence(
  id: 'session-$id',
  courseId: 'course',
  kind: cancelled
      ? AttendanceOccurrenceKind.cancelled
      : AttendanceOccurrenceKind.planned,
  scheduledDate: date,
  effectiveDate: date,
  startMinute: 600,
  endMinute: 600 + duration,
);
AttendanceRecord record(
  int id,
  AttendanceMode mode,
  AttendanceSessionResult result, {
  int duration = 60,
  int absence = 0,
  int justified = 0,
  int review = 0,
}) => AttendanceRecord(
  courseId: 'course',
  sessionId: 'session-$id',
  rosterEntryId: 'student',
  visibility: AttendanceRecordVisibility.published,
  mode: mode,
  scheduledDate: date,
  effectiveDate: date,
  startMinute: 600,
  endMinute: 600 + duration,
  unitCount: result == AttendanceSessionResult.voided
      ? 0
      : mode == AttendanceMode.meeting
      ? 1
      : duration,
  absentUnits: absence,
  inReviewUnits: review,
  justifiedUnits: justified,
  result: result,
  segments: [],
);

void main() {
  test('reprogramar conserva una ocurrencia y usa los minutos efectivos', () {
    final shiftedDate = date.addDays(1);
    const id = 'course|block|original';
    final occurrences = AttendanceOccurrenceResolver.resolve(
      courseId: 'course',
      plannedMeetings: [
        PlannedMeeting(
          id: id,
          courseId: 'course',
          blockId: 'block',
          date: date,
          weekday: date.weekday,
          startTime: '10:00',
          endTime: '12:00',
          room: null,
        ),
      ],
      changes: [
        AttendanceCalendarChange(
          occurrenceId: id,
          kind: AttendanceCalendarChangeKind.rescheduled,
          originalDate: date,
          effectiveDate: shiftedDate,
          startMinute: 800,
          endMinute: 875,
          reason: '',
          version: 1,
        ),
      ],
    );
    expect(occurrences.single.id, id);
    expect(occurrences.single.effectiveDate, shiftedDate);
    final result = SemesterAttendanceCalculator.calculate(
      courseId: 'course',
      mode: AttendanceMode.minutes,
      occurrences: occurrences,
      eligibleOccurrenceIds: {id},
      records: [],
    );
    expect(result.scheduledUnits, 75);
    expect(result.countedAbsenceUnits, 0);
  });

  test('100 clases, dos faltas y cancelación futura', () {
    final meetings = List.generate(100, occurrence);
    final results = [
      record(0, AttendanceMode.meeting, AttendanceSessionResult.present),
      record(
        1,
        AttendanceMode.meeting,
        AttendanceSessionResult.absent,
        absence: 1,
      ),
      record(
        2,
        AttendanceMode.meeting,
        AttendanceSessionResult.absent,
        absence: 1,
      ),
    ];
    SemesterAttendanceSummary calculate(List<AttendanceOccurrence> items) =>
        SemesterAttendanceCalculator.calculate(
          courseId: 'course',
          mode: AttendanceMode.meeting,
          occurrences: items,
          eligibleOccurrenceIds: items.map((e) => e.id).toSet(),
          records: results,
        );
    final summary = calculate(meetings);
    expect(
      (
        summary.scheduledUnits,
        summary.recordedUnits,
        summary.countedAbsenceUnits,
      ),
      (100, 3, 2),
    );
    expect(
      (
        summary.absencePercent,
        summary.remainingWholeUnits,
        summary.pendingUnits,
      ),
      (2, 18, 97),
    );
    meetings[99] = occurrence(99, cancelled: true);
    final after = calculate(meetings);
    expect(
      (after.scheduledUnits, after.countedAbsenceUnits, after.excludedUnits),
      (99, 2, 1),
    );
    expect(after.remainingWholeUnits, 17);
  });

  test('minutos parciales, anulación reintentada y restauración', () {
    final items = [occurrence(0, duration: 45), occurrence(1, duration: 75)];
    SemesterAttendanceSummary calculate(AttendanceRecord value) =>
        SemesterAttendanceCalculator.calculate(
          courseId: 'course',
          mode: AttendanceMode.minutes,
          occurrences: items,
          eligibleOccurrenceIds: items.map((e) => e.id).toSet(),
          records: [value],
        );
    final marked = record(
      0,
      AttendanceMode.minutes,
      AttendanceSessionResult.partial,
      duration: 45,
      absence: 30,
      justified: 10,
      review: 10,
    );
    final before = calculate(marked);
    expect(
      (
        before.scheduledUnits,
        before.recordedUnits,
        before.countedAbsenceUnits,
        before.justifiedUnits,
        before.presentUnits,
      ),
      (120, 45, 20, 10, 15),
    );
    final voided = record(
      0,
      AttendanceMode.minutes,
      AttendanceSessionResult.voided,
      duration: 45,
    );
    expect(calculate(voided).scheduledUnits, 75);
    expect(calculate(voided).scheduledUnits, 75);
    expect(calculate(marked).scheduledUnits, 120);
  });

  test('total cero y comparación exacta del límite', () {
    final empty = SemesterAttendanceCalculator.calculate(
      courseId: 'course',
      mode: AttendanceMode.meeting,
      occurrences: [],
      eligibleOccurrenceIds: {},
      records: [],
    );
    expect(empty.absencePercent, isNull);
    final items = List.generate(5, occurrence);
    final summary = SemesterAttendanceCalculator.calculate(
      courseId: 'course',
      mode: AttendanceMode.meeting,
      occurrences: items,
      eligibleOccurrenceIds: items.map((e) => e.id).toSet(),
      records: [
        record(
          0,
          AttendanceMode.meeting,
          AttendanceSessionResult.absent,
          absence: 1,
        ),
      ],
    );
    expect(summary.thresholdReached, isTrue);
  });

  test('distingue futuro, clase abierta y publicación pendiente', () {
    final meetings = List.generate(5, occurrence);
    final result = SemesterAttendanceCalculator.calculate(
      courseId: 'course',
      mode: AttendanceMode.meeting,
      occurrences: meetings,
      eligibleOccurrenceIds: meetings.map((e) => e.id).toSet(),
      now: DateTime.utc(2026, 11, 16, 12),
      statuses: {
        'session-0': AttendanceSessionStatus.inProgress,
        'session-1': AttendanceSessionStatus.finalized,
        'session-2': AttendanceSessionStatus.restoring,
        'session-3': AttendanceSessionStatus.finalized,
      },
      records: [
        record(
          2,
          AttendanceMode.meeting,
          AttendanceSessionResult.absent,
          absence: 1,
        ),
        record(
          3,
          AttendanceMode.meeting,
          AttendanceSessionResult.absent,
          absence: 1,
        ),
      ],
    );
    expect(result.scheduledUnits, 4);
    expect(result.performedUnits, 2);
    expect(result.recordedUnits, 1);
    expect(result.countedAbsenceUnits, 1);
    expect(
      (result.openUnits, result.publicationPendingUnits, result.futureUnits),
      (1, 1, 1),
    );
  });
}
