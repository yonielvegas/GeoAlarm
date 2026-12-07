# Diagrama final de arquitectura

Arquitectura de GeoAlarm implementada en Flutter y Android.

```mermaid
flowchart LR
  U[Pasajero] --> UI[Flutter Material 3 y Riverpod]
  UI --> M[flutter_map]
  M --> OSM[Teselas OpenStreetMap]
  UI --> SIM[Simulación y motor Dart]
  SIM -->|resultado etiquetado| UI
  UI <-->|comandos y estado| BR[Puente Flutter Android]
  BR --> GEO[Android Geocoder]
  BR <-->|persistencia local| DB[(SQLite: alarmas, favoritos, preferencias y viajes)]
  BR <-->|inicio, cancelación y estado| FGS[Servicio Kotlin foreground de ubicación]
  GPS[LocationManager] -->|muestras| FGS
  FGS <-->|transiciones del viaje| DB
  FGS --> N[Notificaciones, sonido y vibración]
  N -->|acción de cierre| FGS
```

El servicio Android decide el disparo real y confirma el estado antes de publicarlo. El camino desde LocationManager hasta las alertas usa el destino local. La simulación alimenta el motor Dart con muestras sintéticas y marca su resultado. Véase la [especificación de arquitectura](../specs/architecture.md).
