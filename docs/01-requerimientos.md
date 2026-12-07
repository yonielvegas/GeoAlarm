# Requerimientos y criterios de aceptación

## Outcome
Evitar que pasajeros del transporte público se pasen de su parada debido a cansancio o distracción.

| ID | Requerimiento | Criterio de aceptación | Estado |
|---|---|---|---|
| RF01 | Destino en mapa | Selección confirmada y coordenadas válidas | Pendiente |
| RF02 | Radio configurable | 100–5000 m; rechaza otros valores | Código inicial sin validar |
| RF03 | Detección de proximidad | Dispara una vez por armado al estar dentro; no fuera | Código inicial sin validar |
| RF04 | Monitoreo en Android | Continúa durante pantalla apagada con permisos y servicio activo | Pendiente |
| RF05 | Alarma | Sonido, vibración y notificación hasta confirmar según permisos | Pendiente |
| RF06 | Cancelación | No alerta tras cancelar | Código inicial sin validar |
| RF07 | Simulación | Recorrido sintético separado del modo GPS | Código inicial sin validar |
| RF08 | Persistencia | Recupera favoritos y preferencias después de cerrar | Pendiente |

## Restricciones
Android primero; sin backend ni IA en ejecución. Validar condiciones de permisos, ahorro de batería, ubicación imprecisa y pérdida de GPS. No garantizar alarmas cuando Android detiene la app o no hay una ubicación válida. Proteger datos locales y minimizar permisos.
