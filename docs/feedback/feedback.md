# Feedback humano

Pendiente de sesión con el director del proyecto o participante autorizado. Este documento registra observaciones de uso reales cuando ocurran.

## Sesión

Pedir al participante que seleccione un destino por el método que prefiera, ajuste el radio, inicie una simulación, identifique si el monitoreo está activo, detenga la llegada y localice el resultado en el historial. En otro intento, pedir que cancele antes de llegar. Si se hace un viaje real, seguir el [protocolo físico](../testing/test-plan.md).

Preguntar qué entendió de la distancia y del estado GPS, cuándo esperaba la alarma y qué acción le costó encontrar. Registrar el texto de la observación con permiso si se atribuye a una persona.

| Fecha y versión | Rol del participante | Tarea | Observación verificable | Decisión y cambio | Issue/PR | Revalidación |
|---|---|---|---|---|---|---|
| Pendiente | — | — | — | — | — | — |

## 7 de diciembre de 2026

El director indicó que por el momento no puede conectar un teléfono y solicitó un APK para transferirlo e instalarlo. Se preparó el archivo de entrega GeoAlarm-Android.apk, copia verificada del APK release. Queda pendiente la evaluación del uso en un teléfono.

## Revisión física posterior a 0.2.0

El director confirmó que el diseño era aceptable. En su teléfono, la simulación mostró la llegada sin sonido ni vibración perceptibles. Informó que «Mi ubicación» no mostraba ni centraba el mapa y que el permiso de ubicación en segundo plano aparecía deshabilitado. Solicitó convertir el monitoreo programado en el flujo normal y mantener abiertos los PR y los issues que requieren validación física.

## Validación física posterior a 0.2.1

El director confirmó que la simulación ya reproduce sonido y vibración correctamente en su teléfono. Solicitó conservarla y centrar la última revisión en la supervisión programada con pantalla apagada, sin la actividad visible y tras reiniciar.


## 2026-12-09 · Recorrido físico en HONOR Magic5 Lite

El director informó que, con la configuración recomendada, GeoAlarm recuperó automáticamente el monitoreo al reiniciar y reconoció destinos en recorridos reales. El APK instalado no se identificó durante esa prueba. Al pasar por debajo de una alarma desde el Metro subterráneo, la alarma no sonó. Una posición GPS no disponible o no válida es una explicación posible. No hubo registros suficientes para confirmar la causa. La iteración 0.3.1 conserva el motor GPS.

La distribución de Historial fue aprobada visualmente. El feedback adicional se registra en #22–#26. Siguen pendientes los escenarios completos de reinicio, cruces consecutivos con pantalla apagada y confirmación en el APK 0.3.1+6.
