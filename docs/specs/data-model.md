# Modelo de datos

SQLite local `geoalarm.db`, versión 1. La implementación reside en `TripStore.kt`.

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
