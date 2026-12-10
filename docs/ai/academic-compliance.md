# Matriz de cumplimiento académico

Base de evaluación: encargo de GeoAlarm del 7 de diciembre de 2026. Presentación el 14 de diciembre. Entrega el 16 a las 5:30 p. m. La guía oficial independiente queda sin localizar.

| Criterio | Evidencia y estado |
|---|---|
| Outcome, requisitos, aceptación y backlog | [Especificaciones](../specs/requirements.md), [criterios](../specs/acceptance-criteria.md) y [backlog](../specs/backlog.md), con el [antecedente original](../01-requerimientos.md). |
| Arquitectura y modelo | [Diagrama final](../architecture/diagrama-final.md), [datos](../specs/data-model.md) y [API](../specs/api.md). El [diagrama original](../architecture/diagrama-original.md) queda sin localizar. |
| App y GPS Android | Servicio foreground, mapas, búsqueda, almacenamiento, ajustes y simulación en el [PR #4](https://github.com/yonielvegas/GeoAlarm/pull/4). Casos físicos pendientes. |
| Pruebas y artefacto | Análisis limpio, 17 pruebas aprobadas, 100 % de líneas del dominio Dart, APK release firmado e instalado en emulador. Integración y limitaciones en [resultados](../testing/test-results.md). |
| Git, GitHub y CI | Tres [issues](https://github.com/yonielvegas/GeoAlarm/issues), commits y PR enlazados. [Ejecución de CI](https://github.com/yonielvegas/GeoAlarm/actions/runs/47870814294). Revisión humana e integración de ramas pendientes. |
| Agentes, MCP, skills y bitácora | [Registro de agentes](agents.md), [bitácora](ai-development-log.md), [AGENTS.md](../../AGENTS.md) y siete skills. El MCP de GitHub devolvió 404. Git y REST autenticado permitieron publicar evidencia. |
| Laboratorios | 16 de 16 guías Word revisadas. [Cobertura y aplicación](laboratory-coverage.md). |
| Feedback y presentación | [Presentación de cinco diapositivas](../presentation/GeoAlarm-UTP.pptx) y [guion de 3:45](../presentation/guion.md). El director solicitó APK para instalar en su teléfono. La sesión física y el feedback de uso permanecen pendientes. |

## Evidencia de 0.3.0

Las cifras de pruebas, CI y artefacto de la matriz anterior corresponden a la entrega previa.

| Criterio | Evidencia y estado |
|---|---|
| Requisitos y trazabilidad | [#6](https://github.com/yonielvegas/GeoAlarm/issues/6), [#7](https://github.com/yonielvegas/GeoAlarm/issues/7), [#8](https://github.com/yonielvegas/GeoAlarm/issues/8), [#9](https://github.com/yonielvegas/GeoAlarm/issues/9), [#10](https://github.com/yonielvegas/GeoAlarm/issues/10), [#11](https://github.com/yonielvegas/GeoAlarm/issues/11), [#12](https://github.com/yonielvegas/GeoAlarm/issues/12), [#13](https://github.com/yonielvegas/GeoAlarm/issues/13) y [criterios de aceptación](../specs/acceptance-criteria.md#criterios-030-pendientes). Incidencias y comentarios de asignación consultados mediante GitHub MCP. |
| Diseño e integración | [Arquitectura](../specs/architecture.md), [modelo de datos](../specs/data-model.md) y [PR documental #5](https://github.com/yonielvegas/GeoAlarm/pull/5). Contratos del candidato pendientes de cotejo. |
| Pruebas y artefacto | [Protocolo físico HONOR](../testing/test-plan.md#protocolo-030-en-honor-magic5-lite) preparado. Pendientes la ejecución física, la evidencia del candidato y el enlace a la ejecución CI coordinada por el orquestador. |
| Feedback | Los reportes de campo en [#6](https://github.com/yonielvegas/GeoAlarm/issues/6), [#7](https://github.com/yonielvegas/GeoAlarm/issues/7) y [#8](https://github.com/yonielvegas/GeoAlarm/issues/8) sustentan la priorización. La repetición con el candidato sigue pendiente. |


## Ajuste 0.3.1

0.3.1 reutiliza el diseño modular y la instrumentación del proyecto. Las issues #22–#26 relacionan diseño Flutter, persistencia y pruebas. Consultar la bitácora para delegaciones reales y la matriz existente para cobertura de las 16 guías.
