# Criterios de aceptación

| ID | RF | Dado / Cuando / Entonces |
|---|---|---|
| AC01 | RF01, RF09 | Con conexión y proveedor disponible, al buscar un nombre aparece una lista seleccionable. Una selección, toque o coordenada válida actualiza el marcador y círculo. Una falla deja utilizable la entrada manual. |
| AC02 | RF02 | Al editar una alarma, se aceptan 100 y 5000 m y se bloquea guardar o iniciar con radio fuera de rango, coordenadas inválidas o nombre en blanco. |
| AC03 | RF03, RF04 | En viaje activo, una lectura válida fuera muestra distancia sin disparar. La primera lectura válida en el límite o dentro dispara una vez. Pulsar inicio dos veces conserva un solo viaje. |
| AC04 | RF04, RF09 | Con destino configurado, GPS válido y sin red, la distancia se actualiza y la alarma se dispara al entrar. Repetir con pantalla apagada y en segundo plano. |
| AC05 | RF05, RF06 | Al dispararse, la alerta se puede detener y el viaje se completa una sola vez. Se comprueban sonido, vibración y notificaciones según preferencias y permisos. |
| AC06 | RF06 | Al cancelar antes de llegar se detiene el servicio y se registra una cancelación. Cruzar después no provoca alerta ni reaparece distancia activa. |
| AC07 | RF07 | Al ejecutar y completar o cancelar un recorrido sintético, la interfaz y el historial lo identifican como simulación. |
| AC08 | RF08 | Tras crear, editar y eliminar alarmas y guardar favoritos y ajustes, cerrar y reabrir conserva los cambios. El historial recupera el resultado de cada viaje. |
| AC09 | RF09 | Al denegar permisos, desactivar GPS o dejar vencer la última muestra, la interfaz explica el estado, retira la distancia vigente y no dispara con esa muestra. |
| AC10 | RF10 | Tras cambiar tema o preferencias de alerta y reabrir, la interfaz refleja el ajuste y la alerta se comporta según lo configurado y permitido. |

Los criterios deben evaluarse con el [plan de pruebas](../testing/test-plan.md).
