import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../courses/domain/course.dart';
import '../../courses/presentation/course_presentation_components.dart';
import '../data/android_attendance_proximity.dart';
import '../domain/attendance_check_in.dart';
import 'attendance_presentation_components.dart';

String _formatWindow(int start, int end) =>
    '${attendanceTimeLabel(start)}–${attendanceTimeLabel(end)}';

String _feedback(Object error, {required bool teacher}) => switch (error) {
  PlatformException(code: 'permission') =>
    'Concede los permisos en Ajustes para usar el registro por QR.',
  PlatformException(code: 'bluetooth') =>
    'Activa Bluetooth e inténtalo de nuevo.',
  PlatformException(code: 'signal') =>
    'No se encontró la señal del aula. Acércate y escanea el QR actual.',
  PlatformException(code: 'unsupported') =>
    'Este dispositivo no admite el registro por QR.',
  PlatformException() =>
    'Los dispositivos cercanos no están disponibles. Inténtalo de nuevo.',
  FirebaseException(code: 'permission-denied') =>
    teacher
        ? 'No se pudo abrir. Revisa que el tramo esté en curso y que no haya otra ventana vigente.'
        : 'El código ya no es válido o tu matrícula no aplica. Consulta con tu docente.',
  _ => 'No se pudo confirmar la operación. Revisa la conexión e inténtalo de nuevo.',
};

class TeacherCheckInScreen extends StatefulWidget {
  const TeacherCheckInScreen({
    super.key,
    required this.course,
    required this.occurrence,
    required this.scope,
    required this.repository,
    this.radio = const AndroidAttendanceProximity(),
  });

  final Course course;
  final String occurrence;
  final String scope;
  final AttendanceCheckIn repository;
  final AttendanceProximity radio;

  @override
  State<TeacherCheckInScreen> createState() => _TeacherCheckInScreenState();
}

