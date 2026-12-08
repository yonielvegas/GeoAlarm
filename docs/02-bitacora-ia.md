# Bitácora de desarrollo asistido por IA

## Incremento 1
- Entrada: conversación de planificación de GeoAlarm y outcome/arquitectura ya definidos.
- Acción: asistente de IA produjo borradores del motor de proximidad, interfaz de simulación, pruebas y documentación de aceptación.
- Evidencia verificable: archivos de código y pruebas de este paquete.
- Validación: no ejecutada, SDK Flutter/Dart ausente en entorno de generación. No se han ejecutado agentes independientes ni pruebas en dispositivo en esta etapa.
- Próxima acción: ejecutar análisis y pruebas en el SDK local; guardar resultados reales, revisión humana y commits. Registrar defectos y tiempos reales, sin inventar métricas.

## Plantilla para siguientes iteraciones
Fecha | agente/rol | instrucción | archivos modificados | comando y resultado real | revisión humana | commit

## #12 · Tonos por alarma (2026-12-08)

- Rol Android. Contrato `toneUri` y `toneTitle` acordado con el orquestador para #6. SQLite v3 agrega columnas anulables y conserva los registros anteriores.
- Selector de tonos Android y documentos SAF, previsualización, fallback a GeoAlarm y foco transitorio. La simulación deja de insertar historial.
- Integración local con #6 (`71adc8d`). El formulario guarda ambos campos mediante el contrato de confirmación de SQLite.
- Flutter 3.50.2: 22 pruebas focalizadas de widget y geocerca aprobadas. `flutter analyze --no-pub` sin hallazgos. Gradle compiló los APK de depuración de la app y de instrumentación con las herramientas instaladas.
- Las pruebas Android cubren el fallback ante una URI inaccesible y la persistencia independiente de dos tonos tras migrar desde SQLite v2. Su ejecución requiere un dispositivo Android. Queda pendiente validar la llegada con la pantalla apagada y música en un teléfono físico.
- Revisión de audio. La vibración empieza antes de solicitar foco o abrir el tono. La apertura se ejecuta fuera del hilo principal y `MediaPlayer.prepareAsync` completa la carga. El tiempo límite es de tres segundos por fuente y quince segundos para el foco diferido. Detener invalida el intento, cancela la apertura y libera el foco. Se agregaron controles de foco diferido y denegado en Flutter y casos Android de cancelación y fallback.
