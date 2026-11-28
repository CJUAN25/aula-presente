import '../../courses/domain/course.dart';
import '../../schedule/domain/academic_date.dart';
import '../domain/semester_attendance.dart';
import 'semester_attendance_calculator.dart';

class SemesterReport {
  SemesterReport({
    required this.course,
    required this.data,
    required this.from,
    required this.through,
  }) : rows = List.unmodifiable([
         for (final student in data.students)
           (
             student: student,
             summary: data.calculate(student, from: from, through: through),
           ),
       ]);

  final Course course;
  final SemesterAttendance data;
  final AcademicDate from;
  final AcademicDate through;
  final List<({SemesterStudent student, SemesterAttendanceSummary? summary})>
  rows;

  bool includes(AcademicDate date) =>
      date.compareTo(from) >= 0 && date.compareTo(through) <= 0;
}
