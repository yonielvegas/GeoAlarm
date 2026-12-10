# Instrucciones para agentes de GeoAlarm

Trabaja desde `geoalarm_inicio`. El usuario es el director del proyecto. Conserva la implementación y el historial existentes. Prioriza el viaje real en Android, con una alarma activa y monitoreo disponible sin Internet cuando exista GPS válido.

## Skills del proyecto

| Trabajo | Guía |
| --- | --- |
| desarrollo | [desarrollo](.agents/skills/desarrollo/SKILL.md) |
| geolocalizacion | [geolocalizacion](.agents/skills/geolocalizacion/SKILL.md) |
| arquitectura | [arquitectura](.agents/skills/arquitectura/SKILL.md) |
| ux-ui | [ux-ui](.agents/skills/ux-ui/SKILL.md) |
| testing | [testing](.agents/skills/testing/SKILL.md) |
| revision | [revision](.agents/skills/revision/SKILL.md) |
| registro-ia | [registro-ia](.agents/skills/registro-ia/SKILL.md) |

Abre las guías pertinentes al encargo. Para cambios de contrato, sigue las [especificaciones](docs/specs/requirements.md) y la [API interna](docs/specs/api.md).

## Coordinación y evidencia

- Asigna objetivos y archivos concretos a agentes reales si la sesión permite delegar. Paraleliza encargos independientes y evita escritura simultánea en los mismos archivos. Registra el resultado de cada delegación y cualquier bloqueo de capacidad.
- En incrementos de producto, vincula issue con criterios, rama de trabajo, cambios, pruebas, revisión y PR hacia `main` cuando el repositorio y los accesos lo permitan. Respeta la protección de rama y conserva el historial. Usa prefijos por rol como `[AI:Developer]`, `[AI:QA]` o `[AI:Docs]`.
- Verifica cada incremento según el [plan de pruebas](docs/testing/test-plan.md). Distingue pruebas escritas, pruebas ejecutadas y restricciones de validación. El rol y la evidencia observada se consultan en [Agentes](docs/ai/agents.md).

Desde GeoAlarm 0.2 aplica la identidad azul con tarjetas translúcidas solicitada en la revisión UX/UI. Conserva los flujos y comprobaciones de la guía UX/UI existente.

## Coordinación de 0.3.0

- Vincula cada cambio a su incidencia y distingue diseño, prueba automatizada y prueba física del mismo candidato. El orquestador consolida la CI y el AI Development Log. Documenta bloqueos con el estado observado y conserva la evidencia histórica.
- Coordina con persistencia antes de cambiar el borrador, el contrato Flutter–Android o la versión SQLite. Coordina recuperación, monitoreo y audio antes de cambiar el diagnóstico o el ciclo de una alerta.
- Usa el [protocolo HONOR](docs/testing/test-plan.md#protocolo-030-en-honor-magic5-lite) para reinicio, reentrada, pantalla apagada, permisos y audio. Identifica APK y dispositivo en cada ejecución y omite coordenadas personales en evidencia compartida.
