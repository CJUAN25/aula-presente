import 'package:flutter/widgets.dart';

import '../features/attendance/domain/attendance_repository.dart';

class AttendanceRepositoryScope extends InheritedWidget {
  const AttendanceRepositoryScope({
    super.key,
    required this.repository,
    required super.child,
  });

  final AttendanceRepository repository;

  static AttendanceRepository? maybeRead(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<AttendanceRepositoryScope>()
      ?.repository;

  static AttendanceRepository read(BuildContext context) {
    final repository = maybeRead(context);
    if (repository == null) {
      throw StateError('AttendanceRepositoryScope is missing.');
    }
    return repository;
  }

  @override
  bool updateShouldNotify(AttendanceRepositoryScope oldWidget) =>
      repository != oldWidget.repository;
}
