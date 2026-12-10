# GeoAlarm · Guion de presentación UTP

Universidad Tecnológica de Panamá · FISC · Tópicos Especiales II · 1GS-242
Proyecto individual · Profesor Regis Rivera · 14 de diciembre de 2026

**Tiempo previsto: 3:45**, con 15 segundos de margen. Las preguntas quedan fuera de la exposición. Los tiempos son una pauta para el ensayo.

## 1. Portada · 0:00–0:25

«Buenos días. GeoAlarm es mi proyecto semestral de Tópicos Especiales II. Parte de una situación común en el transporte público: quedarse dormido o distraerse y darse cuenta de que la parada ya pasó. La propuesta es preparar una alarma antes del viaje y recibir un aviso al acercarse».

## 2. Outcome y regla de disparo · 0:25–1:05

«El resultado esperado es que el pasajero tenga tiempo para prepararse antes de bajar. Elige un destino y fija un radio entre 100 metros y 5 kilómetros. El círculo en el mapa representa ese umbral. El motor en Dart calcula la distancia geográfica con Haversine. Una distancia igual o menor que el radio dispara una alerta una sola vez por armado. El radio se decide según el margen que necesita el pasajero y las condiciones del recorrido».

## 3. Arquitectura del incremento · 1:05–1:55

«El incremento inicial une un formulario Flutter con el motor de geocercas y un recorrido sintético. El diagrama original no se localizó. Este esquema inicial se reconstruyó a partir del prototipo. El diseño documentado separa dos rutas. En la simulación, Flutter usa el motor Dart. Para un viaje real, el servicio Android en primer plano recibe el GPS, evalúa la geocerca y emite el aviso. SQLite guarda la configuración y el historial. Pasaron tres casos SQLite por separado. El runner de Flutter falló por DDS y flutter drive perdió la conexión ADB. AndroidJUnitRunner con Gradle connectedDebugAndroidTest confirmó 3/3 casos SQLite en API 36, con 0 errores y 0 fallas. La ejecución CI 47870814294 fue exitosa».

## 4. Evidencia del desarrollo con IA · 1:55–2:40

«La bitácora registra los aportes de los agentes. En GitHub están los issues uno, dos y tres, y el PR cuatro permanece abierto en borrador. La diapositiva muestra tres commits de la rama de Android. El análisis salió limpio y pasaron diecisiete pruebas Dart y de widget. La cobertura fue de treinta y nueve de treinta y nueve líneas del dominio Dart. Kotlin queda sin medición».

## 5. Recorrido simulado y validación pendiente · 2:40–3:45

**Si el ensayo previo en Android confirma el flujo**, abre un destino, verifica el radio y pulsa **Simular viaje**. Señala el rótulo **Sin GPS real**, la distancia y **Detener alarma** si aparece. Reserva hasta 30 segundos para la interacción.

«Este recorrido corresponde al modo de prueba. Las posiciones son sintéticas. La distancia se reduce conforme el recorrido se acerca al destino. Cuando alcanza el radio, la interfaz debe pasar a llegada y ofrecer detener el aviso».

**Si el ensayo o la demo fallan**, utiliza el esquema de la diapositiva. «Presento el recorrido previsto en el código. Elijo el destino, armo la geocerca y la simulación entrega posiciones cada vez más cercanas hasta alcanzar el umbral. El recorrido se muestra aquí como esquema».

**Cierre para ambas variantes.** «En el emulador Android 16, el APK release confirmó el servicio GPS en primer plano con posiciones inyectadas. La geocerca disparó en segundo plano con Wi-Fi y datos deshabilitados, y pude detener la alarma desde la app. La validación física queda pendiente».

## Preguntas técnicas probables

**¿Por qué usar Haversine?** Calcula la distancia sobre una aproximación esférica de la Tierra. El disparo compara esa distancia con un radio en metros. El trayecto por calles puede ser más largo.

**¿Qué ocurre justo en el borde o si la primera muestra ya está dentro?** El motor Dart acepta distancia menor o igual al radio. La primera muestra evaluada dentro puede disparar.

**¿Cómo evita duplicados?** Al disparar, el monitor Dart pasa a `triggered`. Las actualizaciones posteriores solo se evalúan en estado `monitoring`. Falta validar el ciclo de vida Android.

**¿Funcionará sin Internet?** La detección usa destino almacenado, GPS válido y cálculo local. La búsqueda y las teselas pueden requerir conectividad. El cruce sin conexión se comprobó en el emulador con posiciones inyectadas. Falta validarlo con GPS real en un teléfono.

**¿Qué sucede si el GPS pierde precisión o deja de actualizar?** El diseño del servicio prevé descartar muestras antiguas o insuficientemente precisas y ocultar la distancia cuando caduque. Su comportamiento en Android queda pendiente de verificar.

**¿Por qué un servicio en primer plano?** Está previsto para mantener el seguimiento de un viaje activo cuando se bloquea la pantalla o se cambia de aplicación, con una notificación visible según los permisos. Debe validarse frente al ciclo de vida y las restricciones de batería del dispositivo.

**¿Qué cubren las pruebas escritas?** Hay casos de coordenadas inválidas, distancia, límite de geocerca y estados. También hay una prueba de arranque de interfaz y casos de persistencia mediante el puente Android. El análisis está limpio y pasaron 17 pruebas Dart y de widget, incluida la prueba de caducidad de ubicación. La cobertura es de 39/39 líneas del dominio Dart. Kotlin sigue sin medirse. Los tres casos SQLite pasaron individualmente. El runner Flutter falló por DDS y flutter drive perdió la conexión ADB. AndroidJUnitRunner con Gradle connectedDebugAndroidTest confirmó 3/3 casos SQLite en API 36, con 0 errores y 0 fallas. La ejecución CI 47870814294 fue exitosa.

**¿Dónde intervino la IA?** Los subagentes apoyaron el análisis, la arquitectura, UX, QA, revisión y documentación. La bitácora registra tareas y herramientas. La aplicación no incorpora IA.

**¿Por qué es release si tiene firma Debug?** Release identifica la variante de compilación. La firma Android Debug verificada identifica la clave usada para firmar este APK de 50.2 MB.

## Evidencia para abrir durante las preguntas

- [Outcome](../specs/outcome.md) y [criterios de aceptación](../specs/acceptance-criteria.md)
- [Motor Dart](../../lib/domain/geofence.dart) y [diagrama de integración](../architecture/diagrama-final.md)
- [Bitácora de desarrollo con IA](../ai/ai-development-log.md)
- [Pruebas unitarias](../../test/geofence_test.dart), [prueba de widget](../../test/widget_test.dart), [pruebas de integración](../../integration_test/native_storage_test.dart) y [plan de pruebas](../testing/test-plan.md)

[Issues #1, #2 y #3](https://github.com/yonielvegas/GeoAlarm/issues) y [PR #4 abierto en borrador](https://github.com/yonielvegas/GeoAlarm/pull/4). Rama `feature/geoalarm-android`. Commits de referencia `e727335`, `b959119` y `1be7fbb`.

Evidencia actualizada el 7 de diciembre de 2026.
