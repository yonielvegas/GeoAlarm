# Bitácora de desarrollo asistido por IA

## Incremento 1
- Entrada: conversación de planificación de GeoAlarm y outcome/arquitectura ya definidos.
- Acción: asistente de IA produjo borradores del motor de proximidad, interfaz de simulación, pruebas y documentación de aceptación.
- Evidencia verificable: archivos de código y pruebas de este paquete.
- Validación: no ejecutada, SDK Flutter/Dart ausente en entorno de generación. No se han ejecutado agentes independientes ni pruebas en dispositivo en esta etapa.
- Próxima acción: ejecutar análisis y pruebas en el SDK local; guardar resultados reales, revisión humana y commits. Registrar defectos y tiempos reales, sin inventar métricas.

## Plantilla para siguientes iteraciones
Fecha | agente/rol | instrucción | archivos modificados | comando y resultado real | revisión humana | commit

## 2026-12-08 · GeoAlarm 0.3.0, rol Persistencia

- [AI:Persistence] Codex implementó el issue #6 en `fix/6-alarm-persistence`. El commit `71adc8d` modifica el formulario Flutter, el bridge, `TripStore` y `TripService`. El guardado devuelve la fila SQLite confirmada, conserva el borrador si falla y edita por el mismo ID. SQLite sigue en v2. [Issue #6](https://github.com/yonielvegas/GeoAlarm/issues/6) · [Issue general #1](https://github.com/yonielvegas/GeoAlarm/issues/1) · [PR #15](https://github.com/yonielvegas/GeoAlarm/pull/15)
- Contrato comunicado para #11 y #12. Guardar y Configurar usan el mismo formulario. Favoritos exige configuración en un destino nuevo y envía solamente `kind`, `id` y `favorite` para una alarma existente. El usuario aprobó `toneUri` y `toneTitle` como cadenas anulables y ausentes por defecto. Flutter los reenvía cuando existen. #12 incorpora su almacenamiento.
- Corrección de la revisión P2 de Lovelace, comunicada por el usuario. En Inicio, la confirmación centra el mapa en las coordenadas guardadas y limpia las sugerencias. La prueba Flutter comprueba ambas acciones, el reintento tras un error y la edición con el mismo ID.
- Evidencia con Flutter 3.50.2. En la corrección P2, `flutter test --no-pub test/widget_test.dart test/geofence_test.dart` pasó 22 pruebas y `flutter analyze --no-pub` terminó sin hallazgos. En `71adc8d`, `flutter build apk --debug --no-pub` generó el APK y `:app:assembleDebugAndroidTest --offline` compiló las pruebas Kotlin.
- Pendiente de ejecución en Android. Las pruebas agregadas cubren cinco alarmas consecutivas por bridge, reapertura de SQLite y descarte de una configuración anterior por el monitor. Falta ejecutarlas en un dispositivo autorizado y verificar el reinicio y GPS en el HONOR Magic5 Lite. El issue sigue abierto.

## #12 · Tonos por alarma (2026-12-08)

- Rol Android. Contrato `toneUri` y `toneTitle` acordado con el orquestador para #6. SQLite v3 agrega columnas anulables y conserva los registros anteriores.
- Selector de tonos Android y documentos SAF, previsualización, fallback a GeoAlarm y foco transitorio. La simulación deja de insertar historial.
- Integración local con #6 (`71adc8d`). El formulario guarda ambos campos mediante el contrato de confirmación de SQLite.
- Flutter 3.50.2: 22 pruebas focalizadas de widget y geocerca aprobadas. `flutter analyze --no-pub` sin hallazgos. Gradle compiló los APK de depuración de la app y de instrumentación con las herramientas instaladas.
- Las pruebas Android cubren el fallback ante una URI inaccesible y la persistencia independiente de dos tonos tras migrar desde SQLite v2. Su ejecución requiere un dispositivo Android. Queda pendiente validar la llegada con la pantalla apagada y música en un teléfono físico.

## Historial de llegadas (#13)

- Rol UX/UI. Se aisló el historial de llegadas y su mapa de consulta.
- Se acordó reservar la versión 4 para `triggeredAt` e integrar el paso correspondiente después de la migración v3 de #12. Los eventos anteriores conservan su instantánea y muestran cuándo la fecha y la hora de activación son desconocidas.
- Flutter 3.50.2 pasó las 23 pruebas de la suite integrada y el análisis estático. Gradle compiló las pruebas instrumentadas en modo offline. Queda pendiente ejecutar la instrumentación en un dispositivo.
- Revisión de audio. La vibración empieza antes de solicitar foco o abrir el tono. La apertura se ejecuta fuera del hilo principal y `MediaPlayer.prepareAsync` completa la carga. El tiempo límite es de tres segundos por fuente y quince segundos para el foco diferido. Detener invalida el intento, cancela la apertura y libera el foco. Se agregaron controles de foco diferido y denegado en Flutter y casos Android de cancelación y fallback.
