# Bitácora de desarrollo asistido por IA

## Incremento 1
- Entrada: conversación de planificación de GeoAlarm y outcome/arquitectura ya definidos.
- Acción: asistente de IA produjo borradores del motor de proximidad, interfaz de simulación, pruebas y documentación de aceptación.
- Evidencia verificable: archivos de código y pruebas de este paquete.
- Validación: no ejecutada, SDK Flutter/Dart ausente en entorno de generación. No se han ejecutado agentes independientes ni pruebas en dispositivo en esta etapa.
- Próxima acción: ejecutar análisis y pruebas en el SDK local; guardar resultados reales, revisión humana y commits. Registrar defectos y tiempos reales, sin inventar métricas.

## Plantilla para siguientes iteraciones
Fecha | agente/rol | instrucción | archivos modificados | comando y resultado real | revisión humana | commit

## #7 · Recuperación nativa tras reinicio

Android recibe `BOOT_COMPLETED` después del primer desbloqueo y restaura la vigilancia desde SQLite. Mantiene preparado el servicio para alarmas habilitadas de días futuros y vuelve a evaluar día local, pausas y estado antes de cada alerta. Conserva los reclamos de entrada para evitar repetir una llegada persistida. Una llegada pendiente se puede confirmar sin volver a reproducir su sonido.

### Contrato con #8 y orquestación

`BootRecovery.status(Context)` guarda el último resultado de arranque nativo. `start_requested`, `foreground_started` y `gps_subscribed` indican pasos distintos. `gps_fix` confirma la primera posición válida de esa restauración. `no_schedules`, `precise_required`, `background_required`, `gps_disabled`, `start_rejected`, `security_rejected`, `storage_error` y `start_error` identifican el resultado o bloqueo. La frescura actual se evalúa por separado con reloj monotónico. Los eventos no incluyen coordenadas.

API 26–28 requiere ubicación precisa. Desde API 29 se requiere además ubicación en segundo plano para recuperar acceso a GPS al arrancar sin actividad visible. Desde API 31 hay restricciones de inicio de servicios con excepciones para eventos como `BOOT_COMPLETED`. API 34 exige el tipo `location`, sus permisos y sus prerrequisitos de ejecución. MagicOS puede impedir la entrega del arranque o interrumpir el proceso. Tras detención forzada, abrir GeoAlarm manualmente. [Restricciones de Android](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start)

Prueba automatizada añadida en `TripStoreScheduleTest` para reabrir SQLite y comprobar recuperación, día, pausa y deshabilitación. Prueba física pendiente en HONOR Magic5 Lite. Configurar ubicación precisa y permanente, notificaciones, alarmas elegibles y controles de pausa, reiniciar, desbloquear, abrir únicamente el reproductor y cruzar una geocerca. Verificar sonido, vibración y secuencia `GeoAlarmRecovery`, repetir con permisos faltantes y registrar versión Android/MagicOS.

Verificación local #7: `flutter test --no-pub test/geofence_test.dart` pasó 15/15 con Flutter 3.50.2. La prueba SQLite requiere instrumentación Android.

Seguimiento de revisión #14. Si el GPS está apagado al arrancar, el servicio intenta iniciar y suscribirse al proveedor. `gps_waiting_enabled` indica que espera a que el usuario active ubicación, sin requerir que abra GeoAlarm cuando Android mantiene el servicio. Si el sistema rechaza el servicio de ubicación, se conserva el aviso con la acción correspondiente. `arrival_restored` indica que se recuperó una llegada real pendiente sin necesidad de horarios habilitados ni reproducción. Se añadió una regresión SQLite para este caso. La comprobación de que el GPS se recupera al encenderlo sigue en el protocolo físico.

## 2026-12-08 | #9 | Flutter

- Inicio recibe ubicaciones Android por un canal independiente. Usa el proveedor pasivo mientras TripService monitorea y solicita GPS para el mapa cuando no hay monitoreo. Boot y el contrato del viaje se conservan.
- Flutter 3.50.2. La suite focalizada 'flutter test --no-pub test/widget_test.dart' pasó 6 de 6. La prueba de #9 verificó posición y radio de precisión, centrado con Mi ubicación, seguimiento, gesto manual, conservación del destino, GPS apagado, solicitud de permiso, caducidad, tiempo de espera y cancelación y reanudación de la suscripción.
- El análisis focalizado de los archivos Dart modificados terminó sin hallazgos. 'flutter build apk --debug --no-pub' generó el APK de depuración y comprobó la compilación del canal Android.
- Validación en teléfono pendiente. Recorrer un tramo con Inicio visible, primero sin monitoreo activo y luego con una alarma programada activa. Verificar movimiento del marcador, círculo, cámara y destino. Repetir con GPS desactivado y al volver a Inicio desde otra pantalla. No se utilizó el emulador compartido.
