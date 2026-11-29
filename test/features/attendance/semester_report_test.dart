import 'package:aula_presente/app/theme/app_theme.dart';
import 'package:aula_presente/features/attendance/application/semester_report.dart';
import 'package:aula_presente/features/attendance/data/semester_workbook.dart';
import 'package:aula_presente/features/attendance/domain/attendance_mode.dart';
import 'package:aula_presente/features/attendance/domain/attendance_occurrence.dart';
import 'package:aula_presente/features/attendance/domain/attendance_record.dart';
import 'package:aula_presente/features/attendance/domain/attendance_repository.dart';
import 'package:aula_presente/features/attendance/domain/attendance_session.dart';
import 'package:aula_presente/features/attendance/domain/semester_attendance.dart';
import 'package:aula_presente/features/attendance/presentation/teacher_semester_screen.dart';
import 'package:aula_presente/features/attendance/presentation/student_attendance_screen.dart';
import 'package:aula_presente/features/courses/domain/course.dart';
import 'package:aula_presente/features/schedule/domain/academic_date.dart';
import 'package:aula_presente/features/schedule/domain/course_schedule.dart';
import 'package:excel_plus/excel_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final first = AcademicDate(year: 2026, month: 8, day: 1);
final course = Course(
  id: 'course',
  ownerUid: 'teacher',
  subject: 'Logica',
  group: '01',
  period: '2026-2',
  program: 'Ensayo',
  schedule: CourseSchedule(
    startDate: first,
    endDate: first.addDays(99),
    weeklyBlocks: const [],
  ),
);

SemesterAttendance sample({
  int count = 1,
  int completed = 3,
  AttendanceMode mode = AttendanceMode.meeting,
}) {
  final meetings = [
    for (var i = 0; i < 100; i++)
      AttendanceOccurrence(
        id: 'class-$i',
        courseId: course.id,
        kind: AttendanceOccurrenceKind.planned,
        scheduledDate: first.addDays(i),
        effectiveDate: first.addDays(i),
        startMinute: 600,
        endMinute: 660,
      ),
  ];
  final dates = meetings.map((item) => item.effectiveDate).toSet();
  return SemesterAttendance(
    courseId: course.id,
    mode: mode,
    occurrences: meetings,
    statuses: {
      for (var i = 0; i < completed; i++)
        'class-$i': AttendanceSessionStatus.finalized,
    },
    students: [
      for (var student = 0; student < count; student++)
        SemesterStudent(
          name: 'María José Hernández Estudiante de Apellido Largo $student',
          dates: dates,
          records: [
            for (var row = 0; row < completed; row++)
              AttendanceRecord(
                courseId: course.id,
                sessionId: 'class-$row',
                rosterEntryId: 'student-$student',
                visibility: AttendanceRecordVisibility.published,
                mode: mode,
                scheduledDate: first.addDays(row),
                effectiveDate: first.addDays(row),
                startMinute: 600,
                endMinute: 660,
                unitCount: mode == AttendanceMode.meeting ? 1 : 60,
                absentUnits: row == 0
                    ? 0
                    : (mode == AttendanceMode.meeting ? 1 : 60),
                inReviewUnits: 0,
                justifiedUnits: 0,
                result: row == 0
                    ? AttendanceSessionResult.present
                    : AttendanceSessionResult.absent,
                segments: const [],
              ),
          ],
        ),
    ],
    readAt: DateTime.utc(2026, 9, 1),
  );
}

class FixtureRepository extends AttendanceRepository {
  FixtureRepository(this.attendance);
  final SemesterAttendance attendance;
  int loads = 0;
  @override
  Future<SemesterAttendance> loadCourseSemester(Course course) async {
    loads++;
    return attendance;
  }

  @override
  Future<SemesterAttendance> loadMySemester(
    Course course,
    List<AttendanceRecord> records,
  ) async => attendance;

