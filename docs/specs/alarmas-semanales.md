# GeoAlarm 0.2 · Alarmas semanales y rediseño

La barra inferior contiene Inicio, Alarmas, Historial y Ajustes. El rediseño usa superficies azules translúcidas, blur recortado a cada tarjeta y Material 3 claro/oscuro. El icono de launcher combina un pin y una campana. Inicio dibuja los radios y marcadores de las alarmas elegibles hoy. Tocar un marcador abre Alarmas y lleva esa fila al primer lugar. El corazón se guarda en la misma alarma y sus destinos aparecen en Inicio.

## Programa y persistencia

- Una alarma nueva empieza inactiva. Su configuración incluye un identificador SQLite, nombre, etiqueta de destino, coordenadas, radio, máscara semanal de siete bits con lunes en el bit 0, favorito, sonido, vibración y marcas de creación y edición. La migración v1 → v2 conserva los registros y hace visibles los favoritos anteriores.
- Una alarma habilitada queda elegible todo el día local si tiene seleccionado ese día. Desactivar solo por hoy guarda la fecha local y la pausa vence al cambiar de día. Desactivar siempre apaga la programación hasta que el usuario la reactive.
- Android evalúa todas las alarmas elegibles con cada posición GPS reciente. Si varias entradas coinciden, se encolan en memoria y la confirmación libera la siguiente alerta. El enclavamiento SQLite evita repeticiones mientras la persona permanece dentro. Dos lecturas exteriores separadas por al menos tres segundos y situadas más allá del radio, 25 m y la incertidumbre de la lectura habilitan una nueva entrada el mismo día.
- Guardar o editar aplica los cambios en SQLite. Activar y pausar usan un método separado. Las preferencias globales de sonido y vibración sirven de valor inicial. Cada alarma conserva sus propios valores. Ajustes incluye una prueba de alerta con los valores globales.

## Estado de Android

- Mientras exista una alarma programada, el servicio de ubicación muestra una notificación permanente y supervisa los días elegibles. Al reconocer la llegada puede retomar la supervisión de las alarmas restantes. Al desactivar la última programación, el servicio se retira si no hay una llegada abierta.
- Un tono local usa el canal de volumen de alarma de Android y la vibración usa la configuración del destino. La notificación adicional de llegada tiene un canal de prioridad alta independiente. La notificación permanente permite detener el aviso aunque el usuario deshabilite la notificación adicional.
- Al reabrir GeoAlarm se reanuda la supervisión si hay alarmas habilitadas y permiso preciso. Android puede reiniciar el servicio según su política. Una llegada persistida antes de una interrupción se presenta para confirmación sin repetir el audio.
- Tras reiniciar el teléfono, el receptor intenta iniciar la supervisión si existe una programación y se concedió ubicación en segundo plano. Si falta ese permiso, intenta publicar un aviso para que el usuario abra GeoAlarm. La opción Permitir siempre se concede explícitamente en los ajustes de Android. El reinicio automático depende de permisos, fabricante y restricciones del sistema. Forzar detención exige volver a abrir la app. [Restricciones de Android](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start)
- Los modos No molestar y el volumen de alarma pueden afectar lo que se oye. La configuración real del dispositivo y la ruta física se verifican con el protocolo de pruebas.

## Búsqueda

Android Geocoder busca por nombre con idioma es-PA, límites geográficos de Panamá y expansión de la consulta con el país. Una posición reciente en Panamá sesga la primera consulta y ordena los candidatos locales por distancia. El filtro de coordenadas y país excluye homónimos de España. El usuario confirma un resultado sugerido o elige un punto del mapa o coordenadas. La disponibilidad de un comercio concreto depende del proveedor. [Android Geocoder](https://developer.android.com/reference/android/location/Geocoder)

## Persistencia 0.2.2

TripService solicita GPS de alta precisión sin acumular posiciones en Android 12 o posterior. Mantiene un bloqueo parcial de CPU mientras vigila con el proveedor GPS habilitado. Se libera al desactivar GPS, terminar la supervisión o destruir el servicio. Puede aumentar el consumo durante la vigilancia. Un fallo al publicar estado a Flutter desconecta ese oyente y la supervisión nativa continúa. Se conservan el servicio foreground con notificación, START_STICKY, stopWithTask=false, el calendario SQLite y la recuperación por BOOT_COMPLETED cuando Android concede ubicación en segundo plano. Las políticas de Android y del fabricante pueden limitar el seguimiento. [Restricciones Android](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start)
