import 'package:flutter/material.dart';

import '../../../app/theme/app_theme.dart';
import '../../courses/presentation/course_presentation_components.dart';
import '../application/semester_attendance_calculator.dart';
import '../domain/attendance_mode.dart';
import 'attendance_presentation_components.dart';

class SemesterSummaryCard extends StatelessWidget {
  const SemesterSummaryCard({
    super.key,
    required this.summary,
    required this.mode,
  });

  final SemesterAttendanceSummary summary;
  final AttendanceMode mode;

  @override
  Widget build(BuildContext context) {
    String units(int value) => attendanceUnitsLabel(value, mode);
    String classes(int count) => '$count ${count == 1 ? 'clase' : 'clases'}';
    final counts = [
      (summary.presentUnits, 'Presencia registrada', AppColors.primary),
      (summary.countedAbsenceUnits, 'Faltas computables', AppColors.danger),
      (summary.justifiedUnits, 'Justificadas', AppColors.information),
      (summary.pendingUnits, 'Sin resultado publicado', AppColors.muted),
    ];
    final percent = summary.absencePercent;
    return CoursePanel(
      color: AppColors.glass.withValues(alpha: 0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Resumen del semestre',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          if (percent == null)
            const Text('Aún sin clases computables')
          else ...[
            Text(
              mode == AttendanceMode.meeting
                  ? '${summary.countedAbsenceUnits} ${summary.countedAbsenceUnits == 1 ? 'falta' : 'faltas'} de ${classes(summary.scheduledUnits)}'
                  : '${units(summary.countedAbsenceUnits)} de falta sobre ${units(summary.scheduledUnits)}',
            ),
            Text('${_percent(percent)} % del semestre'),
            Text(
              summary.excessUnits > 0
                  ? 'Superaste el límite en ${units(summary.excessUnits)}.'
                  : 'Puedes faltar a ${mode == AttendanceMode.meeting ? classes(summary.remainingWholeUnits) : units(summary.remainingWholeUnits)} más.',
            ),
            Text(
              mode == AttendanceMode.meeting
                  ? '${summary.performedUnits} de ${classes(summary.scheduledUnits)} realizadas'
                  : '${units(summary.performedUnits)} de ${units(summary.scheduledUnits)} realizadas',
            ),
            const SizedBox(height: 14),
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 12,
                  child: Row(
                    children: [
                      for (final (amount, _, color) in counts)
                        if (amount > 0)
                          Expanded(
                            flex: amount,
                            child: ColoredBox(color: color),
                          ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            for (final (amount, label, color) in counts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Icon(Icons.circle, color: color, size: 12),
                    const SizedBox(width: 8),
                    Expanded(child: Text('$label: ${units(amount)}')),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Futuras: ${units(summary.futureUnits)} · Abiertas: ${units(summary.openUnits)} · Por publicar: ${units(summary.publicationPendingUnits)}',
            ),
            if (summary.excludedUnits > 0)
              Text('Canceladas o anuladas: ${units(summary.excludedUnits)}'),
          ],
          const Material(
            type: MaterialType.transparency,
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Cómo se calcula'),
              children: [
                Text(
                  'El límite inclusivo es 20 %. Las clases válidas incluyen el horario futuro y los cambios del calendario. Una falta aprobada se descuenta de las faltas y conserva la unidad programada. El resultado es orientativo.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _percent(double value) => value == value.roundToDouble()
      ? '${value.round()}'
      : value.toStringAsFixed(2);
}
