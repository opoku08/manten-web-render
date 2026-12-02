# Evidencia verificada de MANTEN

## GitHub · capítulo 5.7

- Repositorio: [opoku08/manten-web-render](https://github.com/opoku08/manten-web-render).
- Rama observada antes de generar el soporte: [main](https://github.com/opoku08/manten-web-render/tree/main).
- Se revisaron 26 commits de la línea de referencia. GitHub atribuye los 26 a la cuenta `opoku08`. Esto no permite atribuir participaciones individuales del equipo.
- El CSV de autoría cuenta commits por módulo según rutas modificadas. Una misma revisión puede pertenecer a varios módulos.
- El archivo `test/revision_roles_hours_test.dart` contiene tres pruebas de widgets: autores y centésimas, asignación según la obra a cargo y menú del operador. En el trabajo previo consta una corrida final de tres aprobadas; esta revisión inspeccionó el archivo, sin ejecutar personalmente Flutter ni recuperar la salida original en rojo.

## Render · Anexo A.4

| Dato | Observado |
| --- | --- |
| Servicio | manten-web |
| Sitio | https://manten-web.onrender.com/ |
| Estado del último despliegue consultado | live |
| Commit | [ef721330ad64397be1ee8b884a678f77d17b4317](https://github.com/opoku08/manten-web-render/commit/ef721330ad64397be1ee8b884a678f77d17b4317) |
| Fin registrado | 02/12/2026 a las 08:37:27, hora de Lima |
| Cambio asociado | Unificación del prefijo de códigos MA en el inventario |

El despliegue de interfaz de roles y horas del 30/11/2026 corresponde al commit 96a12c9 en el historial. El estado de Render no acredita por sí solo un recorrido desde datos móviles.

## Supabase · capítulos 6 y Anexo A.3–A.5

- Una consulta SQL de solo lectura devolvió **13 tablas** en `manten`, **20 máquinas**, **11 obras** y **12 registros de horas** al corte 02/12/2026 10:04:16 Lima. El catálogo también devolvió las claves foráneas y las columnas del esquema. Esto demuestra lectura y catálogo, no instalación limpia ni restauración.
- Ocho migraciones figuran registradas en la base. El archivo SQL lista el contenido almacenado sin ejecutar cambios en producción.
- Logs de la ventana consultada: seis respuestas **401** (tres en inicio de sesión y tres en verificación de sesión). **Sin respuestas 403** de la aplicación en esa ventana. El extracto no identifica el rol ni sustituye una prueba controlada comparativa.
- **p95 = 5.964 ms** sobre las últimas 20 respuestas HTTP 200 registradas para `GET /functions/v1/manten/machines`, según tiempo de ejecución Edge. Método del rango más próximo: 19.º valor tras ordenar 20 duraciones. Mediana **3.229 ms**, mínimo **1.143 ms**, máximo **6.544 ms**. Ventana de la muestra: desde 01/12/2026 17:18:14 hasta 02/12/2026 13:39:48 UTC. El p95 observado supera el umbral de 3 s. Esta muestra histórica no equivale a veinte solicitudes nuevas ni mide la carga de la pantalla en un navegador.

## Figuras de evidencia para completar

| Figura propuesta | Pantalla o salida exacta | RF o apartado |
| --- | --- | --- |
| 7 | URL de Render con rol Administrador, Gestión → Usuarios y roles. Mostrar listado de prueba, sin correos ni credenciales. | RF001–005 |
| 8 | Rol ingeniero o administrador, Máquinas. Mostrar código MA, ficha y obra vinculada. | RF010–018 |
| 9 | Rol operador, Horas de uso. Mostrar fecha, subtotal, saldo y autor de los registros de una máquina de prueba. | RF021–024 |
| 10 | Rol ingeniero, detalle de una obra a su cargo, sección de operarios y acción Asignar operario. | RF051–052 |
| 11 | Rol operador, Paradas de máquina. Mostrar inicio, fin y duración si existe registro cerrado. | RF036–042 |
| 12 | Rol ingeniero, Mantenimiento. Mostrar registro programado o realizado y su máquina. | RF027–035 |
| 13 | Rol ingeniero o administrador, Repuestos. Mostrar solicitudes y su estado. | RF043–050 |
| 14 | Render → servicio manten-web → Events → despliegue activo. Mostrar SHA ef72133 y estado live. | A.4 |
| 15 | GitHub → Commits en main y selector de ramas. Capturar el SHA y la rama, sin datos privados de la cuenta. | 5.7 |
| 16 | Explorador del IDE con lib, test, supabase y public desplegados. | 5.2 y 5.7 |
| 17–18 | Terminal con el resultado auténtico en rojo de una revisión previa y la corrida verde del archivo de pruebas; agregar corrida de la suite disponible. Si se perdió la salida roja, indicar que no pudo recuperarse. | 5.6; A.2 |
| 19 | Supabase, esquema manten en el editor de tablas y salida de la instalación SQL en ensayo, ocultando valores sensibles. | 6.3; Anexo F |
| 20 | Respuestas de autenticación y autorización de una prueba controlada con cuentas de ensayo. Registrar los códigos HTTP observados y ocultar encabezados y tokens. | A.3; RNF01–03 |
| 21 | Supabase → Edge Functions → Logs, con estado y duración de invocaciones. Mostrar el filtro y el intervalo. | A.5; RNF12 |
| 22 | Entorno de ensayo, restauración controlada y comprobación posterior de esquema y conteos. | A.6; B.12 |

Figuras de diagramas: usar los SVG del Anexo F en sus apartados. Conservar la fuente editable y distinguir los modelos reconstruidos de una captura de ejecución.
