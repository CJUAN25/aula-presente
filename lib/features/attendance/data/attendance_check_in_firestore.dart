part of 'firestore_attendance_repository.dart';

bool _resolveCheckIn(
  Transaction transaction,
  DocumentReference<Map<String, dynamic>>? receipt,
  Object? state,
  AttendanceMark mark,
) {
  if (receipt == null) return false;
  if (state != 'pending') return true;
  transaction.update(receipt, {
    'state': mark == AttendanceMark.absent ? 'manual' : 'applied',
    'processedAt': FieldValue.serverTimestamp(),
  });
  return mark != AttendanceMark.unmarked;
}

class _FirestoreCheckIn implements AttendanceCheckIn {
  _FirestoreCheckIn(this.repo);

  final FirestoreAttendanceRepository repo;
  static const _server = GetOptions(source: Source.server);

  DocumentReference<Map<String, dynamic>> _gate(
    String course,
    String occurrence,
  ) => repo._session(course, occurrence).collection('qr_gate').doc('current');

  CollectionReference<Map<String, dynamic>> _receipts(
    String course,
    String occurrence,
    String scope,
  ) => repo
      ._session(course, occurrence)
      .collection('qr_scopes')
      .doc(scope)
      .collection('receipts');

  @override
  Future<CheckInWindow> open(
    String courseId,
    String occurrence,
    String scope,
    CheckInCredentials credentials,
  ) async {
    final actor = await repo._requireTeacher();
    final session = await repo._getOwnedSession(
      courseId,
      occurrence,
      actor.uid,
    );
    final gate = _gate(courseId, occurrence);
    final segment = scope == meetingCheckInScope
        ? null
        : await repo._segments(courseId, occurrence).doc(scope).get(_server);
    final bounds = {
      'startMinute':
          segment?.data()?['startMinute'] as int? ?? session.startMinute,
      'endMinute': segment?.data()?['endMinute'] as int? ?? session.endMinute,
    };
    try {
      await repo._firestore.runTransaction((transaction) async {
        final previous = (await transaction.get(gate)).data();
        repo._requireSameUser(actor.uid);
        if (previous?['state'] == 'sealing' ||
            previous?['state'] == 'drained') {
          throw const AttendanceFailure(
            AttendanceFailureKind.invalidTransition,
            message: 'La sesión ya está en finalización.',
          );
        }
        transaction.set(gate, {
          'id': credentials.id,
          'scope': scope,
          'uuid': credentials.signal,
          'secrets': credentials.secrets,
          'openedAt': FieldValue.serverTimestamp(),
          'state': 'open',
        });
        transaction.set(
          repo
              ._session(courseId, occurrence)
              .collection('qr_scopes')
              .doc(scope),
          bounds,
        );
      });
      final data = (await gate.get(_server)).data();
      if (data?['id'] != credentials.id || data?['state'] != 'open') {
        throw const AttendanceFailure(AttendanceFailureKind.staleSession);
      }
      return CheckInWindow(
        openedAt: (data!['openedAt'] as Timestamp).toDate(),
        startMinute: bounds['startMinute']!,
        endMinute: bounds['endMinute']!,
      );
    } catch (_) {
      try {
        await close(courseId, occurrence, credentials.id);
      } catch (_) {
        /* Server expiry still applies. */
      }
      rethrow;
    }
  }

  @override
  Future<bool> isOpen(String courseId, String occurrence, String window) async {
    final gate = (await _gate(courseId, occurrence).get(_server)).data();
    return gate?['id'] == window && gate?['state'] == 'open';
  }

  @override
  Future<void> close(String courseId, String occurrence, String window) async {
    final gate = _gate(courseId, occurrence);
    await repo._firestore.runTransaction((transaction) async {
      final current = (await transaction.get(gate)).data();
      if (current?['id'] == window && current?['state'] == 'open') {
        transaction.update(gate, {'state': 'closed'});
      }
    });
  }

  @override
  Stream<int> watch(String courseId, String occurrence, String scope) async* {
    final collection = _receipts(courseId, occurrence, scope);
    final processed = <String>{};
    await for (final snapshot in collection.snapshots(
      includeMetadataChanges: true,
    )) {
      if (snapshot.metadata.isFromCache) continue;
      for (final item in snapshot.docs) {
        if (item.data()['state'] == 'pending' && processed.add(item.id)) {
          await _apply(courseId, occurrence, scope, collection.doc(item.id));
        }
      }
      yield snapshot.docs
          .where((item) => item.data()['state'] == 'applied')
          .length;
    }
  }

  @override
  Future<CheckInReceipt?> findReceipt(AttendanceQr qr) async {
    final uid = repo._auth.currentUser?.uid;
    if (uid == null) {
      throw const AttendanceFailure(AttendanceFailureKind.unauthenticated);
    }
    final snapshot = await _receipts(
      qr.courseId,
      qr.occurrenceId,
      qr.scope,
    ).doc(uid).get(_server);
    repo._requireSameUser(uid);
    return _parseReceipt(snapshot.data());
  }