  @override
  Future<AttendanceRecordPage> listMyAttendanceRecords({
    required String courseId,
    AttendanceRecordCursor? cursor,
    int pageSize = 25,
  }) async => AttendanceRecordPage(
    items: attendance.students.single.records,
    nextCursor: null,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'XLSX reabierto coincide con el rango y conserva el margen semestral',
    () {
      final data = sample();
      final report = SemesterReport(
        course: course,
        data: data,
        from: first.addDays(1),
        through: first.addDays(1),
      );
      final result = report.rows.single.summary!;
      final workbook = Excel.decodeBytes(encodeSemesterWorkbook(report));
      final overview = workbook['Resumen'];
      final sheet = workbook['Detalle'];
      expect(
        overview.rows[7][1]!.value.toString(),
        contains(first.addDays(1).isoDate),
      );
      expect(overview.rows[13][1]!.value, isA<IntCellValue>());
      expect((overview.rows[13][1]!.value as IntCellValue).value, 100);
      expect((overview.rows[20][1]!.value as IntCellValue).value, 1);
      expect((overview.rows[21][1]!.value as IntCellValue).value, 0);
      expect(sheet.autoFilter, 'A1:I2');
      expect(sheet.frozenRows, 1);
      expect(sheet.rows[0][0]!.cellStyle!.isBold, isTrue);
      expect(sheet.rows[0][0]!.cellStyle!.fontFamily, 'Calibri');
      expect(sheet.rows[1][0]!.cellStyle!.wrap, TextWrapping.WrapText);
      expect(sheet.rows[1][0]!.value.toString(), contains('María José'));
      expect(overview.rows[4][1]!.value.toString(), '01');
      expect(overview.rows[4][1]!.value, isA<TextCellValue>());
      final cells = sheet.rows[1];
      int number(int index) => (cells[index]!.value as IntCellValue).value;
      expect(
        [number(2), number(3), number(5), number(6)],
        [
          result.scheduledUnits,
          result.recordedUnits,
          result.countedAbsenceUnits,
          result.justifiedUnits,
        ],
      );
      expect(result.countedAbsenceUnits, 1);
      expect(data.calculate(data.students.single)!.remainingWholeUnits, 18);
    },
  );

  test('XLSX por horas conserva los minutos como números y el rango', () {
    final data = sample(mode: AttendanceMode.minutes);
    final report = SemesterReport(
      course: course,
      data: data,
      from: first,
      through: first.addDays(1),
    );
    final book = Excel.decodeBytes(encodeSemesterWorkbook(report));
    final overview = book['Resumen'];
    final detail = book['Detalle'];
    expect(
      overview.rows[7][1]!.value.toString(),
      '${first.isoDate} a ${first.addDays(1).isoDate}',
    );
    expect((overview.rows[13][1]!.value as IntCellValue).value, 6000);
    expect(detail.rows[0][2]!.value.toString(), contains('minutos'));
    expect((detail.rows[1][2]!.value as IntCellValue).value, 120);
    expect((detail.rows[1][5]!.value as IntCellValue).value, 60);
    expect(report.rows.single.summary!.countedAbsenceUnits, 60);
  });

  testWidgets(
    'muestra el resumen real del estudiante en un viewport estrecho',
    (tester) async {
      tester.view.physicalSize = const Size(320, 820);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.4;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: StudentAttendanceScreen(
            course: course,
            repository: FixtureRepository(sample()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 faltas de 100 clases'), findsOneWidget);
      expect(find.text('2 % del semestre'), findsOneWidget);
      expect(find.text('3 de 100 clases realizadas'), findsOneWidget);
      expect(find.text('Puedes faltar a 18 clases más.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('mide apertura y reapertura con 80 estudiantes y 2400 resultados', (
    tester,
  ) async {
    final repository = FixtureRepository(sample(count: 80, completed: 30));
    final app = MaterialApp(
      theme: AppTheme.dark,
      home: TeacherSemesterScreen(course: course, repository: repository),
    );
    final watch = Stopwatch()..start();
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    final opening = watch.elapsedMilliseconds;
    expect(find.text('Progreso del semestre completo'), findsOneWidget);
    expect(repository.loads, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    watch.reset();
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    final reopen = watch.elapsedMilliseconds;
    expect(repository.loads, 2);
    expect(tester.takeException(), isNull);
    // ignore: avoid_print
    print(
      'C10 local 80 alumnos x 30 resultados: apertura=${opening}ms, reapertura=${reopen}ms',
    );
  });
}
