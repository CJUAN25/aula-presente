import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';

import '../application/semester_report.dart';
import '../domain/attendance_mode.dart';

const semesterWorkbookMime =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

class _ReportStyles {
  final border = Border(
    borderStyle: BorderStyle.Thin,
    borderColorHex: ExcelColor.fromHexString('#D9E7E0'),
  );

  late final title = CellStyle(
    fontFamily: 'Calibri',
    fontSize: 18,
    bold: true,
    fontColorHex: ExcelColor.white,
    backgroundColorHex: ExcelColor.fromHexString('#164C3D'),
    verticalAlign: VerticalAlign.Center,
  );
  late final header = CellStyle(
    fontFamily: 'Calibri',
    bold: true,
    fontColorHex: ExcelColor.white,
    backgroundColorHex: ExcelColor.fromHexString('#24604D'),
    textWrapping: TextWrapping.WrapText,
    verticalAlign: VerticalAlign.Center,
    bottomBorder: border,
  );
  late final label = CellStyle(
    fontFamily: 'Calibri',
    bold: true,
    backgroundColorHex: ExcelColor.fromHexString('#DBEFE6'),
    textWrapping: TextWrapping.WrapText,
    bottomBorder: border,
  );
  late final plain = CellStyle(
    fontFamily: 'Calibri',
    textWrapping: TextWrapping.WrapText,
    verticalAlign: VerticalAlign.Center,
    bottomBorder: border,
  );
  late final alternate = plain.copyWith(
    backgroundColorHexVal: ExcelColor.fromHexString('#F0F7F3'),
  );
}

