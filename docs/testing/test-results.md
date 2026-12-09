# Resultados de pruebas · 7 de diciembre de 2026

Entorno local Windows, Flutter 3.50.2, Dart 3.14.2, JDK 17 y Android SDK 36. Emulador `emulator-5556`, Android 16/API 36, x86_64. Cambios de producto en el [PR #4](https://github.com/yonielvegas/GeoAlarm/pull/4).

| Verificación | Resultado observado |
|---|---|
| `dart format lib test integration_test test_driver` | Formato aplicado, 8 archivos evaluados. |
| `flutter analyze --no-pub` | Sin hallazgos. |
| `flutter test --coverage --no-pub` | 17 casos aprobados, 15 de dominio y 2 de widget. |
| `coverage/lcov.info` | `lib/domain/geofence.dart`: 39/39 líneas, 100 %. El informe mide Dart. La cobertura de Kotlin queda sin medir. |
| `flutter test integration_test -d emulator-5556` | Compiló e instaló debug. El inicio de DDS falló y ADB perdió la conexión durante los intentos con DDS. |
| Integración, reintento con `--no-dds` | Los tres casos Android SQLite pasaron individualmente. La suite salió con código 1 por `streamListen: invalid 'streamId'` del comparador de imágenes del lanzador Flutter. |
| `flutter build apk --release` | Aprobado, 50.2 MB. El primer intento con `--no-pub` falló por el registrador de `integration_test`; la compilación con regeneración lo resolvió. |
| Firma e instalación APK release | `apksigner verify --print-certs` y `adb install -r` aprobados. `am start -W` devolvió `Status: ok`; proceso presente. Certificado Android Debug, apto para instalación de demostración. |
| AndroidJUnitRunner en API 36 | 5 casos aprobados, 0 fallas, 0 errores. Tres casos SQLite y dos regresiones de las acciones de notificación. Ver [informe XML de instrumentación](android-api36.xml). |
| Integración con flutter drive | La conexión ADB al servicio de la VM se cerró antes de recoger resultados. |
| CI de GitHub | Formato, análisis, suite Dart y publicación de cobertura aprobados en la [ejecución del PR](https://github.com/yonielvegas/GeoAlarm/actions/runs/47870814294). La ejecución concluyó correctamente, compiló el APK y publicó el artefacto. La [ejecución del ajuste final](https://github.com/yonielvegas/GeoAlarm/actions/runs/47873691148) se inició tras el siguiente push. |
| GPS en emulador, variante release | Se observó el servicio de ubicación foreground. Con la app en segundo plano y Wi-Fi y datos móviles deshabilitados, se inyectó una posición dentro del radio. Al volver a la app apareció la llegada. Detener alarma retiró el servicio. |
| Pruebas físicas F-01–F-08 | Pendientes. ADB detectó únicamente el emulador. El director indicó que por el momento no puede conectar un teléfono y solicitó el APK para transferirlo. |

SHA-256 del APK local: `c59c3017d826ef2cf84e82ef32eae0d03a0a04c05824b13b831e816b7540691e`.

Para reproducir los casos físicos y registrar evidencia, véase el [plan de pruebas](test-plan.md). Incidencias relacionadas del SDK: [registro de plugins al compilar sin pub](https://github.com/flutter/flutter/issues/169336) y [comparador de integración sin DDS](https://github.com/flutter/flutter/issues/187984).

La iteración posterior se registra en [resultados de GeoAlarm 0.2](test-results-0.2.md).


## GeoAlarm 0.3.1+6 · 6d35422

| Comprobación | Resultado |
|---|---|
| Formato y análisis estático | Aprobados |
| Flutter unitarias y widgets con cobertura | 28/28 |
| Integración Flutter en emulador Android 16 | 6/6 |
| Instrumentación Android 16 | 22/22 después de preparar explícitamente la alarma desactivada en el fixture de arranque |
| APK release | Compilado. Paquete com.geoalarm.geoalarm, versión 0.3.1, código 6, certificado coincidente con 0.3.0+5 |
| Evidencias visuales | Nueve estados y referencia anterior, revisados en Flutter headless. El emulador se desconectó durante el intento de captura |
| Aceptación física | Pendiente en HONOR Magic5 Lite |

SHA-256 del APK: 45C8FFAD27D80FF4C124999EFB32085F38371CDE18C7D7FC77B7B3108963CA33. [Ejecución CI de la candidata](https://github.com/yonielvegas/GeoAlarm/actions/runs/48374288532). [Capturas y método](evidence/0.3.1/README.md).
