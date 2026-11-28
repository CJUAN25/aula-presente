# Seguimiento del conjunto 10 — estadísticas e informes

## Punto de partida

Rama `feature/conjunto-10-estadisticas-informes`, creada desde C9 `b7463c7`. El commit `4af9a67` conserva los cambios locales C9 1.0.4+5 que existían al comenzar. El propietario confirmó el conjunto 8 en el TECNO. C10 sigue en desarrollo.

## Bloque 1 — cálculo semestral

Se añadió un calculador de dominio separado del resumen operativo existente. Recibe un conjunto de ocurrencias resueltas, las identidades elegibles obtenidas de una reconstrucción completa de matrícula y los resultados publicados de una identidad. Suma encuentros o minutos del horario efectivo, excluye cancelaciones y resultados anulados, recupera la unidad al volver a publicar un resultado restaurado y usa las unidades de falta, revisión y justificación del cálculo de C8. Rechaza fechas, duraciones, identidades de curso o duplicados contradictorios en vez de completar datos supuestos. El umbral operativo actual es 20 %, comparado con aritmética entera antes de redondear. La métrica de margen indica las unidades completas hasta llegar al umbral.

Pasaron tres pruebas dirigidas: 100 encuentros con dos faltas y cancelación, dos duraciones en minutos con justificación parcial y anulación/restauración, y total cero con límite exacto. El calculador todavía requiere pruebas de identidad histórica, reprogramación y decisiones rechazadas, así como distinguir futuro de publicación pendiente.

La elegibilidad debe proceder del historial completo C5–C7 y del resolver C8. Para un historial incompleto o ambiguo se debe indicar que no es posible calcularlo, sin inventar fecha de ingreso o reincorporación. El estudiante puede leer su proyección de calendario, pero actualmente `getConfig`, la lista de sesiones y los eventos de matrícula exigen docente. Esto impide determinar con los accesos existentes la modalidad antes del primer resultado, el estado de publicación de cada sesión o la elegibilidad histórica completa del estudiante. Será necesario diseñar y probar una proyección o permisos mínimos antes de integrar cifras confiables.

## Bloque 1 — acceso y estados de C10

Las reglas agregan tres proyecciones acotadas al curso. `semester_mode/current` contiene la modalidad. `semester_sessions` contiene únicamente el estado de cada sesión y cambia junto con la transición C8. `semester_eligibility/{uid}` contiene días civiles aplicables y los marcadores de versión de la matrícula propia. El estudiante activo y verificado solo puede hacer un get de su propia elegibilidad vigente. El propietario genera las proyecciones al abrir o actualizar Estadísticas, incluida la carga inicial de cursos anteriores a C10. Las reglas comprueban modalidad y estado contra sus fuentes y rechazan la elegibilidad cuando cambia una matrícula o una vinculación. Para ese caso, el docente puede actualizar Estadísticas y el estudiante puede reintentar el resumen. Ninguna proyección registra totales ni expone marcas, nombres de compañeros o eventos administrativos.

La elegibilidad reutiliza el resolver de fechas de C8. Solo se leen eventos cuando existe un marcador de cambio o una vinculación histórica. Las autorizaciones vinculadas se consultan por páginas con el índice existente. Un historial de identidad ambiguo devuelve un resumen pendiente. El historial publicado sigue disponible. El cálculo distingue clases futuras, abiertas, realizadas y por publicar. La anulación en tránsito o completa excluye una ocurrencia y la restauración la recupera al finalizar. Se probó el umbral exacto y el margen de 18 clases sobre 100 y 17 sobre 99.

Verificación del bloque. Cuatro casos del calculador pasaron, junto con la prueba dirigida de reglas con propietario, docente ajeno, estudiante y cuenta dual. El `--dry-run` confirmó compilación. Se preservan el recorrido y las escrituras originales de C8 para las marcas y justificaciones.

## Bloque 2 — paneles conectados

Estudiante entra por **Materias → materia → Consultar asistencia**. El resumen semestral aparece primero, con desglose textual y gráfico, y el historial conserva sus solicitudes y estados. Los resultados se leen por páginas y el detalle muestra 25 por vez. Docente entra por **Cursos → curso → Gestionar asistencia**, elige su sesión y toca **Presentes**, **Ausentes** o **Sin marcar** para filtrar por nombre y tramo. El panel usa la respuesta de cada escritura local y una suscripción al documento de la sesión abierta. Un cambio externo de una sola marca consulta solo la fila afectada. Al salir, se cancela la suscripción. Los recorridos C8 siguen disponibles, incluida la publicación pendiente y la restauración.

El botón de gráfico en el detalle docente abre **Estadísticas del curso**. El progreso completo se distingue del rango elegido para el detalle. Los encuentros con sesión abren el panel original. Los filtros operan sobre una carga autorizada y completa, sin consultas por cada fila visible. Pasaron 70 pruebas dirigidas de asistencia y 26 pruebas de recorridos y casos de C10. En Windows, con repositorio en memoria y 80 estudiantes, 100 encuentros y 2.400 resultados, se midieron 246 ms al abrir y 121 ms al volver a abrir Estadísticas. La marca y actualización del conteo tardaron 105 ms sin volver a cargar la nómina. Son mediciones locales sin latencia de red.

## Pendientes y siguiente acción al iniciar C10

1. Completar y probar el cálculo de futuros, sesiones pendientes, anulación en curso y elegibilidad a fecha efectiva, con el mismo conjunto de datos para todos los consumidores.
2. Diseñar el acceso mínimo de estudiante y docente a los datos derivados, conservando el aislamiento. Probar reglas en el emulador y la compilación remota si cambian.
3. Conectar resumen del estudiante y paneles docentes, implementar el informe descargable, medir con datos sintéticos y ejecutar la verificación integrada y la APK.

Las reglas de producción y la APK del TECNO todavía corresponden a C8/C9. C10 no está listo para validación física.
