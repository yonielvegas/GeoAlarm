---
name: geolocalizacion
description: Implementa o corrige GPS, geocercas, monitoreo Android y la alerta de llegada de GeoAlarm.
---

# Geolocalizacion de GeoAlarm

- Valida coordenadas finitas en sus límites y radio de 100 a 5000 m. Evalúa con distancia geográfica y límite inclusivo. Acepta la primera muestra válida dentro del radio y dispara una vez por viaje.
- Para el viaje real, el servicio Android en primer plano de tipo ubicación debe gobernar el monitoreo desde una actividad visible con permisos adecuados. Comprueba permisos, precisión y edad de la muestra. Al caducar usa el reloj monotónico y limpia la distancia visible aunque dejen de llegar posiciones.
- Serializa cancelación y disparo. Descarta callbacks de viajes anteriores. Al cancelar o detener la alerta, libera los recursos correspondientes. El GPS con un destino configurado debe funcionar sin conexión. La simulación usa el motor Dart y lleva un rótulo visible.
- Contrasta los cambios con las [reglas de negocio](../../../docs/specs/business-rules.md) y el [plan de pruebas](../../../docs/testing/test-plan.md).
