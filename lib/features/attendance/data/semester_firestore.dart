part of 'firestore_attendance_repository.dart';

extension _SemesterFirestore on FirestoreAttendanceRepository {
  DocumentReference<Map<String, dynamic>> _semesterMode(String courseId) =>
      _course(courseId).collection('semester_mode').doc('current');

  CollectionReference<Map<String, dynamic>> _semesterSessions(
    String courseId,
  ) => _course(courseId).collection('semester_sessions');

  CollectionReference<Map<String, dynamic>> _semesterEligibility(
    String courseId,
  ) => _course(courseId).collection('semester_eligibility');

  Stream<AttendanceSession> _watchSemesterSession(
    String courseId,
    String occurrenceId,
  ) async* {
    final uid = _auth.currentUser?.uid;
    if (uid == null) {
      throw const AttendanceFailure(AttendanceFailureKind.unauthenticated);
    }
    yield* _session(courseId, occurrenceId)
        .snapshots()
        .where((doc) => !doc.metadata.isFromCache && doc.exists)
        .map((doc) {
          _requireSameUser(uid);
          return AttendanceFirestoreCodec.sessionFromMap(
            doc.data()!,
            expectedCourseId: courseId,
            expectedOccurrenceId: occurrenceId,
          );
        });
  }

  List<AttendanceOccurrence> _semesterOccurrences(
    Course course,
    List<AttendanceCalendarChange> changes,
  ) => AttendanceOccurrenceResolver.resolve(
    courseId: course.id,
    plannedMeetings: generatePlannedMeetings(
      courseId: course.id,
      schedule: course.schedule,
    ),
    changes: changes,
  );

  Future<SemesterAttendance?> _readStudentSemester(
    Course course,
    List<AttendanceRecord> records,
  ) async {
    final actor = await _requireStudent();
    const server = GetOptions(source: Source.server);
    final id = course.id;
    final modeRead = _semesterMode(id).get(server);
    final datesRead = _semesterEligibility(id).doc(actor.uid).get(server);
    final sessionsRead = _semesterSessions(id).get(server);
    final changesRead = listCalendarChanges(courseId: id, forStudent: true);
    // Attach handlers together so failures from concurrent requests surface
    // through the same refresh and leave the published history available.
    await Future.wait<Object>([modeRead, datesRead, sessionsRead, changesRead]);
    _requireSameUser(actor.uid);
    final eligibility = (await datesRead).data()?['dates'] as List<dynamic>?;
    final mode = (await modeRead).data()?['mode'] as String?;
    if (mode == null || eligibility == null) return null;
    final statuses = {
      for (final doc in (await sessionsRead).docs)
        doc.id: AttendanceSessionStatus.fromValue(
          doc.data()['status'] as String,
        ),
    };
    return SemesterAttendance(
      courseId: id,
      mode: AttendanceMode.fromValue(mode),
      occurrences: _semesterOccurrences(course, await changesRead),
      statuses: statuses,
      students: [
        SemesterStudent(
          name: '',
          dates: eligibility.map((value) {
            return AcademicDate.fromDateTime(DateTime.parse(value as String));
          }).toSet(),
          records: records,
        ),
      ],
      readAt: DateTime.now(),
    );
  }