class _TeacherCheckInScreenState extends State<TeacherCheckInScreen>
    with WidgetsBindingObserver {
  CheckInCredentials? _credentials;
  CheckInWindow? _window;
  final _clock = Stopwatch();
  Timer? _timer;
  int _displaySeconds = checkInWindowSeconds;
  StreamSubscription<int>? _receipts;
  bool _busy = false;
  bool _show = false;
  bool _background = false;
  bool _closingPending = false;
  int _count = 0;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_open());
    });
  }

  void _change(VoidCallback callback) {
    if (mounted) setState(callback);
  }

  Future<void> _open() async {
    if (_busy || _credentials != null) return;
    final credentials = CheckInCredentials.generate();
    _change(() {
      _busy = true;
      _message = null;
      _count = 0;
    });
    try {
      await widget.radio.prepare(teacher: true);
      if (!mounted) return;
      _credentials = credentials;
      final openingRequest = Stopwatch()..start();
      final window = await widget.repository.open(
        widget.course.id,
        widget.occurrence,
        widget.scope,
        credentials,
      );
      if (!mounted) {
        await widget.repository.close(
          widget.course.id,
          widget.occurrence,
          credentials.id,
        );
        return;
      }
      _window = window;
      final bogotaOpening = window.openedAt.toUtc().subtract(
        const Duration(hours: 5),
      );
      final end = DateTime.utc(
        bogotaOpening.year,
        bogotaOpening.month,
        bogotaOpening.day,
        0,
        window.endMinute,
      );
      final maxSeconds = end.difference(bogotaOpening).inSeconds;
      _displaySeconds =
          ((maxSeconds < checkInWindowSeconds
                      ? maxSeconds
                      : checkInWindowSeconds) -
                  (openingRequest.elapsedMilliseconds / 1000).ceil())
              .clamp(0, checkInWindowSeconds);
      _clock
        ..reset()
        ..start();
      _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (_clock.elapsed.inSeconds >= _displaySeconds) {
          if (!_busy && !_closingPending) unawaited(_close());
        } else if (_show) {
          _change(() {});
        }
      });
      _receipts = widget.repository
          .watch(widget.course.id, widget.occurrence, widget.scope)
          .listen(
            (value) => _change(() => _count = value),
            onError: (Object error) => _change(
              () => _message = 'El conteo perdió la conexión. Los registros recibidos se recuperan al cerrar la asistencia.',
            ),
          );
      if (!_background) {
        await widget.radio.advertise(credentials.signal);
        _change(() => _show = !_background);
      }
    } catch (error) {
      if (_credentials != null) await _close();
      _change(() {
        if (!_closingPending) _message = _feedback(error, teacher: true);
      });
    } finally {
      _change(() => _busy = false);
    }
  }

  Future<void> _close() async {
    final id = _credentials?.id;
    if (id == null) return;
    _change(() {
      _show = false;
      _busy = true;
      _message = null;
    });
    _timer?.cancel();
    _clock.stop();
    unawaited(_receipts?.cancel());
    _receipts = null;
    try {
      await widget.radio.stop();
    } catch (_) {
      /* Native pause also stops radio. */
    }
    try {
      await widget.repository.close(widget.course.id, widget.occurrence, id);
      _change(() {
        _credentials = null;
        _window = null;
        _closingPending = false;
        _message = 'Registro QR cerrado';
      });
    } catch (_) {
      _change(() {
        _closingPending = true;
        _message = 'Cierre pendiente de confirmar';
      });
    } finally {
      _change(() => _busy = false);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _background = true;
      _change(() => _show = false);
    } else if (state == AppLifecycleState.resumed) {
      _background = false;
      if (_window != null && !_busy && !_closingPending) unawaited(_resume());
    }
  }

  Future<void> _resume() async {
    final credentials = _credentials!;
    _change(() => _busy = true);
    try {
      if (_clock.elapsed.inSeconds >= _displaySeconds ||
          !await widget.repository.isOpen(
            widget.course.id,
            widget.occurrence,
            credentials.id,
          )) {
        await _close();
        return;
      }
      if (_background || !mounted) return;
      await widget.radio.advertise(credentials.signal);
      _change(() => _show = !_background);
    } catch (_) {
      await _close();
    } finally {
      _change(() => _busy = false);
    }
  }

  Future<void> _abandon() async {
    try {
      await widget.radio.stop();
    } catch (_) {}
    final id = _credentials?.id;
    if (id != null) {
      try {
        await widget.repository.close(widget.course.id, widget.occurrence, id);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    unawaited(_receipts?.cancel());
    unawaited(_abandon());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final elapsed = _clock.elapsed.inSeconds;
    final slot = elapsed ~/ checkInSlotSeconds;
    final credentials = _credentials;
    final window = _window;
    return Scaffold(
      appBar: AppBar(title: const Text('Registro con QR')),
      body: CourseContent(
        children: [
          CoursePageHeading(
            title: widget.course.subject,
            description: window == null
                ? null
                : _formatWindow(window.startMinute, window.endMinute),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_message != null)
            Padding(padding: const EdgeInsets.all(12), child: Text(_message!)),
          if (_show &&
              credentials != null &&
              elapsed < _displaySeconds &&
              slot < checkInSlotCount) ...[
            Text(
              '${_displaySeconds - elapsed} s restantes · $_count registros por QR',
            ),
            const SizedBox(height: 16),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: QrImageView(
                  data: AttendanceQr(
                    courseId: widget.course.id,
                    occurrenceId: widget.occurrence,
                    scope: widget.scope,
                    windowId: credentials.id,
                    slot: slot,
                    opticalSecret: credentials.secrets[slot],
                    signalHash: checkInHash(credentials.signal),
                  ).encode(),
                  backgroundColor: Colors.white,
                  padding: const EdgeInsets.all(20),
                  semanticsLabel: 'Código QR de asistencia',
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (credentials != null)
            CoursePrimaryButton(
              label: _closingPending
                  ? 'Confirmar cierre'
                  : 'Cerrar registro QR',
              onPressed: _busy ? null : _close,
            )
          else
            CoursePrimaryButton(
              label: 'Abrir registro con QR',
              onPressed: _busy ? null : _open,
            ),
        ],
      ),
    );
  }
}

class StudentCheckInScreen extends StatefulWidget {
  const StudentCheckInScreen({
    super.key,
    required this.course,
    required this.repository,
    this.radio = const AndroidAttendanceProximity(),
  });

  final Course course;
  final AttendanceCheckIn repository;
  final AttendanceProximity radio;

  @override
  State<StudentCheckInScreen> createState() => _StudentCheckInScreenState();
}

class _StudentCheckInScreenState extends State<StudentCheckInScreen>
    with WidgetsBindingObserver {
  final _camera = MobileScannerController(
    autoStart: false,
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.normal,
  );
  bool _enabled = false;
  bool _busy = false;
  bool _background = false;
  String _message =
      'Usamos la cámara para leer el QR y Bluetooth para buscar la señal del aula.';
  String? _lastCode;
  AttendanceQr? _unconfirmed;
  StreamSubscription<CheckInReceipt>? _receiptListener;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _status(String value) {
    if (mounted) setState(() => _message = value);
  }

  Future<void> _start() async {
    if (_busy || _enabled) return;
    _busy = true;
    try {
      await widget.radio.prepare(teacher: false);
      if (!mounted) return;
      setState(() => _enabled = true);
      _status('Apunta al QR que muestra el docente.');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_background && _enabled) unawaited(_startCamera());
      });
    } catch (error) {
      _status(_feedback(error, teacher: false));
    } finally {
      _busy = false;
    }
  }

  Future<void> _startCamera() async {
    try {
      await _camera.start();
    } catch (_) {
      _status('La cámara no está disponible. Revisa los permisos.');
    }
  }

  void _read(BarcodeCapture capture) {
    if (_busy || !_enabled || _background) return;
    for (final barcode in capture.barcodes) {
      final code = barcode.rawValue;
      if (code == null || code == _lastCode) continue;
      final qr = AttendanceQr.parse(code, widget.course.id);
      if (qr == null) {
        _status('Usa un QR de Aula Presente para esta materia.');
        continue;
      }
      _lastCode = code;
      unawaited(_register(qr));
      return;
    }
  }

  void _received(
    AttendanceQr qr,
    CheckInReceipt receipt, {
    required bool duplicate,
  }) {
    _unconfirmed = null;
    _status(
      receipt.state == 'manual'
          ? 'Consulta la marca con tu docente'
          : '${duplicate ? 'Ya registrado' : 'Registro recibido'} · ${_formatWindow(receipt.startMinute, receipt.endMinute)}',
    );
    if (mounted) setState(() => _enabled = false);
    unawaited(_camera.stop());
    if (receipt.state == 'pending') {
      unawaited(_receiptListener?.cancel());
      _receiptListener = widget.repository.observeReceipt(qr).listen((update) {
        if (update.state == 'manual') {
          _status('Consulta la marca con tu docente');
        }
        if (update.state != 'pending') unawaited(_receiptListener?.cancel());
      }, onError: (Object _) {});
    }
  }

  Future<void> _register(AttendanceQr qr) async {
    _busy = true;
    try {
      if (await _recover()) return;
      final existing = await widget.repository.findReceipt(qr);
      if (!mounted || _background) return;
      if (existing != null) {
        _received(qr, existing, duplicate: true);
        return;
      }
      _status('Buscando señal del aula');
      final signal = await widget.radio.find(qr.signalHash);
      if (!mounted || _background) return;
      _status('Confirmando asistencia');
      _unconfirmed = qr;
      final receipt = await widget.repository.submit(qr, signal);
      if (mounted) _received(qr, receipt, duplicate: false);
    } catch (error) {
      if (_unconfirmed != null) {
        try {
          if (await _recover()) return;
        } catch (_) {
          _status(
            'Envío pendiente de confirmar. Pulsa Comprobar registro al recuperar la conexión.',
          );
          return;
        }
      }
      _status(_feedback(error, teacher: false));
    } finally {
      _busy = false;
      if (mounted) setState(() {});
    }
  }

  Future<bool> _recover() async {
    final qr = _unconfirmed;
    if (qr == null) return false;
    final existing = await widget.repository.findReceipt(qr);
    _unconfirmed = null;
    if (existing == null) return false;
    if (mounted) _received(qr, existing, duplicate: true);
    return true;
  }

  Future<void> _retry() async {
    _busy = true;
    try {
      if (!await _recover()) _status('Escanea el QR actual del docente.');
    } catch (_) {
      _status('Todavía no se pudo confirmar el registro.');
    } finally {
      _busy = false;
      _lastCode = null;
      if (mounted) setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _background = true;
      if (_enabled) unawaited(_camera.stop());
    } else if (state == AppLifecycleState.resumed) {
      _background = false;
      if (_enabled) unawaited(_startCamera());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_receiptListener?.cancel());
    unawaited(_camera.dispose());
    unawaited(widget.radio.stop().catchError((Object _) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Registrar asistencia')),
    body: CourseContent(
      children: [
        CoursePageHeading(title: widget.course.subject),
        Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(_message),
          ),
        ),
        if (_enabled) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: AspectRatio(
              aspectRatio: 1,
              child: MobileScanner(
                controller: _camera,
                onDetect: _read,
                errorBuilder: (_, _) =>
                    const Center(child: Text('La cámara no está disponible.')),
              ),
            ),
          ),
          if (_lastCode != null)
            CourseSecondaryButton(
              label: _unconfirmed == null
                  ? 'Escanear de nuevo'
                  : 'Comprobar registro',
              onPressed: _busy ? null : _retry,
            ),
        ] else
          CoursePrimaryButton(
            label: 'Escanear QR',
            onPressed: _busy ? null : _start,
          ),
      ],
    ),
  );
}
