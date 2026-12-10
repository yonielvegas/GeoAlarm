# Requerimientos

| ID | Requerimiento | Estado en la revisión documental |
|---|---|---|
| RF01 | Mapa interactivo, ubicación actual, destino por nombre, coordenadas o toque y vista previa circular. | Integración Android y mapa en desarrollo. |
| RF02 | Validar nombre, coordenadas y radio de 100 a 5000 m. | Validaciones visibles en el dominio Dart. |
| RF03 | Mostrar distancia geográfica y disparar una vez por viaje al llegar al radio. | Haversine y disparo único por armado visibles en Dart. Contrato GPS en desarrollo. |
| RF04 | Monitorear un solo viaje con servicio Android en primer plano, incluso con pantalla apagada y sin Internet con GPS válido. | Integración en desarrollo, pendiente de validación física. |
| RF05 | Notificar seguimiento y llegada, emitir sonido y vibración hasta detener la alerta. | El prototipo simulado muestra aviso y solicita sonido/háptica. Flujo nativo en desarrollo. |
| RF06 | Cancelar el seguimiento y completar la llegada con una acción para detener. | Cancelación visible en Dart. Cierre y persistencia del viaje en desarrollo. |
| RF07 | Simular un acercamiento distinguible del modo GPS. | Recorrido sintético visible en el prototipo. |
| RF08 | Crear, editar y eliminar alarmas, gestionar favoritos, consultar historial y conservar preferencias. | SQLite y pantallas en desarrollo. |
| RF09 | Manejar permisos denegados, ubicación caducada o inválida, GPS desactivado y fallas de conectividad. | Integración y estados en desarrollo. |
| RF10 | Configurar tema, sonido y vibración según disponibilidad del dispositivo. | Secundario a la entrega del flujo crítico. |

Android es la plataforma de entrega. La aplicación opera con datos locales, sin cuentas, backend propio ni IA en ejecución. La experiencia deberá mostrar el estado GPS real y ofrecer ingreso manual si falla la búsqueda. Los detalles de verificación se identifican en [criterios de aceptación](acceptance-criteria.md).


## Ajuste 0.3.1

0.3.1 requiere superficies Glass comunes, creación habilitada con coordenadas de solo lectura, buscador desplegable sobre el mapa, tarjetas expandibles con favoritos primero y hora local de llegadas con segundos. Refs #22–#26.
