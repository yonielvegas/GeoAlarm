# Selección de tono por alarma

SQLite v3 agrega dos columnas anulables a `alarms`.

| Campo | Tipo | Uso |
| --- | --- | --- |
| `toneUri` | TEXT | URI de contenido del tono Android o del documento SAF. NULL selecciona el tono incluido de GeoAlarm. |
| `toneTitle` | TEXT | Etiqueta de presentación del tono seleccionado. NULL muestra «Tono de GeoAlarm». |

La migración conserva los registros existentes. Una actualización parcial que omite ambas claves conserva el tono. Elegir GeoAlarm envía ambas claves con valor nulo. Android conserva los permisos de lectura otorgados por SAF entre reinicios. El servicio lee la URI junto con las opciones de sonido y vibración de cada alarma. Si falla el acceso o la reproducción del tono personalizado, abre el recurso de GeoAlarm.

El historial conserva los registros de simulaciones de versiones anteriores. La simulación actual comparte el reproductor nativo con las llegadas y termina sin insertar filas.
