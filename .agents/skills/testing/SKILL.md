---
name: testing
description: Prepara o ejecuta pruebas de dominio, widgets, integración Android, cobertura o validación física de GeoAlarm.
---

# Testing de GeoAlarm

- Prioriza límites inclusivos, coordenadas inválidas, cancelación y callbacks tardíos, ubicaciones caducadas, permisos y llegada única. Cubre persistencia con SQLite real y simula recorridos con un reloj controlado cuando proceda.
- Comprueba formato, ejecuta `flutter analyze`, `flutter test --coverage`, integración en un dispositivo seleccionado y `flutter build apk --release` según el alcance y el entorno. Mide el objetivo del 90 % sobre las líneas del conjunto crítico identificado.
- Registra comando, resultado, versión, dispositivo y evidencia. Distingue simulación, emulador y teléfono. Usa el [protocolo físico](../../../docs/testing/test-plan.md) y deja pendientes los casos sin ejecución.
