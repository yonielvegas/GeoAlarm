# Reglas de negocio

| ID | Regla |
|---|---|
| BR01 | El nombre debe contener texto. Latitud y longitud finitas en ±90° y ±180° respectivamente. Radio finito de 100 a 5000 m, con extremos incluidos. |
| BR02 | La distancia se expresa en metros en línea recta. Una posición aceptada a distancia menor o igual al radio dispara la alarma, incluso si es la primera muestra del viaje. Dart usa Haversine. Validar el mismo límite con vectores compartidos en Android. |
| BR03 | Una alarma guardada es una configuración. El viaje pasa de activa a disparada y luego a completada al detener la alerta. Puede quedar cancelada antes del disparo. El servicio confirma el inicio antes de mostrar activa. |
| BR04 | Admitir un viaje en curso a la vez, incluida la llegada pendiente de detener. Serializar inicio, actualización y cierre. Confirmar el disparo una vez por identificador de viaje antes de emitir efectos. Descartar callbacks tardíos tras cancelar. |
| BR05 | Evaluar solo muestras válidas, recientes y con precisión aceptable. Si la muestra vence, ocultar posición y distancia actuales y mostrar el estado GPS aunque no llegue ningún callback nuevo. El umbral y la política de precisión deben contrastarse con el código y las pruebas Android. |
| BR06 | Ante permiso revocado, detector de ubicación deshabilitado o servicio interrumpido, comunicar la causa y reconciliar el estado persistido. Al cancelar se retira la notificación de seguimiento. Al disparar cesa la escucha GPS y al detener se liberan sonido, vibración y notificación de llegada. |
| BR07 | La simulación conserva una etiqueta visible, incluso en llegada, y sus viajes archivados se distinguen del GPS real. El manejo de la geocerca real depende de ubicación válida y permisos del dispositivo. |
| BR08 | La alerta y el monitoreo pueden verse afectados por restricciones del sistema. Verificar pantalla apagada, segundo plano y operación sin Internet en el APK de entrega. |

El motor Dart distingue `idle`, `monitoring`, `triggered`, `completed` y `cancelled`. Android calcula Haversine por separado y descarta lecturas de más de 20 segundos o con precisión reportada mayor que 100 m. Para disparar exige además precisión de hasta la mitad del radio.

Cada acción de notificación valida el identificador y la fase del viaje. Una cancelación atrasada conserva la alerta de llegada. Si SQLite falla durante el disparo, el servicio conserva la alerta en memoria y muestra el error de almacenamiento. Detener la alerta libera los recursos aunque el historial falle. Una interrupción con el viaje activo puede quedar registrada como cancelación al reconciliar SQLite.

La programación 0.2 añade elegibilidad por fecha local, pausa por hoy y reclamo transaccional de cada llegada. Véanse las [reglas semanales](alarmas-semanales.md).
