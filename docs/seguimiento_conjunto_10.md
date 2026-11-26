# Seguimiento del conjunto 10 — estadísticas e informes

## Punto de partida

Rama `feature/conjunto-10-estadisticas-informes`, creada desde C9 `b7463c7`. El commit `4af9a67` conserva los cambios locales C9 1.0.4+5 que existían al comenzar. El propietario confirmó el conjunto 8 en el TECNO. C10 sigue en desarrollo.

## Bloque 1 — cálculo semestral

Se añadió un calculador de dominio separado del resumen operativo existente. Recibe un conjunto de ocurrencias resueltas, las identidades elegibles obtenidas de una reconstrucción completa de matrícula y los resultados publicados de una identidad. Suma encuentros o minutos del horario efectivo, excluye cancelaciones y resultados anulados, recupera la unidad al volver a publicar un resultado restaurado y usa las unidades de falta, revisión y justificación del cálculo de C8. Rechaza fechas, duraciones, identidades de curso o duplicados contradictorios en vez de completar datos supuestos. El umbral operativo actual es 20 %, comparado con aritmética entera antes de redondear. La métrica de margen indica las unidades completas hasta llegar al umbral.

Pasaron tres pruebas dirigidas: 100 encuentros con dos faltas y cancelación, dos duraciones en minutos con justificación parcial y anulación/restauración, y total cero con límite exacto. El calculador todavía requiere pruebas de identidad histórica, reprogramación y decisiones rechazadas, así como distinguir futuro de publicación pendiente.

La elegibilidad debe proceder del historial completo C5–C7 y del resolver C8. Para un historial incompleto o ambiguo se debe indicar que no es posible calcularlo, sin inventar fecha de ingreso o reincorporación. El estudiante puede leer su proyección de calendario, pero actualmente `getConfig`, la lista de sesiones y los eventos de matrícula exigen docente. Esto impide determinar con los accesos existentes la modalidad antes del primer resultado, el estado de publicación de cada sesión o la elegibilidad histórica completa del estudiante. Será necesario diseñar y probar una proyección o permisos mínimos antes de integrar cifras confiables.

## Pendientes y siguiente acción

1. Completar y probar el cálculo de futuros, sesiones pendientes, anulación en curso y elegibilidad a fecha efectiva, con el mismo conjunto de datos para todos los consumidores.
2. Diseñar el acceso mínimo de estudiante y docente a los datos derivados, conservando el aislamiento. Probar reglas en el emulador y la compilación remota si cambian.
3. Conectar resumen del estudiante y paneles docentes, implementar el informe descargable, medir con datos sintéticos y ejecutar la verificación integrada y la APK.

Las reglas de producción y la APK del TECNO todavía corresponden a C8/C9. C10 no está listo para validación física.
