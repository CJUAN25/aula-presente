# Seguimiento del conjunto 10 — estadísticas e informes

## Punto de partida

Rama `feature/conjunto-10-estadisticas-informes`, creada desde C9 `b7463c7`. El commit `4af9a67` conserva los cambios locales C9 1.0.4+5 que existían al comenzar. El propietario confirmó el conjunto 8 y los seis pasos funcionales de C10 en el TECNO. C10 queda cerrado con la evidencia descrita a continuación.

## Cierre de C10

El propietario confirmó en el TECNO los seis recorridos funcionales de C10 con las reglas de C10 activas. También informó que las reglas y los índices de C10 están publicados. En la revisión final del informe mejorado ejecutó la aplicación con `flutter run` y confirmó que la estructura nueva del Excel se entiende mejor. En la validación anterior del XLSX confirmó que los datos eran correctos. Para el informe con la nueva presentación no comunicó una comparación explícita de sus cifras con la pantalla.

La mejora revisada está en `3c0967eee5e45a5a123be7bcd9a78589a7b5e407`. Como evidencia independiente se compiló la APK de depuración **1.0.6+7** en `build/artifacts/aula-presente-c10-1.0.6+7-debug.apk`, con SHA-256 `9852fdd1e2f208d0f097d4175ae8ea90ed1af7c91cb6e61b7891fa72b76d4838`. La revisión indicada por el propietario se hizo con `flutter run`; no se atribuye esa ejecución al archivo APK compilado.

Las comprobaciones automatizadas previas incluyeron 397 pruebas Flutter y 114 pruebas de Firestore Emulator para C10. Tras la mejora del Excel pasaron cuatro pruebas dirigidas al informe, `flutter analyze` y `git diff --check`. La prueba reabrió el XLSX y comparó los datos de ensayo con los del informe de dominio. La siguiente etapa es C11, a iniciar desde el commit de cierre de esta rama.

## Validación física y mejora del Excel

El propietario confirmó que completó los seis pasos de C10 en el TECNO, incluida la exportación y apertura del XLSX, y que los datos eran correctos. También indicó que las reglas y los índices de C10 ya están publicados. Es evidencia aportada por el propietario.

El botón real de exportación conserva el alcance del curso completo y el rango seleccionado. El XLSX incorpora una hoja **Resumen** con metadatos, progreso del semestre completo y sumas del rango para estudiantes verificables. **Detalle** conserva una fila por estudiante con los indicadores del rango y la unidad en cada encabezado. Los historiales ambiguos conservan su estado y quedan fuera de las sumas verificadas. Los valores por horas son números enteros en minutos, incluso por encima de 24 horas. Se aplicaron colores, tipografía, ajuste de texto, filas alternas, filtros y encabezado inmovilizado.

Una muestra sintética anterior a la incorporación de las sumas del rango se abrió en Microsoft Excel y se inspeccionó visualmente mediante PDF. Las pruebas reabren el archivo final para comprobar cifras, fechas, tipos numéricos, modalidades por clases y por horas, un nombre largo con tildes y el formato principal. La revisión posterior del propietario con `flutter run` confirmó que la estructura nueva se entiende mejor, como se registra en el cierre.

La prueba dirigida `flutter test test/features/attendance/semester_report_test.dart` pasó con cuatro casos, `flutter analyze` no encontró incidencias y `git diff --check` pasó. Se compiló la APK de depuración `build/artifacts/aula-presente-c10-1.0.6+7-debug.apk`, versión `1.0.6+7`, SHA-256 `9852fdd1e2f208d0f097d4175ae8ea90ed1af7c91cb6e61b7891fa72b76d4838`.

## Bloque 1 — cálculo semestral

Se añadió un calculador de dominio separado del resumen operativo existente. Recibe un conjunto de ocurrencias resueltas, las identidades elegibles obtenidas de una reconstrucción completa de matrícula y los resultados publicados de una identidad. Suma encuentros o minutos del horario efectivo, excluye cancelaciones y resultados anulados, recupera la unidad al volver a publicar un resultado restaurado y usa las unidades de falta, revisión y justificación del cálculo de C8. Rechaza fechas, duraciones, identidades de curso o duplicados contradictorios en vez de completar datos supuestos. El umbral operativo actual es 20 %, comparado con aritmética entera antes de redondear. La métrica de margen indica las unidades completas hasta llegar al umbral.

