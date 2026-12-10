# Modelo de datos

Esquema original de SQLite local `geoalarm.db`, versión 1. La implementación reside en `TripStore.kt`.

| Tabla | Campos |
|---|---|
| `alarms` | `id`, `name`, `latitude`, `longitude`, `radius`. Una fila guardada representa una alarma configurada. |
| `favorites` | `id`, `name`, `latitude`, `longitude`, `radius`. Conserva el radio de uso habitual. |
| `history` | `id` y copia independiente de los datos del destino, `phase`, `startedAt`, `endedAt` y bandera `simulated`. |
| `preferences` | Fila única con `sound`, `vibration`, `theme`. Valores iniciales habilitado, habilitada y sistema. |

Un índice parcial admite un solo viaje abierto (`active` o `triggered`). Las transiciones actualizan únicamente la fila cuyo identificador y fase anterior coinciden. El historial permanece al editar o eliminar la alarma. Las preferencias de alerta se leen al iniciar el viaje. Las posiciones GPS y su tiempo monotónico viven en memoria mientras se monitorea. El manifiesto deshabilita las copias automáticas de la app.

La simulación crea su entrada al cerrar el recorrido y registra en ese momento ambas marcas de tiempo.

## SQLite v2

alarms guarda la etiqueta del destino, estado habilitado, máscara semanal, favorito, sonido, vibración, fecha de pausa y marcas de tiempo. alarm_claims guarda el par alarmId y fecha local para deduplicar las llegadas. preferences añade arrivalNotification. Los favoritos v1 se vinculan por coordenadas a las alarmas existentes o se importan como alarmas inactivas. Véase [alarmas semanales](alarmas-semanales.md).


En 0.2.1 el reclamo en alarm_claims se interpreta como enclavamiento de presencia por alarma. La fecha de la fila conserva el contexto de creación; el cambio de fecha por sí solo no rearma. La salida confirmada elimina el reclamo. No se descarta historial ni se modifica la identidad de las alarmas existentes.

## Migraciones previstas para 0.3.0

- **v2 → v3 ([#12](https://github.com/yonielvegas/GeoAlarm/issues/12)).** Añadir `toneUri` y `toneTitle` de texto anulable a `alarms`. El valor nulo representa el tono GeoAlarm para registros anteriores. Mantener acceso al recurso mediante permiso persistente cuando proceda o copia privada. Si el recurso deja de estar disponible, reproducir el tono GeoAlarm.
- **v3 → v4 ([#13](https://github.com/yonielvegas/GeoAlarm/issues/13)).** Añadir `triggeredAt` anulable a `history`, en milisegundos Unix. Registrar el instante del disparo real junto al nombre, coordenadas y radio originales. Conservar eventos anteriores con hora de activación desconocida y presentarlos como tales si son llegadas reales. Conservar datos legacy y excluir simulaciones y cancelaciones de la consulta de llegadas.
- **Integración ([#6](https://github.com/yonielvegas/GeoAlarm/issues/6)).** Crear y editar en una transacción preservando ID y campos de tono. Verificar creación limpia y salto directo de v2 al esquema final con datos existentes. Versiones y migraciones pendientes de validación en el candidato.
