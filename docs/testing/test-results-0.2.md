# Verificación de GeoAlarm 0.2.0

| Caso | Resultado |
|---|---|
| Formato Dart y `flutter analyze --no-pub` | Formato limpio y análisis sin hallazgos. |
| `flutter test --coverage --no-pub` | 18 pruebas aprobadas. La prueba de widget verifica las cuatro pestañas, los días, las opciones de desactivación y el retorno a Alarmas desde el marcador. |
| AndroidJUnitRunner, emulador API 36 | 10 pruebas aprobadas. Incluyen migración SQLite, día no seleccionado, pausa de fecha local, desactivación permanente, deduplicación, persistencia tras reabrir y rechazo de «La Espiga» en España con resultados simulados. [Informe XML](android-api36-0.2.xml) |
| Regresión de navegación | Inspección del mapa y controles en pantalla de 320 × 640. Se creó y activó una alarma desde su favorito. |
| Llegada con red apagada | Con la actividad fuera de primer plano en Android 16 emulado, la posición GPS inyectada pasó al interior. Android registró el canal de llegada con importancia 4, MediaPlayer en estado started con USAGE_ALARM y una solicitud de vibración con uso ALARM. Se detuvo la alerta desde la app. |
| Reinicio | Con ubicación en segundo plano concedida, el emulador tardó en entregar BOOT_COMPLETED. Se comprobó después un servicio foreground iniciado por ese evento y entregas del proveedor GPS mientras el launcher seguía visible. |
| APK release | Certificado Android Debug verificado. La copia final se instaló y abrió en Android 16. Se recuperó el emulador con Vulkan deshabilitado en el emulador, conservando el mismo APK. |
| Teléfono físico | Pendientes la percepción de sonido y vibración, un recorrido real con pantalla apagada y el reinicio en hardware. El proveedor Android de búsqueda puede variar por dispositivo. |

SHA-256 del APK local: `1ae9a259df86b46175ed17c36d105db8e455248c9ba86ce461342117c6ed7362`.

## GeoAlarm 0.2.1

- Feedback del director en teléfono físico. La simulación mostró la llegada sin sonido ni vibración perceptibles. «Mi ubicación» no mostró ni centró la posición. Ajustes indicaba ubicación en segundo plano deshabilitada.
- Causa de la simulación. Se usaban SystemSound y HapticFeedback, que son efectos puntuales. Android jamás recibía la orden de iniciar el tono WAV en bucle ni su vibración de alarma.
- Causa localizada en el flujo de ubicación. El código dependía de una sola respuesta del proveedor GPS y descartaba la solicitud tras una muestra no utilizable. Flutter solo movía la cámara si el mapa ya estaba listo y no volvía a llevarlo a la vista.
- Validación de 0.2.1. Formato y análisis limpios. 21 pruebas Flutter y 12 casos instrumentados. La regresión Android inicia MediaPlayer con el WAV empaquetado y detiene la prueba sin crear historial. Las pruebas verifican aparición del marcador y centrado desde Flutter, simulación con puente nativo, pausa y día, enclavamiento, histéresis de salida y reentrada.
- APK release. Identidad com.geoalarm.geoalarm, versión 0.2.1, código 3 y certificado Android Debug anterior. SHA-256 f7fbe88aecf7b9613810f07e9c7f45e479208583e9d954c80fb0f668da1219eb. Se instaló con éxito en el emulador; el primer intento de apertura se interrumpió al perder ADB.
- Pendiente físico. Audio audible y vibración perceptible para prueba, simulación y alerta real, GPS en mapa, reentrada de varios destinos, pantalla apagada, sin red, retirada de recientes y reinicio con permiso de fondo. El resultado de MediaPlayer no mide el sonido físico. Forzar detención requiere reabrir.

[Informe Android 0.2.1](android-api36-0.2.1.xml)

## GeoAlarm 0.2.2

- Motor Flutter. 15 pruebas aprobadas.
- Regresión Android. 5 casos instrumentados aprobados sobre desconexión de Flutter, calendario, pausas y persistencia.
- Prueba de servicio. Se instaló y abrió el APK final en Android 16. System UI dejó de responder y ADB perdió el emulador antes de completar el recorrido. El reintento también perdió ADB. Pantalla apagada, retirada de recientes y reinicio permanecen sin comprobación en 0.2.2.
- APK release 0.2.2, código 4, con paquete y certificado de la entrega anterior. SHA-256 01cbaf92bfef331a9b9827da597c6dfa765c8f3b2c871b733527a75964c19cce.
- Pendiente físico. Llegada programada al minimizar, retirar de recientes, apagar pantalla y reiniciar con ubicación en segundo plano. El director ya confirmó el sonido y la vibración de la simulación.
