# Conjunto 11 · Asistencia con QR y Bluetooth

## Retomar aquí

> Rama `feature/conjunto-11-asistencia-qr-ble`. Base comprobada `2117ef4550215cfb1232ad9379a5fea249053e33`, cierre de C10.
> Último bloque de integración `10ad581`. `flutter build apk --debug --no-pub` compiló y `aapt` confirmó la APK 1.0.7+8. Reglas en `firestore.rules` y código en `lib/features/attendance`. Despliegue y piloto con dos Android pendientes. Próxima acción: el propietario publica `firestore.rules` y comprueba `Coinciden` con los comandos de activación.

| ID | Estado | Prueba | Evidencia |
| --- | --- | --- | --- |
| 0 | Implementado | Git y flujo existente | Árbol inicial limpio. Docente entra desde `teacher_attendance_screens.dart` a `TeacherAttendanceSessionScreen`. Estudiante entra desde `student_enrollment_screens.dart`. `FirestoreAttendanceRepository` deriva el actor de Auth. `setMeetingMark` y `setSegmentMark` actualizan fila, versión y conteo en transacción. La barrera de recepción debe estar en `finalizeSession` y las reglas de `inProgress → closing`. |
| 1 | Implementado y compilado | APK y prueba del canal Flutter con doble | Dependencias QR fijadas. Anuncio BLE de UUID de servicio de 128 bits, sin nombre ni conexión. `aapt` confirmó cámara, Bluetooth, BLE y ubicación como capacidades opcionales. |
| 2 | Implementado y probado en emulador | Prueba `C11 valida dos señales` | Ventana privada, comprobantes propios, prueba SHA-256, sello y 30 alumnos. |
| 3 | Implementado | Navegación docente y estudiante | Botón de apertura en la sesión, pantalla de proyección y botón Registrar asistencia en el detalle de la materia. |
| 4 | Implementado y probado en repositorio simulado | `C11 reanuda el sello` | Una sesión reprogramada recuperó el primer tramo presente y conservó la ausencia manual del segundo. El registro publicado quedó con 120 minutos y 60 de ausencia. |
| 5 | Verificado localmente | 401 pruebas Flutter, prueba dirigida del adaptador, 116 reglas, análisis y APK | Pendiente el piloto en dos Android. |

## Contrato de recepción y cierre

Cada sesión tiene como máximo una ventana activa mediante `qr_gate/current`, privada del propietario. Se reemplaza con ID nuevo solo al cerrar o vencer la anterior. `qr_scopes/{scope}` expone únicamente los límites del encuentro o tramo a estudiantes activos. El comprobante vive en `qr_scopes/{scope}/receipts/{uid}`. Su ID permanece estable al reabrir y el estudiante verificado puede consultar únicamente el comprobante propio. Firestore valida la matrícula y la fila canónica de la fecha efectiva. Ni el QR ni el comprobante contienen el UUID BLE en claro. Firestore recibe un hash por usuario y verifica el intervalo con la hora de servidor.

La ventana dura hasta 120 segundos. La app rota el QR cada 15 segundos y usa un reloj monotónico después de confirmar la apertura. Descuenta el tiempo de confirmación del tiempo de exhibición y respeta el fin del encuentro o tramo. Rules admite hasta ocho segundos para terminar la búsqueda BLE iniciada con el QR previo. La tolerancia nunca supera la caducidad, el cierre confirmado ni el final del tramo.

