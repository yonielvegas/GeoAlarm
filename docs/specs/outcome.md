# Outcome

GeoAlarm busca reducir los casos en que un pasajero del transporte público se pasa de su parada por cansancio o distracción. El pasajero elige el destino, fija un radio y recibe un aviso cuando una ubicación válida alcanza la geocerca.

| Evidencia esperada | Cómo comprobarla |
|---|---|
| El pasajero puede preparar el viaje | Seleccionar el destino, confirmar el radio e iniciar desde Android. |
| El aviso le permite prepararse antes de su parada | Registrar en un viaje real la hora de alerta y de llegada, el radio y las condiciones del dispositivo. |
| El monitoreo continúa con el destino configurado aunque se corte Internet | Desactivar Wi-Fi y datos móviles, obtener una posición GPS nueva y cruzar la geocerca. |
| El pasajero controla el monitoreo y el aviso | Cancelar antes del cruce o detener la alerta tras el disparo. |

La simulación demuestra las transiciones con posiciones sintéticas. La evidencia GPS, de alerta física y de utilidad para el pasajero se obtiene mediante el [plan de pruebas](../testing/test-plan.md).

## Outcome de 0.3.0

El pasajero puede preparar varias alarmas semanales y confiar en que cada edición queda guardada. Con GPS válido y permisos adecuados, debe poder distinguir el aviso de cada destino aunque lleve el teléfono bloqueado y esté escuchando música. Inicio permite orientarse sin perder el destino seleccionado. Historial permite consultar dónde y cuándo sonó una alarma real.

La aceptación requiere observar y medir avisos y continuidad en el HONOR con el APK candidato. El [protocolo físico](../testing/test-plan.md#protocolo-030-en-honor-magic5-lite) cubre reinicio, reentrada y condiciones del dispositivo. Los [criterios 0.3.0](acceptance-criteria.md#criterios-030-pendientes) describen la evidencia pendiente.
