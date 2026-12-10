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


## 2026-12-08 · GeoAlarm 0.3.0, rol Persistencia

- [AI:Persistence] Codex implementó el issue #6 en `fix/6-alarm-persistence`. El commit `71adc8d` modifica el formulario Flutter, el bridge, `TripStore` y `TripService`. El guardado devuelve la fila SQLite confirmada, conserva el borrador si falla y edita por el mismo ID. SQLite sigue en v2. [Issue #6](https://github.com/yonielvegas/GeoAlarm/issues/6) · [Issue general #1](https://github.com/yonielvegas/GeoAlarm/issues/1) · [PR #15](https://github.com/yonielvegas/GeoAlarm/pull/15)
- Contrato comunicado para #11 y #12. Guardar y Configurar usan el mismo formulario. Favoritos exige configuración en un destino nuevo y envía solamente `kind`, `id` y `favorite` para una alarma existente. El usuario aprobó `toneUri` y `toneTitle` como cadenas anulables y ausentes por defecto. Flutter los reenvía cuando existen. #12 incorpora su almacenamiento.
- Corrección de la revisión P2 de Lovelace, comunicada por el usuario. En Inicio, la confirmación centra el mapa en las coordenadas guardadas y limpia las sugerencias. La prueba Flutter comprueba ambas acciones, el reintento tras un error y la edición con el mismo ID.
- Evidencia con Flutter 3.50.2. En la corrección P2, `flutter test --no-pub test/widget_test.dart test/geofence_test.dart` pasó 22 pruebas y `flutter analyze --no-pub` terminó sin hallazgos. En `71adc8d`, `flutter build apk --debug --no-pub` generó el APK y `:app:assembleDebugAndroidTest --offline` compiló las pruebas Kotlin.
- Pendiente de ejecución en Android. Las pruebas agregadas cubren cinco alarmas consecutivas por bridge, reapertura de SQLite y descarte de una configuración anterior por el monitor. Falta ejecutarlas en un dispositivo autorizado y verificar el reinicio y GPS en el HONOR Magic5 Lite. El issue sigue abierto.

## #12 · Tonos por alarma (2026-12-08)

- Rol Android. Contrato `toneUri` y `toneTitle` acordado con el orquestador para #6. SQLite v3 agrega columnas anulables y conserva los registros anteriores.
- Selector de tonos Android y documentos SAF, previsualización, fallback a GeoAlarm y foco transitorio. La simulación deja de insertar historial.
- Pruebas focalizadas en el flujo simulado y el fallback. La escucha física con música y pantalla apagada requiere un teléfono Android.

- Integración local con #6 (`71adc8d`). El formulario guarda ambos campos mediante el contrato de confirmación de SQLite.
- Flutter 3.50.2: 22 pruebas focalizadas de widget y geocerca aprobadas. `flutter analyze --no-pub` sin hallazgos. Gradle compiló los APK de depuración de la app y de instrumentación con las herramientas instaladas.
- Las pruebas Android cubren el fallback ante una URI inaccesible y la persistencia independiente de dos tonos tras migrar desde SQLite v2. Su ejecución requiere un dispositivo Android. Queda pendiente validar la llegada con la pantalla apagada y música en un teléfono físico.

## Historial de llegadas (#13)

- Rol UX/UI. Se aisló el historial de llegadas y su mapa de consulta.
- Se acordó reservar la versión 4 para `triggeredAt` e integrar el paso correspondiente después de la migración v3 de #12. Los eventos anteriores conservan su instantánea y muestran cuándo la fecha y la hora de activación son desconocidas.
- Verificacion local con Flutter 3.50.2: 22 pruebas Flutter superadas. Gradle compilo las pruebas instrumentadas de Android en modo offline; queda pendiente ejecutarlas en un dispositivo.

- Integración local con #6 (`71adc8d`). El formulario guarda ambos campos mediante el contrato de confirmación de SQLite.
- Flutter 3.50.2: 22 pruebas focalizadas de widget y geocerca aprobadas. `flutter analyze --no-pub` sin hallazgos. Gradle compiló los APK de depuración de la app y de instrumentación con las herramientas instaladas.
- Las pruebas Android cubren el fallback ante una URI inaccesible y la persistencia independiente de dos tonos tras migrar desde SQLite v2. Su ejecución requiere un dispositivo Android. Queda pendiente validar la llegada con la pantalla apagada y música en un teléfono físico.

- Flutter 3.50.2 pasó las 23 pruebas de la suite integrada y el análisis estático. Gradle compiló las pruebas instrumentadas en modo offline. Queda pendiente ejecutar la instrumentación en un dispositivo.

## 2026-12-08 | Revisión #9 | Flutter

- El canal del mapa filtra por proveedor de origen GPS. Un traspaso síncrono en el hilo principal cancela la solicitud GPS activa antes de registrarla en el otro componente. El sondeo se conserva para actualizar disponibilidad y permisos.
- Gradle compiló la app y las pruebas Kotlin con ':app:compileDebugAndroidTestKotlin --offline'. JUnit ejecutó en la JVM las cinco regresiones de 'MapGpsHandoffTest' que cubren origen, orden de registro y cancelación y manejo de fallos. Flutter 3.50.2 pasó las seis pruebas de 'test/widget_test.dart'.
- Queda pendiente comprobar el traspaso con GPS real en Android. No se usó el emulador compartido.

- Integración local con #6 (`71adc8d`). El formulario guarda ambos campos mediante el contrato de confirmación de SQLite.
- Flutter 3.50.2: 22 pruebas focalizadas de widget y geocerca aprobadas. `flutter analyze --no-pub` sin hallazgos. Gradle compiló los APK de depuración de la app y de instrumentación con las herramientas instaladas.
- Las pruebas Android cubren el fallback ante una URI inaccesible y la persistencia independiente de dos tonos tras migrar desde SQLite v2. Su ejecución requiere un dispositivo Android. Queda pendiente validar la llegada con la pantalla apagada y música en un teléfono físico.
- Revisión de audio. La vibración empieza antes de solicitar foco o abrir el tono. La apertura se ejecuta fuera del hilo principal y `MediaPlayer.prepareAsync` completa la carga. El tiempo límite es de tres segundos por fuente y quince segundos para el foco diferido. Detener invalida el intento, cancela la apertura y libera el foco. Se agregaron controles de foco diferido y denegado en Flutter y casos Android de cancelación y fallback.


## Retoques físicos · GeoAlarm 0.3.2+7 (#32)

El director aceptó la identidad Glass de 0.3.1 en el teléfono y pidió recuperar favoritas en Inicio, compactar la búsqueda, aclarar Guardar, alinear días/radio y ajustar las acciones de las tarjetas. También pidió que una alarma nueva solicite nombre y destino por separado. Se conservaron GPS, servicio, audio, Historial y Ajustes.

Codex consultó #32 por GitHub MCP y confirmó 6d35422 como base integrada. Heisenberg (rol Sagan) recibió Inicio; Kuhn (rol Ohm), tarjetas; Mencius (rol Meitner), validación del punto de escritura SQLite. Nash (rol Lovelace) recibió la revisión independiente. Los cambios se reúnen en feat/32-final-ux-refinements, con un solo PR. No se requiere una migración.