En Android 12 y posteriores el escaneo se declara con `neverForLocation` porque se usa la coincidencia del UUID para acreditar recepción de la señal. Android puede filtrar ciertos anuncios con esa opción. En Android 11 y anteriores el escaneo usa el permiso de ubicación requerido por el sistema. La aplicación no obtiene coordenadas. [Permisos Bluetooth de Android](https://developer.android.com/develop/connectivity/bluetooth/bt-permissions)

Una transacción del docente lee la marca y el comprobante vigentes. Si la marca sigue pendiente, escribe Presente en el tramo y resuelve el comprobante en la misma transacción. Una ausencia manual se conserva. Una vez resuelto, el comprobante deja de aplicarse incluso si se cambia luego la marca. El sello de finalización o anulación impide recibir o reabrir. El repositorio verifica en servidor páginas de hasta 30 comprobantes por ámbito antes de registrar el vaciado y continuar por el cierre de C8. Las reglas exigen el sello y el vaciado para pasar de una sesión en curso al cierre o anulación. El vaciado lo atestigua la aplicación docente después de leer todas las páginas. Las reglas de Firestore no enumeran subcolecciones. Un cliente C8/C10 mantiene el cierre original para una sesión sin ventana C11.

El alumno hace una lectura puntual de su comprobante, lee los límites del ámbito y realiza una transacción de recepción. El docente escucha una colección de un solo ámbito mientras proyecta. La conciliación usa lecturas puntuales de matrícula, cuenta y documentos de la transacción, sin escuchas por estudiante. El sondeo final solo consulta pendientes con el índice de campo simple de Firestore. El historial, los cálculos y el informe siguen leyendo los resultados que publica C8.

## Prueba física pendiente

Usa un docente propietario y un estudiante matriculado, dos Android y un encuentro de ensayo en curso. Instala la misma versión en ambos. El docente prepara e inicia la sesión con **Gestionar asistencia** y abre **Abrir registro con QR**. El estudiante abre **Materias → materia → Registrar asistencia → Escanear QR**.

1. Escanea cerca y al fondo del aula. Debe aparecer el comprobante del tramo y cambiar el conteo sin mostrar nombres en la proyección. Si hay proyector, duplica solo esa pantalla y revisa que el QR sea legible.
2. Escanea una foto del QR vigente desde otro lugar fuera del alcance, usando un estudiante que aún no esté registrado en ese tramo. Debe faltar la señal y quedar sin comprobante. Si se prueba desde el pasillo, anota el alcance observado.
3. Repite el registro del primero. Debe verse el comprobante existente y conservarse el conteo. Apaga Bluetooth o deniega un permiso y verifica que el docente todavía puede marcar manualmente.
4. En Lógica de 06:00 a 08:00, registra por QR el tramo 06:00–07:00 y marca ausente 07:00–08:00. Cierra y finaliza. Comprueba 60 minutos de ausencia sobre 120 registrados en el historial, Estadísticas y XLSX. Aprueba una justificación del segundo tramo y confirma que se descontó la falta sin reducir los 120 minutos.
5. Prueba cerrar y reabrir. El QR de la ventana anterior debe rechazarse en una cuenta sin comprobante. Prueba desactivar la red al cerrar, volver a conectarla y terminar el cierre. El historial académico refleja el resultado publicado por el docente.

La radio acredita recepción de una señal que puede atravesar paredes. Una retransmisión simultánea de QR y BLE o el traslado del teléfono de otra persona queda fuera de la protección de este método.

## Activación por el propietario

Desde la raíz del proyecto, publica el archivo de reglas para `aula-presente-movil-juan-2026`, base `(default)`, y comprueba que el verificador devuelva `Coinciden`. La consulta de comprobantes pendientes usa un índice de campo simple. El diff de `firestore.indexes.json` y `firebase.json` frente a C10 está vacío.

```powershell
npx.cmd --yes firebase-tools@15.36.0 deploy --only "firestore:rules" --project aula-presente-movil-juan-2026
npm.cmd exec --yes --package=firebase-tools@15.36.0 -- node tools/verificar_reglas_activas.cjs
adb devices -l
adb install -r "build\artifacts\aula-presente-c11-1.0.7+8-debug.apk"
```

Con dos teléfonos conectados, ejecuta `adb -s SERIAL install -r "build\artifacts\aula-presente-c11-1.0.7+8-debug.apk"` para cada número de serie de `adb devices -l`.

El `--dry-run` compiló las reglas sin activar la versión. La validación en esta rama fue local y sintética. `adb devices -l` mostró una lista vacía durante el desarrollo. El resultado de la prueba física queda pendiente en este seguimiento.

## Resultados de entrega

| Comprobación | Resultado |
| --- | --- |
| `flutter analyze` y `git diff --check` | Sin incidencias. |
| `flutter test --reporter expanded` | 401 aprobadas. Tras añadir la prueba del canal Android, el archivo dirigido pasó sus tres casos. |
| `firebase.cmd emulators:exec --only firestore --project demo-aula-presente-firestore-rules-tests "npm test --prefix tools/firestore_rules_tests"` | 116 aprobadas. El grupo sintético aceptó 30 comprobantes simultáneos en 604 ms. La medición cubre escrituras del emulador y excluye cámara, radio y aplicación de marcas en el teléfono. |
| `npx.cmd --yes firebase-tools@15.36.0 deploy --only "firestore:rules" --project aula-presente-movil-juan-2026 --dry-run` | Compiló el archivo final. |
| APK | `build/artifacts/aula-presente-c11-1.0.7+8-debug.apk`, 212.365.948 bytes, versión `1.0.7+8`. |
| SHA-256 de la APK | `fe7f670baa7e7a91eb9643ff89f0479e2240c0fb219fd11c00fd77b7569ab77e` |
