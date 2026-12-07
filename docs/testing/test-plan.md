# Plan de pruebas

Estado inicial del plan: pendiente de ejecución. El dominio y un smoke test de widget existen en el árbol revisado. La [prueba de almacenamiento escrita](../../integration_test/native_storage_test.dart) cubre escritura, lectura, actualización y borrado a través del canal nativo para alarmas, favoritos e historial. Reapertura, preferencias y ejecución de la prueba requieren validación adicional en Android.

| ID | Nivel | Procedimiento y salida esperada |
|---|---|---|
| U01 | Unidad | Extremos válidos, valores fuera de rango, NaN, infinito y nombre vacío. Cubrir coordenadas y radios de 100 y 5000 m. |
| U02 | Unidad | Comparar distancia con referencias independientes, incluido antimeridiano. Inyectar muestras justo fuera, justo dentro y en el límite de la geocerca. Debe dispararse solo dentro y en el límite. |
| U03 | Unidad | Verificar disparo inicial dentro, duplicados, cancelación, callback tardío, cierre idempotente y rechazo de un segundo viaje en curso. |
| U04 | Unidad | Inyectar reloj y muestras válidas, antiguas, fuera de orden e imprecisas. Al vencer retirar distancia y evitar disparo. Al recuperar muestra aceptable reevaluar sin duplicados. |
| W01 | Widget | Mostrar error de validación, modificar radio, verificar estados vacíos y permisos. Confirmar que iniciar, cancelar y detener se mantienen accesibles con 320 dp y texto ampliado. |
| W02 | Widget | Avanzar y cancelar una simulación mediante reloj de prueba. Comprobar rotulado, una sola llegada y ausencia de callbacks tras desmontar. |
| I01 | Android | Crear, editar y eliminar alarmas con SQLite, guardar favorito y ajustes y comprobar cambios y viajes al reabrir. |
| I02 | Android | Inyectar posiciones en emulador. Verificar notificación, disparo único, cancelación y detención desde app y notificación. Probar permisos concedidos, denegados y revocados. |
| I03 | Android | Seleccionar por nombre, toque y coordenadas. Cortar la conexión y comprobar alternativa manual y seguimiento con destino local. |

```powershell
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test --coverage
flutter test integration_test -d ID_DISPOSITIVO
flutter build apk --release
```

Ejecutar desde la raíz cuando existan las rutas de integración. Calcular cobertura de líneas críticas Dart con LF y LH en `coverage/lcov.info`. Objetivo ≥90 %. La cobertura Dart no mide Kotlin. Medir la lógica crítica nativa por separado cuando exista instrumentación y documentar el alcance de ambas cifras.

## Protocolo físico con APK release

Registrar SHA-256, versión de Android, modelo, permisos, configuración de batería, volumen, conectividad, radio y horas de inicio, cruce estimado y alerta. Hacer los cruces a pie en un lugar seguro o como pasajero durante un viaje real.

| ID | Condición | Aprobación |
|---|---|---|
| F01 | GPS real, iniciar fuera y caminar hacia el destino | Distancia actualizada y alerta única en la primera muestra válida en el límite o dentro. |
| F02 | Pantalla apagada desde antes del cruce | El servicio continúa y la alerta se percibe con el teléfono bloqueado. |
| F03 | App en segundo plano, repetir con ahorro de batería | Seguimiento y llegada observados. Registrar los resultados de cada configuración y cualquier interrupción. |
| F04 | Destino configurado, Wi-Fi y datos desactivados | Con una posición GPS nueva, continúa el seguimiento y se dispara la alarma. |
| F05 | Sonido y vibración habilitados, repetir con vibración desactivada | Cada canal se percibe según la configuración y ambos cesan al detener la alarma. |
| F06 | Cancelar antes de cruzar | Se libera el monitoreo, se retira la notificación y no hay alerta posterior. |
| F07 | Desactivar ubicación y revocar permisos en pruebas separadas | Se retira la distancia caducada y se informa la causa y la acción disponible. |
| F08 | Trayecto real como pasajero | Registrar si el aviso dio tiempo para prepararse antes de la parada. |

Todos los casos físicos quedan pendientes. Registrar ID, versión, comando y código de retorno cuando apliquen, esperado, observado, estado, evidencia y ticket de defecto. Evitar coordenadas personales en los registros compartidos.

## Instrumentación Android en Windows

Con el emulador arrancado y el SDK y el JDK configurados, ejecuta desde la raíz:

```powershell
flutter pub get
$target = (Resolve-Path 'integration_test/native_storage_test.dart').Path
Push-Location android
.\gradlew.bat app:connectedDebugAndroidTest "-Ptarget=$target" "-Ptarget-platform=android-x64"
Pop-Location
```

El parámetro de plataforma corresponde al emulador x86_64. En un dispositivo ARM64 usa android-arm64. Gradle deja el XML de resultados en build/app/outputs/androidTest-results/connected/debug.
