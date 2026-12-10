# Diagnóstico Android · #7 y #8

## Contrato para integración

El canal `geoalarm/native` expone `monitoringStatus` y `exportMonitoringLog`. La posición que consume #9 permanece en `snapshot` y `geoalarm/trip`. Los campos del diagnóstico se añaden al mapa existente.

| Campo | Lectura |
| --- | --- |
| `serviceRunning` | Servicio promovido a primer plano |
| `gpsSubscribed`, `gpsSubscriptions` | Listener registrado y número de registros exitosos en la instancia actual |
| `gpsHasFix`, `gpsRecent` | Recibió una posición válida durante la instancia y todavía tiene una lectura de hasta 20 s con GPS y permiso disponibles |
| `lastFixAccuracyM`, `lastFixAgeMs` | Última lectura válida de la instancia, con edad monotónica. Nulos antes de recibirla |
| `eligibleAlarms` | Alarmas habilitadas elegibles hoy según calendario local y pausas |
| `location`, `background`, `notifications`, `gps` | Permisos y GPS del sistema |
| `batteryExempt`, `batterySaver`, `honor` | Exención Android, ahorro del sistema y marca HONOR |
| `recovery` | Último resultado histórico del flujo de arranque. La primera lectura del arranque se registra como `gps_fix` |

`exportMonitoringLog` devuelve las últimas 240 entradas como texto, en orden cronológico. Ajustes permite copiarlas. Incluyen eventos, tiempos, intervalos, precisión, estado interactivo de pantalla, permisos y resultados de alerta. El esquema excluye coordenadas, URI, nombres de destinos y mensajes de excepción.

## Monitoreo

El servicio `location` conserva `START_STICKY` y `stopWithTask=false`. Una suscripción GPS se conserva al refrescar o confirmar una llegada. El WakeLock parcial se mantiene mientras hay suscripción y GPS habilitado, y se libera al desactivar el proveedor o terminar el monitoreo. La persistencia conserva los reclamos de entrada y rearma tras una salida confirmada. Las llegadas que coinciden quedan en cola mientras suena la alerta activa. Antes de despachar se revalidan el estado de la alarma, la frescura de la posición, su precisión y el radio. Una lectura suficientemente precisa fuera del radio retira la entrada. Una lectura ausente, caducada o insuficientemente precisa conserva la espera para reevaluarla con el próximo fix válido.

Se conserva la solicitud de 1 s sin lotes. Radios de 100 m, cruces tangenciales y velocidad alta pueden reducir el tiempo dentro de la zona a pocos segundos. Antes de aplicar un intervalo adaptativo se necesitan medidas de consumo y latencia con GPS real, y una cota de incertidumbre que incluya precisión, velocidad y radio. Se mantiene GPS nativo para operar sin red ni Play Services. GeofencingClient podría aportar redundancia donde haya Play Services, con validación de latencia y deduplicación antes de activarlo. El audio conserva `USAGE_ALARM`, volumen de alarma y reproducción/vibración existentes. No solicita audio focus. La convivencia con música requiere verificación física.

## Protocolo HONOR Magic5 Lite

1. Registrar versión Android/MagicOS, permisos, volumen de alarma, estado inicial de batería y ajustes de Inicio de aplicaciones. Confirmar en MagicOS el inicio automático, inicio secundario y ejecución en segundo plano bajo gestión manual para GeoAlarm.
2. Configurar tres geocercas separadas, una alarma pausada, otra deshabilitada y una fuera del día. Reiniciar, desbloquear y abrir solo el reproductor. Comprobar la notificación y cruzar la primera geocerca. Repetir con GPS apagado y encenderlo sin abrir GeoAlarm. Para probar la llegada pendiente, generar una llegada real con un destino de prueba y deshabilitar sus horarios antes de reiniciar. Confirmar que se restaura el aviso sin reproducir de nuevo.
3. Con pantalla apagada y música, cruzar tres geocercas y confirmar cada llegada desde la notificación. Repetir retirando GeoAlarm de recientes y sin Internet con GPS válido. Verificar tres alertas, continuidad después de confirmar y cero disparos para las alarmas de control. Permanecer dentro de una zona y comprobar que no se repite. Salir hasta confirmar el rearme y volver a entrar.
4. En Ajustes, actualizar el diagnóstico y copiar el registro al finalizar. Anotar hora del cruce con un reloj sincronizado y comparar con `geofence_entry` y `alert`. Para distinguir adquisición de GPS de latencia de alerta, anotar los tiempos desde `gps_subscribed` hasta `gps_first_fix` y revisar `gps_sample` con pantalla apagada. `intervalMs` es el intervalo inmediato entre callbacks, muestreado cada 30 s y ante brechas de al menos 20 s. La latencia física observada sigue pendiente.
5. Revocar ubicación permanente y verificar el bloqueo al arrancar. Si hay detención forzada, abrir GeoAlarm para reactivar manualmente. Si MagicOS retrasa el arranque, distinguir ausencia de `boot_received`, fallo de inicio, falta de lecturas y fallo de alerta por los eventos registrados.

## Evidencia local

- Flutter 3.50.2. `flutter test --no-pub test/geofence_test.dart` pasó 15/15 en i7. En i8, `flutter test --no-pub test/geofence_test.dart test/widget_test.dart` pasó 21/21.
- Regresiones Android añadidas para reapertura SQLite, llegada pendiente sin horarios, tres llegadas consecutivas con confirmación y deduplicación, suscripción única, fallo de registro y caducidad de la lectura.
- `flutter build apk --debug --no-pub` completó en i7 después de la revisión #14 (23,9 s de Gradle) y en i8 tras integrar i7 (27,6 s de Gradle).
- `gradlew.bat :app:assembleDebugAndroidTest --offline` compiló y empaquetó el APK de instrumentación en i8 en 19 s (47 tareas ejecutadas, 97 actualizadas).
- JUnit 4.13.2 ejecutó en la JVM las tres pruebas puras de `MonitoringContinuityTest`: registró una sola suscripción ante solicitudes repetidas, conservó estado inactivo ante registro fallido y validó la caducidad de 20 s. Resultado: 3/3 en 0,021 s.
- Las tres regresiones SQLite nuevas quedaron compiladas y pendientes de ejecución instrumentada en la candidata. La comprobación del proveedor, el recorrido físico HONOR y sus latencias siguen pendientes. No se usó ADB ni emulador.

[Restricciones de inicio de servicios de Android](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start)

Revisión P2 de #8. `MonitoringContinuityTest` pasó 5/5 en la JVM en 0,101 s, con dos casos nuevos de salida durante una alerta activa y espera por GPS o precisión insuficiente. `gradlew.bat :app:assembleDebugAndroidTest --offline --console=plain` completó en 11 s según Gradle (12,26 s de reloj). Android físico sigue pendiente.
