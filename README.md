# GeoAlarm

GeoAlarm es una app Android de la Universidad Tecnológica de Panamá, FISC, Tópicos Especiales II, 1GS-242. Avisa al pasajero cuando una posición GPS válida entra en el radio configurado alrededor de su destino.

Elige un destino en el mapa, confirma una sugerencia de Panamá o ingresa coordenadas. Configura un radio de 100 m a 5 km, selecciona los días, guarda y activa la alarma en la pestaña Alarmas. El corazón guarda el destino en Inicio. Desde una alarma activa también puedes iniciar un viaje manual.

El cálculo de geocerca se ejecuta en el servicio Android. Con GPS vigente mantiene la evaluación sin Internet. El mapa y la búsqueda dependen de sus proveedores. Alarmas, destinos favoritos, historial y preferencias se guardan en SQLite en el dispositivo. La simulación aparece identificada como «Sin GPS real».

Las alarmas programadas se reanudan al abrir GeoAlarm. El arranque automático tras reiniciar requiere ubicación en segundo plano. Consulta [alarmas semanales y límites de Android](docs/specs/alarmas-semanales.md).

## Ejecutar

Usa Flutter 3.50.2, Dart 3.14.2, JDK 17 y Android SDK 36. La app admite Android 8.0 (API 26) en adelante.

```powershell
flutter pub get
flutter run
```

- [Guía de despliegue](docs/deployment/deployment-guide.md)
- [Arquitectura](docs/specs/architecture.md) y [contratos](docs/specs/api.md)
- [Resultados 0.2](docs/testing/test-results-0.2.md) y [protocolo físico](docs/testing/test-plan.md)
- [Bitácora de IA](docs/ai/ai-development-log.md) y [matriz académica](docs/ai/academic-compliance.md)
- [Presentación](docs/presentation/GeoAlarm-UTP.pptx) y [guion](docs/presentation/guion.md)

La validación de pantalla apagada, sonido, vibración y desplazamiento real requiere un teléfono Android. Consulta el estado de cada caso antes de usar GeoAlarm en un viaje real.