  Future<SemesterAttendance?> _readTeacherSemester(Course course) async {
    final actor = await _requireTeacher();
    final id = course.id;
    await _requireOwnedCourse(id, actor.uid);
    final trace = AttendanceOperationTrace(
      'estadisticas_semestre',
      onTiming: onTiming,
    );
    trace.start('cargar curso');
    try {
      final configRead = getConfig(courseId: id);
      final changesRead = listCalendarChanges(courseId: id);
      final sessionRead = listSessions(
        courseId: id,
        from: course.schedule.startDate,
        to: course.schedule.endDate,
      );
      final inputRead = _loadRosterInputs(id, actor.uid, forSemester: true);
      final recordsRead = _semesterPublished(id, actor.uid);
      await Future.wait<Object?>([
        configRead,
        changesRead,
        sessionRead,
        inputRead,
        recordsRead,
      ]);
      final config = await configRead;
      if (config == null) return null;
      final occurrences = _semesterOccurrences(course, await changesRead);
      final sessions = await sessionRead;
      final statuses = {
        for (final session in sessions) session.occurrenceId: session.status,
      };
      final source = await inputRead;
      final records = await recordsRead;
      final recordsByIdentity = <String, List<AttendanceRecord>>{};
      final publishedCount = <String, int>{};
      for (final record in records) {
        (recordsByIdentity[record.rosterEntryId] ??= []).add(record);
        if (record.result != AttendanceSessionResult.voided) {
          publishedCount.update(
            record.sessionId,
            (total) => total + 1,
            ifAbsent: () => 1,
          );
        }
      }
      final students = <SemesterStudent>[];
      final eligibility = <String, Map<String, dynamic>>{};
      for (final row in [
        ...source.snapshot.activeEnrollments,
        ...source.snapshot.withdrawnEnrollments,
      ]) {
        final link = source.linkedAuthorizationsByStudentUid[row.studentUid];
        final dates = _semesterDates(course, row, source, link);
        final identity = _rosterIdentity(row, row.studentUid);
        students.add(
          SemesterStudent(
            name: row.name,
            dates: dates,
            records: recordsByIdentity.remove(identity) ?? const [],
          ),
        );
        eligibility[row.studentUid] = {
          'dates': dates?.map((day) => day.isoDate).toList(),
          'event': row.lastStatusEventId,
          'link': link?.lastEventId,
        };
      }
      // Preserve results of historical provisional identities without guessing
      // their membership or assigning those marks to a different person.
      for (final rows in recordsByIdentity.values) {
        students.add(
          SemesterStudent(
            name: 'Matrícula histórica sin verificar',
            dates: null,
            records: rows,
          ),
        );
      }
      students.sort(
        (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      );
      await _syncSemester(id, config.mode, statuses, eligibility, actor.uid);
      return SemesterAttendance(
        courseId: id,
        mode: config.mode,
        occurrences: occurrences,
        statuses: statuses,
        students: students,
        readAt: DateTime.now(),
        publicationIncomplete: sessions.any(
          (session) =>
              session.status == AttendanceSessionStatus.closing ||
              session.status == AttendanceSessionStatus.voiding ||
              session.status == AttendanceSessionStatus.restoring ||
              (session.status == AttendanceSessionStatus.finalized &&
                  (publishedCount[session.occurrenceId] ?? 0) !=
                      session.rosterCount),
        ),
      );
    } finally {
      trace.finish();
    }
  }

  Set<AcademicDate>? _semesterDates(
    Course course,
    Enrollment row,
    _RosterBuildInput source,
    PendingEnrollment? link,
  ) {
    final snapshot = CourseRosterSnapshot(
      activeEnrollments: row.status == 'active' ? [row] : [],
      withdrawnEnrollments: row.status == 'withdrawn' ? [row] : [],
      pendingEnrollments: [],
      withdrawnPendingEnrollments: [],
      complete: true,
    );
    try {
      final dates = <AcademicDate>{};
      for (
        var date = course.schedule.startDate;
        date.compareTo(course.schedule.endDate) <= 0;
        date = date.addDays(1)
      ) {
        final resolved = AttendanceRosterResolver.resolveForDate(
          snapshot: snapshot,
          enrollmentEventsByStudentUid: source.enrollmentEventsByStudentUid,
          pendingEventsByEmail: source.pendingEventsByEmail,
          linkedAuthorizationsByStudentUid: link == null
              ? {}
              : {row.studentUid: link},
          effectiveDate: date,
        );
        if (resolved.issues.isNotEmpty) return null;
        if (resolved.entries.isNotEmpty) dates.add(date);
      }
      return dates;
    } on AttendanceRosterResolutionFailure {
      return null;
    }
  }

  Future<Map<String, PendingEnrollment>> _semesterLinked(
    String courseId,
    String uid,
  ) async {
    final linked = <String, PendingEnrollment>{};
    PendingEnrollmentCursor? cursor;
    do {
      final page = await _enrollments.listCoursePendingEnrollments(
        courseId: courseId,
        status: 'linked',
        cursor: cursor,
        pageSize: FirestoreAttendanceRepository._pageSize,
      );
      _requireSameUser(uid);
      for (final row in page.items) {
        linked[row.email] = row;
      }
      cursor = page.nextCursor;
    } while (cursor != null);
    return linked;
  }

  Future<List<AttendanceRecord>> _semesterPublished(
    String courseId,
    String uid,
  ) async {
    final collection = _records(courseId);
    final records = <AttendanceRecord>[];
    final query = collection
        .where('visibility', isEqualTo: 'published')
        .orderBy(FieldPath.documentId)
        .limit(FirestoreAttendanceRepository._pageSize);
    QueryDocumentSnapshot<Map<String, dynamic>>? cursor;
    do {
      final page =
          await (cursor == null ? query : query.startAfterDocument(cursor)).get(
            const GetOptions(source: Source.server),
          );
      _requireSameUser(uid);
      for (final doc in page.docs) {
        records.add(
          AttendanceFirestoreCodec.recordFromMap(
            doc.data(),
            expectedCourseId: courseId,
            expectedRecordId: doc.id,
          ),
        );
      }
      cursor = page.docs.length == FirestoreAttendanceRepository._pageSize
          ? page.docs.last
          : null;
    } while (cursor != null);
    return records;
  }

  Future<void> _syncSemester(
    String id,
    AttendanceMode mode,
    Map<String, AttendanceSessionStatus> statuses,
    Map<String, Map<String, dynamic>> eligibility,
    String uid,
  ) async {
    const server = GetOptions(source: Source.server);
    final modeRef = _semesterMode(id);
    final stateRef = _semesterSessions(id);
    final rowRef = _semesterEligibility(id);
    final modeRead = modeRef.get(server);
    final stateRead = stateRef.get(server);
    final rowRead = rowRef.get(server);
    await Future.wait<Object>([modeRead, stateRead, rowRead]);
    _requireSameUser(uid);
    final states = {
      for (final doc in (await stateRead).docs) doc.id: doc.data()['status'],
    };
    final rows = {for (final doc in (await rowRead).docs) doc.id: doc.data()};
    final changes =
        <(DocumentReference<Map<String, dynamic>>, Map<String, dynamic>)>[
          if ((await modeRead).data()?['mode'] != mode.value)
            (modeRef, {'mode': mode.value}),
          for (final entry in statuses.entries)
            if (states[entry.key] != entry.value.value)
              (stateRef.doc(entry.key), {'status': entry.value.value}),
          for (final entry in eligibility.entries)
            if (rows[entry.key] == null ||
                rows[entry.key]!['event'] != entry.value['event'] ||
                rows[entry.key]!['link'] != entry.value['link'] ||
                !listEquals(
                  rows[entry.key]!['dates'] as List?,
                  entry.value['dates'] as List?,
                ))
              (rowRef.doc(entry.key), entry.value),
        ];
    await _readInParallel(changes, (change) async {
      _requireSameUser(uid);
      await change.$1.set(change.$2);
    });
    _requireSameUser(uid);
  }
}
