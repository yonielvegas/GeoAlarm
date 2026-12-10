# Cobertura de los 16 laboratorios

El analista revisó el texto de las 16 guías Word. Se encuentran en la carpeta de la asignatura `1. Laboratorios o Talleres`, bajo `Laboratorio #N/DSaIA-LabN.docx`. El primer archivo se llama `DSaIA-Lab1 (1).docx`. Documentación corroboró el inventario, incluidas copias PDF para los laboratorios 1–15 y material adicional del 16 bajo el 15. La revisión documentada se centró en las guías Word.

| Lab | Concepto revisado | Aplicación y evidencia en GeoAlarm |
| --- | --- | --- |
| 1 | Autocompletado y revisión | Los casos de geocerca aportan un punto de verificación para futuras sugerencias. El uso de autocompletado no consta. |
| 2 | Chat con contexto e iteración | Hubo instrucciones y resultados de agentes en la conversación. El uso del flujo de chat web del laboratorio no consta. |
| 3 | Edición multiarchivo y revisión del diff | Flutter recibió cambios en varios archivos. Queda pendiente la revisión del diff de integración Flutter–Android. |
| 4 | Web Builder y revisión visual | UX evaluó el prototipo a nivel estático. Queda pendiente la verificación visual Android. |
| 5 | Inferencia local y privacidad | La inferencia local no consta. El caso de GPS sin red tiene su propia validación física. |
| 6 | RAG y respuestas con fuentes | La auditoría cita guías y archivos. La ejecución de un flujo RAG no consta. |
| 7 | Herramientas, recursos y prompts MCP | La bitácora registra una consulta real al MCP de GitHub. La ejecución de MCP Inspector no consta. |
| 8 | Ciclo de agente con herramientas y observaciones | La auditoría documentó acciones, resultados y límites de acceso. |
| 9 | Skills reutilizables | Se escribieron siete `SKILL.md` para el proyecto. Falta observar su selección en encargos reales. |
| 10 | Agente CLI con supervisión y Git | Se inspeccionó Git local. La validación del incremento mediante commits y pruebas queda pendiente. |
| 11 | Defensa ante instrucciones externas | Aplicable al tratamiento de documentos y resultados externos como datos. Ejercicio adversarial sin evidencia. |
| 12 | Delegación asíncrona, PR y revisión | Hay informes de encargos reales y revisión estática. Falta la cadena issue, rama, PR y checks. |
| 13 | Desarrollo guiado por especificaciones | Hay outcome, requisitos y criterios versionables. Falta cerrar la trazabilidad con resultados de ejecución. |
| 14 | Salidas estructuradas y reglas deterministas en n8n | Aplicable a estados y comandos del monitor. La ejecución de n8n no consta. |
| 15 | Decisiones tipadas e incertidumbre | QA escribió casos de entradas inválidas. El arquitecto propuso vigencia y precisión GPS. Falta validar su manejo nativo. |
| 16 | Colaboración multiagente, MCP, CI y artefacto | Constan delegación, consulta MCP y workflow escrito. Quedan pendientes PR, checks ejecutados y APK. |

[Agentes](agents.md) · [Matriz académica](academic-compliance.md)

## Trazabilidad en 0.3.0

| Laboratorios | Evidencia y alcance |
|---|---|
| 3, 6 | Diff documental multiarchivo con citas de Android Developers y HONOR en el [plan](../testing/test-plan.md#fuentes-oficiales). La consulta de fuentes documentales aporta evidencia al proyecto. La ejecución de un flujo RAG sigue sin constar. |
| 7, 8 | Consulta real de las ocho incidencias [#6](https://github.com/yonielvegas/GeoAlarm/issues/6)–[#13](https://github.com/yonielvegas/GeoAlarm/issues/13) y sus comentarios con GitHub MCP. Las observaciones se incorporaron a contratos y criterios. MCP Inspector sigue sin evidencia. |
| 10, 12, 16 | Rama documental y [PR #5](https://github.com/yonielvegas/GeoAlarm/pull/5) con trazabilidad respecto a las asignaciones de implementación. Checks, revisión y APK del candidato pendientes de evidencia consolidada. |
| 13, 15 | [Criterios por incidencia](../specs/acceptance-criteria.md#criterios-030-pendientes) enlazan diseño y métodos de prueba. GPS ausente, recuperación y hora histórica desconocida tienen estados explícitos en las especificaciones. Pendiente contrastarlos con resultados del candidato. |
