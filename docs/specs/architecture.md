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
