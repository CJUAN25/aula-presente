import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';

import '../application/semester_report.dart';
import '../domain/attendance_mode.dart';

const semesterWorkbookMime =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

Uint8List encodeSemesterWorkbook(SemesterReport report) {
  if (report.data.publicationIncomplete) {
    throw StateError('Hay resultados del curso por confirmar.');
  }
  final book = Excel.createExcel();
  book.rename('Sheet1', 'Informe');
  final sheet = book['Informe'];
  final unit = report.data.mode == AttendanceMode.meeting
      ? 'Encuentros'
      : 'Minutos';
  void label(String key, String value) =>
      sheet.appendRow([TextCellValue(key), TextCellValue(value)]);
  label('Curso', report.course.subject);
  label('Grupo', report.course.group);
  label('Período', report.course.period);
  label(
    'Modalidad',
    report.data.mode == AttendanceMode.meeting ? 'Por encuentro' : 'Por horas',
  );
  label('Unidad', unit);
  label('Fecha inicial incluida', report.from.isoDate);
  label('Fecha final incluida', report.through.isoDate);
  label('Zona horaria', report.course.schedule.timezone);
  label('Consulta', report.data.readAt.toUtc().toIso8601String());
  sheet.appendRow([
    for (final heading in [
      'Estudiante',
      'Estado',
      'Programadas en el rango',
      'Registradas',
      'Presencia registrada',
      'Faltas computables',
      'Justificación aprobada',
      'Ausencia en revisión',
      'Sin resultado publicado',
    ])
      TextCellValue(heading),
  ]);
  for (final (student: student, summary: summary) in report.rows) {
    sheet.appendRow([
      TextCellValue(student.name),
      TextCellValue(
        summary == null ? 'Resumen pendiente de verificar' : 'Verificado',
      ),
      if (summary != null)
        for (final count in [
          summary.scheduledUnits,
          summary.recordedUnits,
          summary.presentUnits,
          summary.countedAbsenceUnits,
          summary.justifiedUnits,
          summary.inReviewUnits,
          summary.pendingUnits,
        ])
          IntCellValue(count),
    ]);
  }
  final bytes = book.save();
  if (bytes == null || bytes.isEmpty) {
    throw StateError('El informe está vacío.');
  }
  return Uint8List.fromList(bytes);
}
