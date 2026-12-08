# GeoAlarm · Evidencia de compactación (#10)

[Inicio antes](antes-inicio.png) · [Inicio después](despues-inicio.png)

Las capturas se renderizaron con el motor de pruebas de Flutter 3.50.2 a 390 × 844 dp, con tema claro, el mismo conjunto de alarmas de prueba y teselas fuera de línea. La base es `b770912` y el cambio visual es `5703cf9`. El mapa pasa de 340 a unos 405 dp de altura y conserva el control de centrado y la atribución. Ambos controles de entrada caben en una fila y se ve el nombre con el subtítulo de la alarma favorita.

La prueba `test/compact_ui_test.dart` comprueba Inicio, Alarmas y Ajustes a 320 × 640 dp con texto al 200 %, acceso a los controles y objetivos táctiles de 48 dp. La primera pasada detectó un botón de centrado de 40 dp y la versión final lo amplió a 48 dp. La suite Flutter completa pasó 22 pruebas.