  CheckInReceipt? _parseReceipt(Map<String, dynamic>? data) => data == null
      ? null
      : CheckInReceipt(
          data['startMinute'] as int,
          data['endMinute'] as int,
          data['state'] as String,
        );

  @override
  Stream<CheckInReceipt> observeReceipt(AttendanceQr qr) async* {
    final uid = repo._auth.currentUser?.uid;
    if (uid == null) return;
    await for (final snapshot in _receipts(
      qr.courseId,
      qr.occurrenceId,
      qr.scope,
    ).doc(uid).snapshots(includeMetadataChanges: true)) {
      repo._requireSameUser(uid);
      if (snapshot.metadata.isFromCache) continue;
      final receipt = _parseReceipt(snapshot.data());
      if (receipt != null) yield receipt;
    }
  }

  @override
  Future<CheckInReceipt> submit(AttendanceQr qr, String signal) async {
    final uid = repo._auth.currentUser?.uid;
    if (uid == null) {
      throw const AttendanceFailure(AttendanceFailureKind.unauthenticated);
    }
    if (checkInHash(signal) != qr.signalHash) throw const FormatException();
    final ref = _receipts(qr.courseId, qr.occurrenceId, qr.scope).doc(uid);
    // The request contains only evidence. Rules take the canonical bounds from
    // the window metadata, which is independently validated against the session.
    final details =
        (await repo
                ._session(qr.courseId, qr.occurrenceId)
                .collection('qr_scopes')
                .doc(qr.scope)
                .get(_server))
            .data();
    if (details == null) {
      throw const AttendanceFailure(AttendanceFailureKind.invalidTransition);
    }
    return repo._firestore.runTransaction((transaction) async {
      final existing = _parseReceipt((await transaction.get(ref)).data());
      repo._requireSameUser(uid);
      if (existing != null) return existing;
      final start = details['startMinute'] as int;
      final end = details['endMinute'] as int;
      transaction.set(ref, {
        'windowId': qr.windowId,
        'slot': qr.slot,
        'proof': qr.proof(uid, signal),
        'receivedAt': FieldValue.serverTimestamp(),
        'state': 'pending',
        'startMinute': start,
        'endMinute': end,
      });
      return CheckInReceipt(start, end, 'pending');
    });
  }

  Future<void> _apply(
    String course,
    String occurrence,
    String scope,
    DocumentReference<Map<String, dynamic>> receipt,
  ) async {
    final enrollment =
        (await repo._firestore
                .collection('courses')
                .doc(course)
                .collection('enrollments')
                .doc(receipt.id)
                .get(_server))
            .data();
    final rosterEntryId =
        enrollment?['rosterEntryId'] as String? ?? 'legacy:${receipt.id}';
    if (scope == meetingCheckInScope) {
      await repo.setMeetingMark(
        courseId: course,
        occurrenceId: occurrence,
        rosterEntryId: rosterEntryId,
        mark: AttendanceMark.present,
        checkInReceipt: receipt,
      );
    } else {
      await repo.setSegmentMark(
        courseId: course,
        occurrenceId: occurrence,
        rosterEntryId: rosterEntryId,
        segmentId: scope,
        mark: AttendanceMark.present,
        checkInReceipt: receipt,
      );
    }
  }

  Future<bool> sealAndReconcile(AttendanceSession session) async {
    final course = session.courseId;
    final occurrence = session.occurrenceId;
    final gate = _gate(course, occurrence);
    final id = await repo._firestore.runTransaction((transaction) async {
      final data = (await transaction.get(gate)).data();
      if (data == null || data['state'] == 'drained') return null;
      if (data['state'] != 'sealing') {
        transaction.update(gate, {'state': 'sealing'});
      }
      return data['id'] as String;
    });
    if (id == null) return false;
    await _drainPending(session);
    await repo._firestore.runTransaction((transaction) async {
      final data = (await transaction.get(gate)).data();
      if (data?['id'] != id) {
        throw const AttendanceFailure(AttendanceFailureKind.staleSession);
      }
      if (data?['state'] == 'sealing') {
        transaction.update(gate, {'state': 'drained'});
      }
    });
    return true;
  }

  @override
  Future<void> recover(String courseId, String occurrence) async {
    final gate = (await _gate(courseId, occurrence).get(_server)).data();
    if (gate == null || gate['state'] == 'drained') return;
    final actor = await repo._requireTeacher();
    final session = await repo._getOwnedSession(
      courseId,
      occurrence,
      actor.uid,
    );
    if (session.status == AttendanceSessionStatus.inProgress) {
      await _drainPending(session);
    }
  }

  Future<void> _drainPending(AttendanceSession session) async {
    final course = session.courseId;
    final occurrence = session.occurrenceId;
    final scopes = session.mode == AttendanceMode.meeting
        ? [meetingCheckInScope]
        : session.segmentIds;
    for (final scope in scopes) {
      final receipts = _receipts(course, occurrence, scope);
      final query = receipts.where('state', isEqualTo: 'pending').limit(30);
      while (true) {
        final page = await query.get(_server);
        if (page.docs.isEmpty) break;
        for (final receipt in page.docs) {
          await _apply(course, occurrence, scope, receipts.doc(receipt.id));
        }
      }
    }
  }
}