En el primer avance pasaron tres pruebas dirigidas: 100 encuentros con dos faltas y cancelación, dos duraciones en minutos con justificación parcial y anulación/restauración, y total cero con límite exacto.

Antes de C10 el estudiante podía leer su proyección de calendario y sus resultados publicados. La configuración, la sesión privada y los eventos de matrícula quedaban reservados al docente. Con esos accesos faltaban la modalidad previa al primer resultado, el estado de publicación y la elegibilidad según el historial C5–C7.

## Bloque 1 — acceso y estados de C10

Las reglas agregan tres proyecciones acotadas al curso. `semester_mode/current` contiene la modalidad. `semester_sessions` contiene únicamente el estado de cada sesión y cambia junto con la transición C8. `semester_eligibility/{uid}` contiene días civiles aplicables y los marcadores de versión de la matrícula propia. El estudiante activo y verificado solo puede hacer un get de su propia elegibilidad vigente. El propietario genera las proyecciones al abrir o actualizar Estadísticas, incluida la carga inicial de cursos anteriores a C10. Las reglas comprueban modalidad y estado contra sus fuentes y rechazan la elegibilidad cuando cambia una matrícula o una vinculación. Para ese caso, el docente puede actualizar Estadísticas y el estudiante puede reintentar el resumen. Ninguna proyección registra totales ni expone marcas, nombres de compañeros o eventos administrativos.

La elegibilidad reutiliza el resolver de fechas de C8. Solo se leen eventos cuando existe un marcador de cambio o una vinculación histórica. Las autorizaciones vinculadas se consultan por páginas con el índice existente. Un historial de identidad ambiguo devuelve un resumen pendiente. El historial publicado sigue disponible. El cálculo distingue clases futuras, abiertas, realizadas y por publicar. La anulación en tránsito o completa excluye una ocurrencia y la restauración la recupera al finalizar. Se probó el umbral exacto y el margen de 18 clases sobre 100 y 17 sobre 99.

Verificación del bloque. Cuatro casos del calculador pasaron, junto con la prueba dirigida de reglas con propietario, docente ajeno, estudiante y cuenta dual. El `--dry-run` confirmó compilación. Se preservan el recorrido y las escrituras originales de C8 para las marcas y justificaciones.

## Bloque 2 — paneles conectados

Estudiante entra por **Materias → materia → Consultar asistencia**. El resumen semestral aparece primero, con desglose textual y gráfico, y el historial conserva sus solicitudes y estados. Los resultados se leen por páginas y el detalle muestra 25 por vez. Docente entra por **Cursos → curso → Gestionar asistencia**, elige su sesión y toca **Presentes**, **Ausentes** o **Sin marcar** para filtrar por nombre y tramo. El panel usa la respuesta de cada escritura local y una suscripción al documento de la sesión abierta. Un cambio externo de una sola marca consulta solo la fila afectada. Al salir, se cancela la suscripción. Los recorridos C8 siguen disponibles, incluida la publicación pendiente y la restauración.

El botón de gráfico en el detalle docente abre **Estadísticas del curso**. El progreso completo se distingue del rango elegido para el detalle. Los encuentros con sesión abren el panel original. Los filtros operan sobre una carga autorizada y completa, sin consultas por cada fila visible. Pasaron 70 pruebas dirigidas de asistencia y 26 pruebas de recorridos y casos de C10. En Windows, con repositorio en memoria y 80 estudiantes, 100 encuentros y 2.400 resultados, se midieron 246 ms al abrir y 121 ms al volver a abrir Estadísticas. La marca y actualización del conteo tardaron 105 ms sin volver a cargar la nómina. Son mediciones locales sin latencia de red.

## Bloque 3 — informe y verificación integrada

**Estadísticas del curso → Exportar informe** genera un XLSX con el curso, el período, la modalidad, el rango y las mismas cifras por estudiante que se cargaron en la vista. Android ofrece seleccionar el destino y luego abrir el archivo desde la notificación de guardado. Si hay resultados pendientes de publicación o la carga falla, el informe espera y la vista permite reintentar. Un historial ambiguo se identifica por estudiante con su estado. Una prueba reabrió el XLSX y comprobó el rango y los valores numéricos exportados.

