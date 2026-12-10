# Contratos de servicios

Flutter envía comandos por `MethodChannel('geoalarm/native')` y observa instantáneas por `EventChannel('geoalarm/trip')`. Las coordenadas se expresan en grados, las distancias y radios en metros, y las marcas de historial en milisegundos Unix.

| Método | Entrada | Resultado |
|---|---|---|
| `snapshot` | — | Instantánea actual. El canal de eventos emite al suscribirse y al cambiar el seguimiento. |
| `locate` | — | `latitude`, `longitude`, `validForMs` o error cuando Android carece de permiso, GPS o una lectura vigente. |
| `startAlertPreview` | Opcionalmente `sound` y `vibration` | Arranca la alerta nativa y devuelve estado de reproducción, solicitud de vibración y volumen de alarma. |
| `acknowledge` | `id` de llegada | Confirma la llegada real y libera su aviso. |
| `stopAlertPreview` | — | Libera solo la prueba o la simulación y deja intacta una alerta real. |
| `list` | `kind` = `alarms`, `favorites` o `history` | Filas SQLite en orden descendente por id. |
| `save` | `kind` y campos de destino. `id` entero opcional para editar alarmas o favoritos. Para `history`, `phase` = `completed` o `cancelled`. | `id` entero. Guardar historial desde Flutter crea un cierre simulado. |
| `delete` | `kind` = `alarms` o `favorites`, `id` entero | Sin valor. |
| `settings`, `saveSettings` | Sin argumentos para leer. Para actualizar acepta `sound` y `vibration` booleanos, y `theme` = `system`, `light` o `dark`. | Preferencias vigentes. |
| `search` | `query` de 2 a 200 caracteres | Hasta ocho mapas con `name`, `latitude`, `longitude`. |
| `openSettings` | — | Abre los ajustes Android de GeoAlarm. |

Una instantánea incluye `phase` (`idle`, `active`, `triggered`, `completed`, `cancelled`) y `gps` (`waiting`, `available`, `stale`, `disabled`, `permission`, `storage_error`). Los viajes incluyen `id`, `name` y `destination`. Durante el monitoreo, `distance`, `latitude` y `longitude` son anulables y se descartan al caducar la posición. Android conserva la llegada pendiente en SQLite. Si la escritura falla, el servicio permite detener la alerta y publica `storage_error`; el cierre puede quedar fuera del historial.

## Plataformas y proveedores

- **LocationManager** entrega posiciones por GPS al servicio declarado como `location`. La detección se ejecuta en Android desde que inicia el servicio. [Tipos de servicio en primer plano](https://developer.android.com/develop/background-work/services/fgs/service-types)
- **Android Geocoder** resuelve el texto confirmado por el usuario con el proveedor del dispositivo. Puede usar Internet y remitir el texto consultado a dicho proveedor. [API de Geocoder](https://developer.android.com/reference/android/location/Geocoder)
- **OpenStreetMap** entrega teselas por HTTPS. La app identifica el cliente con `com.geoalarm.geoalarm`, enlaza la atribución y usa la caché nativa de flutter_map. [Política de teselas](https://operations.osmfoundation.org/policies/tiles/) · [Caché de flutter_map](https://docs.fleaflet.dev/layers/raster-tile-layer/caching)

## Extensiones de 0.2

- La colección alarms añade destinationLabel, enabled, days, favorite, sound, vibration, pausedDate, createdAt, updatedAt y activeToday. days usa los bits 0–6 de lunes a domingo. pausedDate usa la fecha ISO local.
- save acepta los metadatos editables y devuelve el identificador. setAlarmState recibe id y mode con valores enable, today y always. Las alarmas nuevas empiezan inactivas.
- monitoringStatus devuelve running, ready, location, gps, notifications y background. openNotificationSettings y openBackgroundSettings abren los ajustes de Android correspondientes.
- settings guarda arrivalNotification. El canal de llegada es independiente del aviso persistente del servicio.
- search acepta latitud y longitud opcionales para sesgo local y devuelve address además del nombre y las coordenadas.

## Contratos previstos para 0.3.0

| Incidencia | Contrato de diseño |
|---|---|
| [#6](https://github.com/yonielvegas/GeoAlarm/issues/6), [#11](https://github.com/yonielvegas/GeoAlarm/issues/11) | Guardar recibe la configuración completa y el ID existente al editar. Devuelve el ID de una escritura confirmada o un error recuperable por el formulario. La confirmación actualiza las vistas y el monitor. |
| [#7](https://github.com/yonielvegas/GeoAlarm/issues/7), [#8](https://github.com/yonielvegas/GeoAlarm/issues/8) | El estado de monitoreo distingue inicio del servicio, recepción de GPS válido, causa de bloqueo y acción disponible. El diagnóstico incluye permisos, último GPS válido, precisión, alarmas elegibles y los ajustes de batería que el sistema permita consultar. Prever exportación local y acotada sin coordenadas innecesarias. |
| [#9](https://github.com/yonielvegas/GeoAlarm/issues/9) | La UI consume un flujo cancelable de posición vigente y precisión en metros. Debe poder representar permisos denegados, GPS desactivado, muestras obsoletas y tiempos de espera. |
| [#12](https://github.com/yonielvegas/GeoAlarm/issues/12) | El mapa de alarma añade `toneUri` y `toneTitle` anulables. El puente permite elegir un tono Android o archivo con el selector del sistema, probarlo y detener la previsualización sin silenciar una llegada real. |
| [#13](https://github.com/yonielvegas/GeoAlarm/issues/13) | La lectura histórica para la UI devuelve llegadas reales con nombre, coordenadas, radio y `triggeredAt` anulable. Flutter usa la hora local para presentar fecha y hora. La simulación deja de usar el contrato anterior de escritura histórica. |

Los nombres y formas de las operaciones nuevas se confirmarán contra el puente del candidato integrado.

## Pantalla nativa de llegada (0.3.3)

- monitoringStatus incluye fullScreenAllowed para informar si Android permite solicitar la pantalla de llegada. openFullScreenSettings abre el acceso especial en Android 14 y posteriores.
- TripService publica el aviso de llegada como alarma. Si Android permite el FullScreenIntent, la pantalla nativa puede mostrarse sobre el bloqueo. La acción Detener alarma del aviso permanece disponible cuando se deniega el acceso de pantalla completa y se permiten las notificaciones de llegada.
- La pantalla y el aviso detienen una ocurrencia por ID. El servicio detiene audio y vibración, reconoce esa llegada y conserva el seguimiento de otras alarmas. La hora es local y la distancia aparece cuando existe una lectura vigente.

## Simulación nativa (0.3.4)

startSimulationArrival devuelve un ID temporal con el estado de reproducción. simulationArrivalStatus recibe ese ID y devuelve null si terminó. stopSimulationArrival solo detiene ese ID. El mismo aviso prioritario y la misma Activity de llegada admiten la simulación identificada, sin SQLite. startAlertPreview y startTonePreview siguen siendo previsualizaciones sin aviso a pantalla completa.

En Android 14 o posterior, revisa el acceso de pantalla completa y el canal Llegadas GeoAlarm de importancia alta. Android decide cuándo abrir la Activity. El aviso conserva la acción Detener alarma cuando se permite publicar notificaciones. Los ajustes de MagicOS pueden limitar la ejecución en segundo plano.
