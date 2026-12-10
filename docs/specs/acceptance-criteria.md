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

## Criterios 0.3.0 pendientes

Los AC01–AC10 registran la especificación inicial. Para 0.3.0 aplican los siguientes criterios de incremento en los flujos modificados.

| Issue | Aceptación | Evidencia requerida |
|---|---|---|
| [#6](https://github.com/yonielvegas/GeoAlarm/issues/6) | Guardar cinco alarmas distintas. Editar nombre, radio y días bajo el mismo ID durante el monitoreo. Conservar cambios al reiniciar y sincronizar mapa, lista y monitor. Un guardado fallido muestra un error y conserva borrador. | Regresión Android y HONOR H01. |
| [#7](https://github.com/yonielvegas/GeoAlarm/issues/7) | Reiniciar, desbloquear y cruzar sin abrir GeoAlarm. Confirmar GPS y alerta con permisos adecuados. Registrar resultado del arranque y conservar los filtros de día, pausa y habilitación. | Regresión de recuperación y HONOR H02/H05. |
| [#8](https://github.com/yonielvegas/GeoAlarm/issues/8) | Cruzar tres geocercas con pantalla apagada. Repetir al retirar de recientes, sin red con GPS válido y con música. Detener un aviso, verificar continuidad, reentrada y deduplicación. Medir intervalos GPS y latencia observada. | Regresión Android, diagnóstico exportado y HONOR H03–H05. |
| [#9](https://github.com/yonielvegas/GeoAlarm/issues/9) | Actualizar marcador azul y círculo de precisión durante desplazamiento. Centrar con «Mi ubicación». Un gesto suspende el centrado, conserva el marcador activo y mantiene el destino. Gestionar GPS o permiso ausente, caducidad y espera. | Prueba de flujo/cámara y HONOR H05/H06. |
| [#10](https://github.com/yonielvegas/GeoAlarm/issues/10) | Ganar área útil de mapa y densidad en Inicio, Alarmas y Ajustes; preservar atribución, contraste, acciones táctiles de 48 dp cuando sea posible y acceso con texto ampliado. | Widgets y capturas comparativas. |
| [#11](https://github.com/yonielvegas/GeoAlarm/issues/11) | Guardar, configurar y simular mediante iconos con etiquetas; «Manualmente» lleva icono y texto; favorito rojo si guardado y gris en otro caso. Verificar semántica, habilitación y guardado válido. | Pruebas de widgets actualizadas. |
| [#12](https://github.com/yonielvegas/GeoAlarm/issues/12) | Dos tonos distinguibles, vibración independiente, prueba que se puede detener y recurso inaccesible con tono predeterminado. Persistencia al reiniciar y migración sin pérdida. El motor común de simulación y llegada deja historial solo en llegada real. | Regresión de migración/audio y HONOR H07. |
| [#13](https://github.com/yonielvegas/GeoAlarm/issues/13) | Agrupar llegadas reales por fecha local en español y hora descendente. Mapa accesible por icono, estado vacío e invariancia de nombre/destino/radio tras editar o borrar la alarma. Conservar legacy sin inventar horas. | Regresiones de filtrado, navegación y persistencia, y HONOR H08. |
