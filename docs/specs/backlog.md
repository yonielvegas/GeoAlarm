# Backlog

IDs de planificación documental. Asociar tickets, ramas y PRs reales al crear o encontrar sus referencias.

| ID | Incremento | Salida verificable | Dependencias |
|---|---|---|---|
| B01 | Auditoría y requerimientos | Inventario y criterios vinculados a las fuentes verificadas | — |
| B02 | Arquitectura, UX y datos | Flujo, estados, contratos y modelo revisados | B01 |
| B03 | Motor geográfico | Valores de referencia, límites y disparo único | B02 |
| B04 | Mapa y búsqueda | AC01 y AC02, atribución y comportamiento sin red | B02 |
| B05 | GPS y servicio Android | AC03, AC04 y AC09, control del ciclo de vida | B03 |
| B06 | Alertas y cierre | AC05 y AC06, prueba emulador y teléfono | B05 |
| B07 | SQLite, favoritos e historial | AC08 y AC10, persistencia tras reapertura | B02 |
| B08 | Simulación | AC07 y demostración repetible | B03, B07 |
| B09 | Revisión, pruebas y CI | Registro de análisis, suites y cobertura crítica | B04 a B08 |
| B10 | Feedback y entrega | Feedback real, APK verificado y evidencias académicas | B09 |
