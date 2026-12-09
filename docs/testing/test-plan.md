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

## Protocolo 0.3.0 en HONOR Magic5 Lite

Estado de todos los casos: pendiente. Instalar el APK release candidato e identificar versión, commit, SHA-256, Android/API, target SDK, compilación de MagicOS y zona horaria. Preparar tres geocercas separadas, alarmas de control para día no elegible, pausa de hoy y deshabilitación, y dos tonos distinguibles. Hacer los cruces a pie en un lugar seguro o como pasajero.

Registrar antes de cada pasada la configuración de ubicación precisa y en segundo plano, notificaciones y sus canales, GPS, red, ahorro de batería, volumen de alarma, vibración, No molestar y salida de audio. Comparar gestión automática de batería con gestión manual en **Inicio de aplicaciones**, habilitando para GeoAlarm inicio automático, inicio secundario y ejecución en segundo plano si aparecen. Anotar el nombre real de cada opción y los avisos de consumo. Estos ajustes son condiciones de ensayo y su disponibilidad depende de MagicOS.

| ID | Procedimiento | Resultado esperado |
|---|---|---|
| H01 | Guardar cinco destinos distintos. Editar nombre, radio y días de uno mientras se monitoriza. Cerrar, reabrir y reiniciar. | Mismo ID, cinco filas, cambios vigentes y consistencia entre mapa, lista y monitor. |
| H02 | Reiniciar con ubicación en segundo plano concedida. Desbloquear, abrir solo YouTube Music y cruzar una geocerca sin abrir GeoAlarm. Consultar el diagnóstico al terminar. | Se observan intento de recuperación, GPS válido y alerta. Las alarmas de control quedan excluidas. Registrar el bloqueo concreto si el sistema impide arrancar. |
| H03 | Cruzar tres geocercas consecutivas con pantalla apagada y música. Detener cada aviso y seguir el recorrido. Repetir retirando GeoAlarm de recientes y luego sin Wi-Fi ni datos, con GPS válido y música descargada. Repetir con las dos configuraciones de batería. | Tres alertas por pasada, servicio y GPS continuos y sin duplicados. Registrar diferencias por configuración. |
| H04 | Entrar, detener el aviso y permanecer dentro durante varias muestras. Pasar brevemente por el borde, salir hasta confirmar muestras válidas fuera y reentrar el mismo día. | Una alerta inicial, ninguna adicional mientras siga enclavada y una alerta nueva tras la salida confirmada. |
| H05 | Cambiar una condición a la vez: ubicación denegada o revocada, ubicación aproximada, ubicación solo durante uso tras reinicio, GPS apagado y notificaciones denegadas en API 33+. Restaurar cada ajuste y repetir. Registrar aparte una pasada tras detención forzada como límite. | Se distingue bloqueo de arranque, falta de GPS válido y restricción de avisos. Una muestra vencida no dispara. Registrar acción disponible y recuperación observada. El permiso de notificaciones afecta su visibilidad y se comprueba por separado del acceso a GPS. |
| H06 | Desplazarse con Inicio visible, tocar «Mi ubicación», mover la cámara, cambiar de pestaña y volver. | El marcador y el círculo se actualizan. El gesto detiene el centrado, preserva destino y radio, y la suscripción de UI se libera al salir. |
| H07 | Elegir un tono Android y un archivo de audio para dos alarmas. Previsualizar y detener, reiniciar y provocar ambas llegadas con pantalla apagada y YouTube Music. Variar vibración. Volver inaccesible el recurso efectivamente guardado usando un dato de prueba. Simular un recorrido. | Tono y vibración correctos por alarma, tono GeoAlarm ante recurso inaccesible y recursos liberados al detener. Registrar si la música baja, se pausa, sigue o se reanuda y si la alerta es audible. La simulación queda fuera del historial. Si el candidato copió el archivo, borrar el original comprueba la copia, no el fallback. |
| H08 | Confirmar varias llegadas, una simulación y una cancelación. Editar o borrar la alarma tras su llegada y abrir el mapa histórico. Repetir sobre una actualización desde datos previos si se dispone de ella. | Solo llegadas reales, agrupadas por fecha local en español y hora descendente. Mapa conserva destino y radio originales. Eventos antiguos de hora desconocida siguen identificados como tales. |

Para cada pasada anotar ID, condiciones, hora de inicio, arranque del servicio, primera y última muestra válidas, precisión, intervalo GPS observado, cruce estimado, alerta percibida, detención, resultado observado y estado. Calcular latencia aproximada entre cruce y aviso y registrar cómo se estimó el cruce. Si está disponible, adjuntar exportación del diagnóstico sin rutas ni coordenadas personales. Registrar fallos reproducibles con su incidencia y APK. La emulación y la CI se registran con su entorno y alcance propios.

### Fuentes oficiales

- El arranque en segundo plano depende de la versión, target SDK, tipo de servicio y permisos. Desde Android 14 con target 34, revisar el tipo `location` y su permiso específico. [Restricciones de arranque Android](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start) · [Tipos de servicio](https://developer.android.com/about/versions/14/changes/fgs-types-required)
- La ubicación aproximada también limita la precisión en segundo plano. Desde API 33, la denegación de notificaciones afecta su publicación. Android sigue exigiendo una notificación para iniciar el servicio en primer plano. [Permisos de ubicación](https://developer.android.com/develop/sensors-and-location/location/permissions) · [Permiso de notificaciones](https://developer.android.com/develop/ui/compose/notifications/notification-permission)
- La gestión manual de inicio y actividad en segundo plano depende de los ajustes disponibles en la compilación. [Soporte oficial de HONOR](https://www.honor.com/uk/support/content/en-us00414587/)
- Con target Android 15, solicitar foco de audio exige app activa en primer plano o servicio en primer plano. Una URI persistida puede perder acceso si el documento se mueve o elimina. [Foco de audio](https://developer.android.com/media/optimize/audio-focus) · [Selector y permisos URI](https://developer.android.com/training/data-storage/shared/documents-files)


## Prueba física final 0.3.1+6 · HONOR Magic5 Lite

1. Instalar el APK encima de 0.3.0+5. Confirmar que continúan alarmas, favoritos, pausas y tonos guardados.
2. Crear desde mapa, búsqueda y coordenadas manuales. Verificar solo lectura, alta habilitada, intento duplicado y edición de una alarma deshabilitada.
3. En vertical y horizontal, revisar mapa, atribución con tiles reales, lupa, tarjeta seleccionada y controles. Expandir con texto grande, alternar favorito, cancelar borrado y confirmar con una alarma de prueba.
4. Reiniciar sin abrir GeoAlarm. Confirmar notificación y primera lectura válida. Recorrer geocercas con GPS utilizable, pantalla apagada, música y sin red; confirmar continuidad, sonido/vibración e historial AM/PM. Conservar registros diagnósticos si falla. El episodio subterráneo informado carece de causa confirmada.
