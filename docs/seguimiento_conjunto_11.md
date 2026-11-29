# Conjunto 11 · Asistencia con QR y Bluetooth

## Retomar aquí

> Rama `feature/conjunto-11-asistencia-qr-ble`. Base comprobada `2117ef4550215cfb1232ad9379a5fea249053e33`, cierre de C10.
> Última referencia base `2117ef4`. `flutter pub get` y la compilación Android del adaptador terminaron correctamente. El manifiesto, `AttendanceProximity.kt` y `MainActivity.kt` contienen el bloque 1. En curso: validar el protocolo, `firestore.rules` y las rutas nuevas de asistencia. Próxima acción: ejecutar las pruebas dirigidas del emulador. Piloto con dos Android pendiente.

| ID | Estado | Prueba | Evidencia |
| --- | --- | --- | --- |
| 0 | Implementado | Git y flujo existente | Árbol inicial limpio. Docente entra desde `teacher_attendance_screens.dart` a `TeacherAttendanceSessionScreen`. Estudiante entra desde `student_enrollment_screens.dart`. `FirestoreAttendanceRepository` deriva el actor de Auth. `setMeetingMark` y `setSegmentMark` actualizan fila, versión y conteo en transacción. La barrera de recepción debe estar en `finalizeSession` y las reglas de `inProgress → closing`. |
| 1 | Implementado y compilado | `flutter build apk --debug --no-pub` | Dependencias QR fijadas. Anuncio BLE clásico de UUID de servicio de 128 bits, sin nombre ni conexión. El permiso de cámara y BLE es opcional para instalar la app. No se deriva ubicación física con BLE. En Android 12+ se declara `neverForLocation`, que puede filtrar señales y requiere confirmar el anuncio en equipos reales. En Android 11 y anteriores el escaneo requiere permiso de ubicación del sistema. |
| 2 | Pendiente | Firestore Emulator | Probar ventana privada, prueba de dos señales, alcance y caducidad. |
| 3 | Pendiente | Navegación docente y estudiante | Integrar desde los accesos reales. |
| 4 | Pendiente | Cierre y recuperación | Reconciliar comprobantes y verificar que otro tramo quede intacto. |
| 5 | Pendiente | Verificación final | APK, huella, comandos y guía física. |
