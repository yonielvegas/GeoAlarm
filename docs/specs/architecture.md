# Arquitectura

## Implementación observada

El prototipo separa el cálculo geográfico y el monitor en [geofence.dart](../../lib/domain/geofence.dart). La interfaz y el recorrido sintético están en [main.dart](../../lib/main.dart). Las pruebas iniciales se encuentran en [test](../../test/). La revisión final encontró también `pubspec.yaml`, que declara flutter_map y Riverpod, y la prueba de integración de almacenamiento. Los componentes Android se describen como diseño en integración.

## Responsabilidades de la aplicación Android

- Flutter Material 3 presenta mapa, configuración, viaje, llegada y consultas. Riverpod administra el estado de presentación y lo vuelve a sincronizar al regresar a la app. flutter_map muestra el mapa y la geocerca.
- Kotlin coordina el viaje real. El servicio en primer plano recibe posiciones de LocationManager, evalúa su vigencia y precisión, calcula la distancia, confirma transiciones en SQLite y controla las alertas nativas.
- El puente Flutter/Android lleva comandos y devuelve el estado del servicio. La interfaz deriva el estado real de ese servicio. La simulación conserva el motor Dart y usa posiciones sintéticas.
- SQLite conserva alarmas, favoritos, preferencias y viajes. La posición de seguimiento y la distancia vigente son estado transitorio. Android Geocoder resuelve consultas de búsqueda cuando el dispositivo dispone del servicio.
- Las teselas y la búsqueda pueden fallar sin impedir que el servicio evalúe un destino ya configurado con GPS válido.

Véanse el [diagrama final](../architecture/diagrama-final.md), el [modelo SQLite](data-model.md) y los [contratos](api.md).

Desde 0.2, el servicio evalúa los destinos elegibles según el día local y la configuración SQLite. El receptor AlarmBootReceiver intenta restaurar la supervisión si el permiso de ubicación en segundo plano está concedido. PanamaSearch.kt aplica límites y prioridad local al geocodificador Android. Véase [alarmas semanales](alarmas-semanales.md).

## Diseño 0.3.0 · Pendiente de verificación

- Flutter valida el borrador y el puente Kotlin confirma la escritura atómica por ID antes de publicar cambios. Tras la confirmación se sincronizan mapa, lista y monitor ([#6](https://github.com/yonielvegas/GeoAlarm/issues/6)).
- AlarmBootReceiver y TripService comparten las comprobaciones de elegibilidad, permisos y recuperación sin depender de Flutter al arrancar. El diagnóstico distingue servicio iniciado y muestras vigentes. La exportación prevista registra eventos técnicos acotados de servicio, GPS, alertas y errores sin rutas completas ([#7](https://github.com/yonielvegas/GeoAlarm/issues/7), [#8](https://github.com/yonielvegas/GeoAlarm/issues/8)).
- Inicio consume posiciones recientes mientras el mapa está visible, reutiliza el proveedor nativo cuando sea posible y separa la cámara, la posición del pasajero y el destino. Los controles conservan etiquetas accesibles y el estilo azul ([#9](https://github.com/yonielvegas/GeoAlarm/issues/9), [#10](https://github.com/yonielvegas/GeoAlarm/issues/10), [#11](https://github.com/yonielvegas/GeoAlarm/issues/11)).
- El servicio resuelve el tono persistido y usa el predeterminado cuando el recurso falla. La simulación comparte el motor de alerta. La llegada real conserva su instantánea en SQLite para el mapa histórico ([#12](https://github.com/yonielvegas/GeoAlarm/issues/12), [#13](https://github.com/yonielvegas/GeoAlarm/issues/13)).


## Ajuste 0.3.1

GlassTheme, GlassBackground y GlassCard centralizan la profundidad visual. La entrada manual se valida antes de abrir el formulario. SQLite y el puente conservan el contrato de escritura confirmada; el motor GPS y el esquema permanecen en su revisión anterior.