| Comprobación | Resultado |
| --- | --- |
| `flutter analyze` | Sin incidencias. |
| Suite Flutter | 397 pruebas aprobadas, incluidos los 5 casos del calculador. |
| Firestore Emulator | 114 pruebas aprobadas, incluida la transición atómica de la restauración privada y su proyección. |
| Firebase CLI `--dry-run` | Compiló `firestore.rules` del conjunto 10. |
| APK de depuración | `build/artifacts/aula-presente-c10-1.0.5+6-debug.apk`, 167.987.834 bytes. Paquete `com.juanceron.aulapresente`, `versionName=1.0.5`, `versionCode=6`. |
| SHA-256 de la APK | `0fdee1b7c3004c3215052b45770b7ac4bf6bfc6c7283f7fc51d546c10d294fda` |

Las pruebas locales de esta etapa cubrieron texto ampliado y anchos reducidos, filtros por tramo, cifras semestrales e integridad del informe. Esta etapa se ejecutó sin un dispositivo ni un AVD conectado. La validación posterior en el TECNO fue realizada por el propietario y consta en el cierre.

## Activación y prueba inicial en el TECNO

La consulta de solo lectura en `aula-presente-movil-juan-2026`, base `(default)`, encontró el ruleset activo `469e863d-09ba-46ab-b165-be5203186f1c` de C8, con SHA-256 LF `e6fefa492bcc18e6da6415030d11adaae5eb522ab3349d5244de6f07c92de325`. Para C10, `firestore.rules` tiene SHA-256 LF `f2576373f8295c1cca6b40f18f1ef09d8314dd71df456f5a13f6758b055369e8`. C10 necesita publicar ese archivo. Usa los índices existentes y el plan Spark.

1. El propietario ejecuta en PowerShell desde la raíz del proyecto y espera el resultado `Coinciden` antes de probar los flujos de Firebase.

   ```powershell
   npx.cmd --yes firebase-tools@15.36.0 deploy --only "firestore:rules" --project aula-presente-movil-juan-2026
   npm.cmd exec --yes --package=firebase-tools@15.36.0 -- node tools/verificar_reglas_activas.cjs
   ```

2. Con el TECNO conectado por USB y la depuración autorizada, instala la APK de C10.

   ```powershell
   adb install -r "build\artifacts\aula-presente-c10-1.0.5+6-debug.apk"
   ```

3. **Docente.** Elige **Cursos → curso → Estadísticas del curso** desde el botón de gráfico. Abrir la vista prepara las proyecciones de un curso anterior a C10. Si después cambia una matrícula, pulsa actualizar en Estadísticas para recalcular su elegibilidad. En **Gestionar asistencia**, abre una clase por horas, elige el segundo tramo y marca un estudiante. Debe cambiar el conteo del segundo tramo y conservarse la marca del primero. Prueba los filtros y finaliza. El panel debe conservar las acciones de corrección y justificación e informar si queda una publicación en curso.
4. **Estudiante.** Abre **Materias → materia → Consultar asistencia**. Comprueba que el resultado propio aparezca después de publicar y que el total incluya las clases futuras aplicables. El docente cancela una clase futura. Al actualizar el resumen, baja el total y se mantienen las faltas acumuladas. Solicita justificar una ausencia de un tramo. Mientras esté pendiente, la falta cuenta. Tras la aprobación docente, baja solo la falta de ese tramo, se mantiene el total y ya no se puede reenviar esa solicitud.
5. **Docente.** Vuelve a **Estadísticas del curso**, selecciona un rango, abre el detalle de un estudiante y pulsa **Exportar informe**. Guarda y abre el XLSX en Android. Confirma curso, período, fechas y cifras del rango comparándolos con la pantalla. Registra si hubo demoras al abrir, al cambiar el filtro o al guardar una marca.

La comprobación inicial de referencias en `origin` no encontró la rama en GitHub. Después de esta entrega inicial el propietario informó que publicó la configuración de C10 y validó los seis pasos en el TECNO.
