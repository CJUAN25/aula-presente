import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';

import '../../../app/theme/app_theme.dart';
import '../../courses/domain/course.dart';
import '../../courses/presentation/course_presentation_components.dart';
import '../../schedule/domain/academic_date.dart';
import '../application/semester_report.dart';
import '../data/semester_workbook.dart';
import '../domain/attendance_repository.dart';
import '../domain/attendance_session.dart';
import '../domain/semester_attendance.dart';
import 'attendance_presentation_components.dart';
import 'attendance_session_screen.dart';
import 'semester_summary_card.dart';

class TeacherSemesterScreen extends StatefulWidget {
  const TeacherSemesterScreen({
    super.key,
    required this.course,
    required this.repository,
  });

  final Course course;
  final AttendanceRepository repository;

  @override
  State<TeacherSemesterScreen> createState() => _TeacherSemesterScreenState();
}

class _TeacherSemesterScreenState extends State<TeacherSemesterScreen> {
  bool _loading = true;
  Object? _error;
  SemesterAttendance? _data;
  SemesterReport? _report;
  late AcademicDate _from = widget.course.schedule.startDate;
  late AcademicDate _through = widget.course.schedule.endDate;
  int _studentLimit = 20;
  int _meetingLimit = 20;
  bool _exporting = false;
  static const _reportChannel = MethodChannel('aula_presente/semester_report');

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _filter() {
    final data = _data;
    _report = data == null
        ? null
        : SemesterReport(
            course: widget.course,
            data: data,
            from: _from,
            through: _through,
          );
    _studentLimit = _meetingLimit = 20;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.repository.loadCourseSemester(widget.course);
      if (!mounted) return;
      setState(() {
        _data = data;
        _filter();
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickRange() async {
    final start = widget.course.schedule.startDate.toUtcTimestamp();
    final end = widget.course.schedule.endDate.toUtcTimestamp();
    final range = await showDateRangePicker(
      context: context,
      firstDate: start,
      lastDate: end,
      initialDateRange: DateTimeRange(
        start: _from.toUtcTimestamp(),
        end: _through.toUtcTimestamp(),
      ),
      helpText: 'Seleccionar rango del informe',
    );
    if (!mounted || range == null) return;
    setState(() {
      _from = AcademicDate.fromDateTime(range.start);
      _through = AcademicDate.fromDateTime(range.end);
      _filter();
    });
  }

  Future<void> _openSession(String occurrenceId) async {
    try {
      final session = await widget.repository.getSession(
        courseId: widget.course.id,
        occurrenceId: occurrenceId,
      );
      if (!mounted || session == null) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => TeacherAttendanceSessionScreen(
            course: widget.course,
            session: session,
            repository: widget.repository,
          ),
        ),
      );
      if (mounted) await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(attendanceErrorMessage(error))));
      }
    }
  }

  Future<void> _export(SemesterReport report) async {
    if (_exporting ||
        _loading ||
        _error != null ||
        report.data.publicationIncomplete) {
      return;
    }
    setState(() => _exporting = true);
    try {
      final bytes = await Future(() => encodeSemesterWorkbook(report));
      if (!mounted) return;
      final uri = await FilePicker.saveFile(
        fileName:
            'Asistencia_${report.from.isoDate}_${report.through.isoDate}.xlsx',
        mimeType: semesterWorkbookMime,
        bytes: bytes,
        dialogTitle: 'Guardar informe de asistencia',
      );
      if (!mounted || uri == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Informe guardado'),
          action: SnackBarAction(
            label: 'Abrir',
            onPressed: () async {
              try {
                await _reportChannel.invokeMethod<void>('open', {
                  'uri': uri.toString(),
                });
              } catch (_) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Busca el informe en la carpeta que elegiste al guardarlo.',
                      ),
                    ),
                  );
                }
              }
            },
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No pudimos guardar el informe. Intenta exportarlo de nuevo.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  String _sessionLabel(AttendanceSessionStatus? status) => switch (status) {
    AttendanceSessionStatus.inProgress => 'Clase abierta',
    AttendanceSessionStatus.closing => 'Por publicar',
    AttendanceSessionStatus.finalized => 'Finalizada',
    AttendanceSessionStatus.voided ||
    AttendanceSessionStatus.voiding => 'Anulada',
    AttendanceSessionStatus.restoring => 'Restauración en curso',
    AttendanceSessionStatus.preparing => 'En preparación',
    null => 'Sin registro',
  };

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return CoursePage(
      title: 'Estadísticas del curso',
      actions: [
        IconButton(
          tooltip: 'Actualizar estadísticas',
          onPressed: _loading ? null : _load,
          icon: const Icon(Icons.refresh),
        ),
      ],
      child: CourseContent(
        children: [
          CoursePageHeading(
            title: widget.course.subject,
            description: 'Período ${widget.course.period}',
          ),
          const SizedBox(height: 12),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            AttendanceErrorCard(error: _error!, onRetry: _load),
          if (!_loading && _error == null && report == null)
            const CourseStateCard(
              title: 'Selecciona la modalidad de asistencia',
              message: 'Define la modalidad en el calendario de asistencia para consultar las estadísticas.',
              icon: Icons.settings_outlined,
            ),
          if (report != null) ..._content(report),
        ],
      ),
    );
  }

  List<Widget> _content(SemesterReport report) {
    final data = report.data;
    final progress = data.courseProgress();
    String units(int count) => attendanceUnitsLabel(count, data.mode);
    final meetings = data.occurrences
        .where((row) => report.includes(row.effectiveDate))
        .toList();
    final published = <String, int>{};
    for (final row in data.students) {
      for (final record in row.records) {
        if (record.result != AttendanceSessionResult.voided) {
          published.update(
            record.sessionId,
            (total) => total + 1,
            ifAbsent: () => 1,
          );
        }
      }
    }
    return [
      CoursePanel(
        color: AppColors.glass.withValues(alpha: 0.55),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Progreso del semestre completo',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              '${units(progress.performedUnits)} de ${units(progress.scheduledUnits)} realizadas',
            ),
            if (progress.scheduledUnits == 0)
              const Text('Aún sin clases computables')
            else
              LinearProgressIndicator(
                value: progress.performedUnits / progress.scheduledUnits,
              ),
          ],
        ),
      ),
      if (data.publicationIncomplete)
        const CourseStateCard(
          title: 'Resultados por confirmar',
          message: 'Hay sesiones en publicación, anulación o restauración. Actualiza al terminar.',
          icon: Icons.sync,
        ),
      const SizedBox(height: 12),
      CourseSecondaryButton(
        label: 'Filtrar por fechas',
        icon: Icons.date_range_outlined,
        onPressed: _loading ? null : _pickRange,
      ),
      Text('Rango del detalle: ${_from.isoDate} a ${_through.isoDate}'),
      const SizedBox(height: 10),
      CoursePrimaryButton(
        label: _exporting ? 'Preparando informe…' : 'Exportar informe',
        onPressed:
            _exporting ||
                _loading ||
                _error != null ||
                data.publicationIncomplete
            ? null
            : () => _export(report),
        icon: Icons.download_outlined,
      ),
      const SizedBox(height: 16),
      const Text(
        'Asistencia por encuentro',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      if (meetings.isEmpty) const Text('No hay encuentros en estas fechas.'),
      for (final row in meetings.take(_meetingLimit))
        ListTile(
          title: Text(
            '${row.effectiveDate.isoDate} · ${attendanceTimeLabel(row.startMinute)}–${attendanceTimeLabel(row.endMinute)}',
          ),
          subtitle: Text(
            row.kind.name == 'cancelled'
                ? 'Cancelada'
                : '${_sessionLabel(data.statuses[row.id])} · ${published[row.id] ?? 0} resultados publicados',
          ),
          trailing: data.statuses[row.id] == null
              ? null
              : const Icon(Icons.chevron_right),
          onTap: _loading || data.statuses[row.id] == null
              ? null
              : () => _openSession(row.id),
        ),
      if (meetings.length > _meetingLimit)
        TextButton(
          onPressed: () => setState(() => _meetingLimit += 20),
          child: const Text('Ver más encuentros'),
        ),
      const SizedBox(height: 16),
      const Text(
        'Acumulado por estudiante en el rango',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      if (report.rows.isEmpty) const Text('Aún sin estudiantes matriculados.'),
      for (final row in report.rows.take(_studentLimit))
        ExpansionTile(
          title: Text(row.student.name),
          subtitle: Text(
            row.summary == null
                ? 'Resumen pendiente de verificar'
                : '${units(row.summary!.recordedUnits)} registradas · ${units(row.summary!.countedAbsenceUnits)} de falta',
          ),
          children: [
            if (row.summary != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  '${units(row.summary!.scheduledUnits)} válidas en el rango · ${units(row.summary!.justifiedUnits)} justificadas',
                ),
              ),
            if (row.summary == null && row.student.records.isNotEmpty)
              Text(
                '${row.student.records.length} resultados históricos conservados',
              ),
            if (data.calculate(row.student) case final semester?)
              SemesterSummaryCard(summary: semester, mode: data.mode),
          ],
        ),
      if (report.rows.length > _studentLimit)
        TextButton(
          onPressed: () => setState(() => _studentLimit += 20),
          child: const Text('Ver más estudiantes'),
        ),
    ];
  }
}
