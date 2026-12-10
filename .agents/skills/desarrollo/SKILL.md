---
name: desarrollo
description: Implementa cambios Flutter o Kotlin en GeoAlarm, incluidas funciones y correcciones que cruzan la interfaz y Android.
---

# Desarrollo de GeoAlarm

- Parte del código existente en `lib/domain` y `lib/presentation`. Mantén navegación y estado de presentación en Flutter con Riverpod. Conserva SQLite local y evita incorporar cuentas, backend o IA en la aplicación.
- Al cambiar un canal nativo, revisa ambos extremos y el contrato en [API](../../../docs/specs/api.md). Trata las respuestas nulas, errores de plataforma y reconexión tras reanudar.
- Verifica el flujo desde su entrada habitual y prueba la compatibilidad con datos existentes. Coordina la propiedad de archivos cuando haya delegación.
