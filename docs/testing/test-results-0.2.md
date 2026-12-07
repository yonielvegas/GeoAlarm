# Verificación de GeoAlarm 0.2.0

| Caso | Resultado |
|---|---|
| Formato Dart y `flutter analyze --no-pub` | Formato limpio y análisis sin hallazgos. |
| `flutter test --coverage --no-pub` | 18 pruebas aprobadas. La prueba de widget verifica las cuatro pestañas, los días, las opciones de desactivación y el retorno a Alarmas desde el marcador. |
| AndroidJUnitRunner, emulador API 36 | 10 pruebas aprobadas. Incluyen migración SQLite, día no seleccionado, pausa de fecha local, desactivación permanente, deduplicación, persistencia tras reabrir y rechazo de «La Espiga» en España con resultados simulados. [Informe XML](android-api36-0.2.xml) |
| Regresión de navegación | Inspección del mapa y controles en pantalla de 320 × 640. Se creó y activó una alarma desde su favorito. |
| Llegada con red apagada | Con la actividad fuera de primer plano en Android 16 emulado, la posición GPS inyectada pasó al interior. Android registró el canal de llegada con importancia 4, MediaPlayer en estado started con USAGE_ALARM y una solicitud de vibración con uso ALARM. Se detuvo la alerta desde la app. |
| Reinicio | Con ubicación en segundo plano concedida, el emulador tardó en entregar BOOT_COMPLETED. Se comprobó después un servicio foreground iniciado por ese evento y entregas del proveedor GPS mientras el launcher seguía visible. |
| APK release | Certificado Android Debug verificado e instalación aplicada en Android 16 emulado. El candidato 0.2 abrió y permitió el flujo de prueba. ADB se interrumpió al intentar abrir la copia final. |
| Teléfono físico | Pendientes la percepción de sonido y vibración, un recorrido real con pantalla apagada y el reinicio en hardware. El proveedor Android de búsqueda puede variar por dispositivo. |

SHA-256 del APK local: `1ae9a259df86b46175ed17c36d105db8e455248c9ba86ce461342117c6ed7362`.
