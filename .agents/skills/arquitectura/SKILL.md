---
name: arquitectura
description: Diseña o revisa límites entre Flutter, dominio, Android y SQLite, incluidos contratos, estado y migraciones de GeoAlarm.
---

# Arquitectura de GeoAlarm

- Contrasta las [especificaciones](../../../docs/specs/architecture.md), el [modelo de datos](../../../docs/specs/data-model.md) y el [contrato](../../../docs/specs/api.md) con el código. Etiqueta las decisiones propuestas y actualiza el [diagrama final](../../../docs/architecture/diagrama-final.md) al concretarlas.
- Diseña el viaje GPS con una autoridad nativa. Guarda una copia de destino, radio y preferencias del viaje. Garantiza un solo viaje abierto y transiciones atómicas. Define qué observa Flutter ante interrupción y reanudación.
- Conserva compatibilidad con registros anteriores. Mantén local el historial y limita la persistencia de ubicaciones a lo necesario. Describe cuándo se liberan GPS, alertas y servicio.