Uint8List encodeSemesterWorkbook(SemesterReport report) {
  if (report.data.publicationIncomplete) {
    throw StateError('Hay resultados del curso por confirmar.');
  }
  final book = Excel.createExcel();
  book.rename('Sheet1', 'Resumen');
  final overview = book['Resumen'];
  final detail = book['Detalle'];
  final styles = _ReportStyles();
  final unit = report.data.mode == AttendanceMode.meeting
      ? 'encuentros'
      : 'minutos';
  final progress = report.data.courseProgress();

  void write(
    Sheet sheet,
    int row,
    int column,
    CellValue value,
    CellStyle style,
  ) {
    final cell = sheet.cell(
      CellIndex.indexByColumnRow(columnIndex: column, rowIndex: row),
    );
    cell.value = value;
    cell.cellStyle = style;
  }

  overview.setColumnWidth(0, 34);
  overview.setColumnWidth(1, 48);
  overview.setColumnWidth(2, 24);
  overview.merge(CellIndex.indexByString('A1'), CellIndex.indexByString('C1'));
  write(overview, 0, 0, TextCellValue('Informe de asistencia'), styles.title);
  overview.setRowHeight(0, 34);
  final metadata = <(String, String)>[
    ('Alcance', 'Curso completo'),
    ('Curso', report.course.subject),
    ('Grupo', report.course.group),
    ('Período académico', report.course.period),
    (
      'Modalidad',
      report.data.mode == AttendanceMode.meeting
          ? 'Por encuentro'
          : 'Por horas',
    ),
    ('Rango exportado', '${report.from.isoDate} a ${report.through.isoDate}'),
    ('Zona horaria', report.course.schedule.timezone),
    ('Consulta (UTC)', report.data.readAt.toUtc().toIso8601String()),
  ];
  for (var i = 0; i < metadata.length; i++) {
    write(overview, i + 2, 0, TextCellValue(metadata[i].$1), styles.label);
    write(overview, i + 2, 1, TextCellValue(metadata[i].$2), styles.plain);
  }
  write(
    overview,
    12,
    0,
    TextCellValue('Progreso del semestre completo'),
    styles.header,
  );
  write(overview, 13, 0, TextCellValue('Programadas ($unit)'), styles.label);
  write(overview, 13, 1, IntCellValue(progress.scheduledUnits), styles.plain);
  write(overview, 14, 0, TextCellValue('Realizadas ($unit)'), styles.label);
  write(overview, 14, 1, IntCellValue(progress.performedUnits), styles.plain);
  write(overview, 16, 0, TextCellValue('Detalle del rango'), styles.header);
  write(overview, 17, 0, TextCellValue('Estudiantes'), styles.label);
  write(overview, 17, 1, IntCellValue(report.rows.length), styles.plain);
  write(overview, 18, 0, TextCellValue('Unidad del detalle'), styles.label);
  write(overview, 18, 1, TextCellValue(unit), styles.plain);
  final verified = report.rows.where((row) => row.summary != null).toList();
  final pending = report.rows.length - verified.length;
  write(
    overview,
    19,
    0,
    TextCellValue('Estudiantes por verificar'),
    styles.label,
  );
  write(overview, 19, 1, IntCellValue(pending), styles.plain);
  write(
    overview,
    20,
    0,
    TextCellValue('Faltas computables ($unit)'),
    styles.label,
  );
  write(
    overview,
    20,
    1,
    IntCellValue(
      verified.fold<int>(
        0,
        (sum, row) => sum + row.summary!.countedAbsenceUnits,
      ),
    ),
    styles.plain,
  );
  write(
    overview,
    21,
    0,
    TextCellValue('Ausencias justificadas ($unit)'),
    styles.label,
  );
  write(
    overview,
    21,
    1,
    IntCellValue(
      verified.fold<int>(0, (sum, row) => sum + row.summary!.justifiedUnits),
    ),
    styles.plain,
  );
  write(
    overview,
    22,
    1,
    TextCellValue('Sumas del rango para estudiantes con resumen verificado.'),
    styles.plain,
  );

  final headings = [
    'Estudiante',
    'Estado',
    'Programadas en el rango ($unit)',
    'Registradas ($unit)',
    'Presencia registrada ($unit)',
    'Faltas computables ($unit)',
    'Ausencias justificadas ($unit)',
    'Ausencias en revisión ($unit)',
    'Sin resultado publicado ($unit)',
  ];
  for (var column = 0; column < headings.length; column++) {
    detail.setColumnWidth(
      column,
      column == 0
          ? 36
          : column == 1
          ? 29
          : 22,
    );
    write(detail, 0, column, TextCellValue(headings[column]), styles.header);
  }
  detail.setRowHeight(0, 42);
  detail.freezePanes(rows: 1);
  detail.setAutoFilter(
    CellIndex.indexByString('A1'),
    CellIndex.indexByColumnRow(columnIndex: 8, rowIndex: report.rows.length),
  );
  for (var i = 0; i < report.rows.length; i++) {
    final row = report.rows[i];
    final summary = row.summary;
    final style = i.isEven ? styles.plain : styles.alternate;
    write(detail, i + 1, 0, TextCellValue(row.student.name), style);
    write(
      detail,
      i + 1,
      1,
      TextCellValue(
        summary == null ? 'Resumen pendiente de verificar' : 'Verificado',
      ),
      style,
    );
    if (summary != null) {
      final numbers = [
        summary.scheduledUnits,
        summary.recordedUnits,
        summary.presentUnits,
        summary.countedAbsenceUnits,
        summary.justifiedUnits,
        summary.inReviewUnits,
        summary.pendingUnits,
      ];
      for (var column = 0; column < numbers.length; column++) {
        write(detail, i + 1, column + 2, IntCellValue(numbers[column]), style);
      }
    }
    final lines = (row.student.name.length / 32).ceil();
    if (lines > 1 || summary == null) {
      detail.setRowHeight(i + 1, 17.0 * (lines > 2 ? lines : 2));
    }
  }
  final bytes = book.save();
  if (bytes == null || bytes.isEmpty) {
    throw StateError('El informe está vacío.');
  }
  return Uint8List.fromList(bytes);
}
