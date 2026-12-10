# Registro de cambios

## 0.3.1

- Sistema Glass compartido en las pantallas y diálogos, con mapa y buscador desplegable en Inicio.
- Creación habilitada por defecto y coordenadas de formulario de solo lectura.
- Alarmas expandibles, favoritas primero y estado de hoy según calendario y pausas.
- Historial con hora local, segundos y AM/PM.

## 0.3.0 · Alcance pendiente de validación

- Guardado y edición verificables, recuperación tras reinicio y continuidad del monitoreo con pantalla apagada ([#6](https://github.com/yonielvegas/GeoAlarm/issues/6), [#7](https://github.com/yonielvegas/GeoAlarm/issues/7), [#8](https://github.com/yonielvegas/GeoAlarm/issues/8)).
- Marcador GPS continuo, interfaz azul compacta y controles accesibles de Inicio ([#9](https://github.com/yonielvegas/GeoAlarm/issues/9), [#10](https://github.com/yonielvegas/GeoAlarm/issues/10), [#11](https://github.com/yonielvegas/GeoAlarm/issues/11)).
- Tonos por alarma e historial compacto de llegadas reales ([#12](https://github.com/yonielvegas/GeoAlarm/issues/12), [#13](https://github.com/yonielvegas/GeoAlarm/issues/13)).

## 0.2.1

- Simulación y «Probar alarma» usan la misma reproducción nativa en bucle que las llegadas reales.
- «Mi ubicación» busca una posición reciente, muestra el marcador azul y centra el mapa.
- Alarmas programadas con enclavamiento por geocerca, reentrada confirmada, cola de llegadas y estado explícito de permisos. Se retiró el viaje manual del flujo normal.

## 0.2.0

- Interfaz azul translúcida, icono pin y campana, navegación con Alarmas y favoritos integrados.
- Alarmas semanales con pausa por hoy o desactivación permanente, migración SQLite y supervisión de varios destinos mediante un servicio en primer plano.
- Búsqueda de Panamá, marcadores navegables, tono local, vibración y canal adicional de llegada.
- Restauración al reabrir y tras reinicio cuando Android concede ubicación en segundo plano.

## 0.1.0

- El incremento original aportó el motor Haversine, la validación y una simulación de aproximación.
- La app Android incorpora mapa, búsqueda, configuración de destinos y geocercas, servicio GPS en primer plano y alertas nativas.
- SQLite guarda alarmas, favoritos, historial y preferencias. Riverpod administra la presentación de datos y el tema.
- Se agregaron pruebas de dominio, widget e integración, CI, especificaciones versionadas y evidencias académicas.
