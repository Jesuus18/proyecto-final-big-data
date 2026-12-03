# Arquitectura Medallion Polyglot para Iberian Cloud Logistics

Proyecto final de Big Data. Jesús Martínez.

Módulo de Big Data. Tajamar, curso 2026-27.

<div style="page-break-after: always"></div>

## Descripción

### Caso de uso

Iberian Cloud Logistics & E-Commerce S.L. recibe cada día ficheros JSON de clientes y de pedidos con envíos. Los datos llegan con duplicados, nulos, edades y precios imposibles, emails sin "@" y pedidos de clientes que no existen.

### Objetivo

Construir un pipeline completo con Delta Lake, combinar PySpark y Scala en un clúster de un driver y dos workers, dejar tres tablas Gold y conectarlas a Power BI para contestar cuatro preguntas de dirección.

La entrega es un notebook ejecutado, un `.pbix` de tres páginas y un informe ejecutivo. Este README explica cómo se hizo y cómo repetirlo. El informe ejecutivo está en `informe-ejecutivo.md` y en su PDF.

## Arquitectura

![Diagrama de arquitectura](images/arquitectura.png)

1. Landing: el generador del enunciado escribe `raw_customers.json` (167 filas) y `raw_orders_shipments.json` (853 filas).
2. Bronze, en PySpark: guarda los datos tal como llegan en tablas Delta y añade `_ingestion_timestamp` y `_source_file`.
3. Silver, en Scala: aplica las reglas con `Dataset[T]` y case classes (`filter`, `dropDuplicates`, `map` y `joinWith`).
4. Gold, en PySpark: calcula los tres datamarts de ventas, SLA logístico y clientes RFM.
5. Spark SQL contesta las cuatro preguntas y aplica `OPTIMIZE` con `ZORDER BY`.
6. Power BI lee las tres tablas Gold y las presenta en tres páginas.

## Tecnologías

- Spark 3.5.3 y Scala 2.12, la misma versión de Scala que Databricks Runtime 15.4 LTS.
- Delta Lake 3.3.2.
- PySpark, Scala y Spark SQL en un mismo notebook.
- Docker Compose y JupyterLab.
- Power BI Desktop con el conector Spark.

## Por qué un clúster local

El enunciado propone Azure Databricks y el profesor admite Fabric, Databricks o local, intentando primero un clúster. En mi suscripción de Azure for Students no he encontrado un tamaño de la serie D disponible y con cuota en las regiones permitidas que admiten Databricks, y no pedí más cuota. Uso un clúster local en Docker con la misma forma: un master, dos workers fijos con 2 núcleos y 2 GB cada uno, y el driver en JupyterLab.

## Contenido de la entrega

| Ruta | Qué contiene |
| --- | --- |
| `notebooks/Caso_Practico_Medallion_Polyglot_v3.ipynb` | Notebook ejecutado con todos los ejercicios |
| `notebooks/entorno_local.py` | Crea `spark`, `dbutils` y `display` y habilita las celdas `%python`, `%scala` y `%sql` |
| `cluster/` | Dockerfile, `docker-compose.yml`, configuración de Spark y servidor para Power BI |
| `powerbi/Dashboard_Iberian.pbix` | Panel de tres páginas |
| `informe-ejecutivo.md` y su PDF | Respuestas, calidad de datos y evidencias para dirección |
| `images/` | Capturas y diagrama |

## Instalación y ejecución

Necesitamos Docker Desktop y Power BI Desktop. Cada worker usa 2 GB, así que Docker necesita memoria libre para el clúster completo. En mi equipo tiene 15,4 GB.

1. En la carpeta `cluster`, construimos la imagen con `docker compose build`.
2. Levantamos el clúster con `docker compose up -d`.
3. Comprobamos en http://localhost:8080 que hay dos workers en estado ALIVE.
4. Abrimos http://localhost:8888/lab?token=spark y el notebook `Caso_Practico_Medallion_Polyglot_v3.ipynb`.
5. Ejecutamos todas las celdas en orden con Run, Run All Cells.
6. Para Power BI, cerramos el kernel (Kernel, Shut Down All Kernels) y ejecutamos en PowerShell, desde `cluster`, `.\servidor-powerbi.ps1 start`. El metastore Derby solo admite una sesión y el servidor necesita usarlo.
7. Abrimos `powerbi/Dashboard_Iberian.pbix` y pulsamos Refresh. Si pide credenciales, usamos `spark` como usuario y contraseña.
8. Al terminar, paramos el servidor con `.\servidor-powerbi.ps1 stop` y el clúster con `docker compose stop`.

<div style="page-break-after: always"></div>

## Paso a paso

### 1. Clúster y paralelismo

La página del master muestra los dos workers activos con Spark 3.5.3.

![Clúster con dos workers](images/01-cluster-2-workers.png)

La celda PASO 0.2 crea las rutas y la base de datos `iberian_logistics_db` y reparte un RDD de 8 particiones. `sc.defaultParallelism` devuelve 4, los 2 núcleos de cada uno de los 2 executors. Las 8 particiones se procesan entre `iberian-worker-1` e `iberian-worker-2`, con 1.250 registros cada una.

![Reparto entre workers](images/02-paso-02-reparto-workers.png)

Esta es la Evidencia 1 del enunciado. En la Spark UI, pestaña Executors, aparecen el driver y los dos executors activos.

![Spark UI, pestaña Executors](images/03-spark-ui-executors.png)

Al arrancar, `sc.defaultParallelism` devolvía 2 porque los executors aún no se habían registrado. `spark-defaults.conf` hace que la aplicación espere a que estén todos (`spark.scheduler.minRegisteredResourcesRatio` en 1.0, con un máximo de 30 segundos) y entonces devuelve 4.

### 2. Bronze

La función `ingestar_bronze` lee el JSON, añade `_ingestion_timestamp` y `_source_file` (desde `_metadata.file_path`), hace `repartition(4)` y guarda una tabla Delta con `saveAsTable`.

![Filas en Bronze](images/04-bronze-filas.png)

Bronze tiene 167 clientes y 853 pedidos, igual que los ficheros de origen.

### 3. Auditoría de calidad

Contamos los problemas de cada tabla antes de limpiar nada.

![Auditoría de calidad](images/05-auditoria-calidad.png)

| Tabla | Problema | Filas |
| --- | --- | --- |
| Clientes | `customer_id` nulo | 5 |
| Clientes | Edad nula o fuera de 18 a 100 | 18 |
| Clientes | Email sin "@" | 12 |
| Clientes | Segmento nulo | 19 |
| Clientes | `customer_id` duplicado | 12 |
| Pedidos | `order_id` nulo | 0 |
| Pedidos | `customer_id` nulo | 52 |
| Pedidos | Cantidad nula o menor o igual que 0 | 53 |
| Pedidos | Precio nulo o menor o igual que 0 | 42 |
| Pedidos | Días reales de entrega nulos | 26 |
| Pedidos | `order_id` duplicado | 53 |
| Pedidos | Cliente que no existe | 52 |

Además, `segment` llega como `' vip '`, `'Básico'`, `'basico'`, `'Estándar'` y nulo, y `delivery_status` incluye `'delivered '` con un espacio.

### 4. Silver en Scala

Definimos case classes para el dato crudo y para el dato limpio, y un objeto `SilverRules` con las reglas. Después las aplicamos con `Dataset[T]`: `filter`, `dropDuplicates`, `map` y `joinWith` contra `silver_customers` para la integridad referencial.

![Case classes y SilverRules](images/06-silver-reglas-scala.png)

Estas reglas no las concreta el enunciado y las aplico así:

- Un email sin "@" se deja vacío y el cliente se conserva, para no perder sus pedidos válidos.
- `segment` se normaliza sin espacios ni tildes. Si está vacío o no es `VIP` ni `BASICO`, queda como `ESTANDAR`.
- `delivery_status` se normaliza sin espacios y en mayúsculas, así `"delivered "` cuenta como `DELIVERED`.
- Si faltan los días reales de entrega, se imputan con los prometidos. `delay_days` es reales menos prometidos (negativo si llega antes) y el envío está a tiempo si no es positivo.
- Si falta el coste de envío, vale 0. `total_order_value` es cantidad por precio más envío.

![Totales de Silver](images/07-silver-totales.png)

Silver queda con 134 clientes y 609 pedidos. Para saber por qué se pierden filas, cuadramos cada descarte con su primer motivo.

![Cuadre de Bronze a Silver](images/08-silver-cuadre.png)

Clientes: 167 menos 5 sin id, 18 con edad no válida y 10 duplicados dan 134. Pedidos: 853 menos 52 sin identificador, 27 con cantidad no positiva, 26 con precio no positivo, 22 duplicados y 117 de clientes que no están en Silver dan 609.

Las comprobaciones automáticas cuentan las filas que incumplen cada regla. Si alguna no da cero, la celda falla. Pasan las diez.

![Comprobaciones de Silver](images/09-silver-comprobaciones.png)

### 5. Gold

Unimos pedidos y clientes y construimos tres tablas.

| Tabla | Filas | Contenido |
| --- | --- | --- |
| `gold_dm_sales_performance` | 361 | Pedidos, unidades, facturación y ticket medio por mes, ciudad, segmento y categoría |
| `gold_dm_logistics_sla` | 110 | Envíos, días prometidos y reales, retraso, % a tiempo y coste por operador, ciudad y estado |
| `gold_dm_customer_360_rfm` | 129 | Frecuencia, valor, recencia y nivel RFM por cliente |

![Datamarts Gold](images/10-gold-datamarts.png)

Reglas del Gold que el enunciado no concreta:

- `recency_days` cuenta los días desde la última compra del cliente hasta el último pedido de todo el conjunto (08/10/2026), para que el resultado no cambie según el día de ejecución.
- `rfm_tier`, en este orden: `At Risk / Churn` si pasan más de 90 días; `Champion` si compró hace 45 días o menos y tiene 5 pedidos o más; `Loyal High-Value` si compró hace 90 días o menos y gastó 5.000 euros o más; el resto, `Regular`.
- Los pedidos `CANCELLED` no cuentan en ventas ni en RFM. En el SLA aparecen separados por estado.

Siete comprobaciones sobre Gold superan: pedidos y facturación de ventas igual que Silver sin cancelados, envíos del SLA igual que pedidos de Silver, un solo registro por cliente y porcentajes entre 0 y 100.

![Comprobaciones de Gold](images/11-gold-comprobaciones.png)

### 6. Las cuatro preguntas

Pregunta 1: ¿cuáles son las cinco combinaciones de ciudad y categoría con más facturación y qué ticket medio tienen?

![Pregunta 1](images/12-pregunta-1.png)

Bilbao con Moda lidera con 33.259,08 euros. Bilbao aparece en tres de las cinco combinaciones.

Pregunta 2: ¿qué operador tiene el peor porcentaje de envíos a tiempo entre los entregados y qué retraso medio tiene?

![Pregunta 2](images/13-pregunta-2.png)

TransNorte, con 57,32 % de 82 envíos y un retraso medio de 0,93 días.

Pregunta 3: ¿cuántos clientes hay en cada nivel RFM y qué LTV acumulan?

![Pregunta 3](images/14-pregunta-3.png)

Hay 28 `Champion` y 35 `At Risk / Churn`. Los 35 clientes en riesgo suman 107.494,77 euros, el 16,9 % del LTV.

Pregunta 4: ¿qué porcentaje de pedidos de Bronze se descartó al pasar a Silver?

![Pregunta 4](images/15-pregunta-4.png)

Se descartaron 244 de 853 pedidos, el 28,60 %.

### 7. OPTIMIZE y ZORDER

Aplicamos `OPTIMIZE ... ZORDER BY` a las tres tablas y consultamos `DESCRIBE HISTORY` para comprobarlo.

![OPTIMIZE](images/16-optimize.png)

![Ficheros antes y después](images/17-optimize-ficheros.png)

Cada tabla tiene un solo fichero antes y después, porque son tablas pequeñas. Aquí `ZORDER BY` solo reordena los datos dentro del fichero. Con más datos, `OPTIMIZE` juntaría ficheros pequeños en menos ficheros.

### 8. Power BI

Power BI Desktop se conecta al clúster por el conector Spark. El servidor Thrift de Spark escucha en `localhost:10000`, con protocolo Standard y modo Import.

![Conexión con el conector Spark](images/18-powerbi-conexion-spark.png)

Al marcar `gold_dm_sales_performance` me aparece este error: "The table has no visible columns and cannot be queried". Con `beeline` se comprueba que el servidor no devuelve las columnas de una tabla Delta por JDBC, aunque un `SELECT` funciona. Una vista sobre la tabla sí las devuelve.

![Error de Power BI](images/19-powerbi-error-sin-columnas.png)

`cluster/vistas-powerbi.sql` crea una vista por cada tabla Gold y `servidor-powerbi.ps1 start` la crea al arrancar el servidor. Después importamos las tres vistas.

![Navegador con las tres vistas](images/20-powerbi-navegador-vistas.png)

Renombramos las tablas importadas a `gold_dm_sales_performance`, `gold_dm_logistics_sla` y `gold_dm_customer_360_rfm`. El modelo no tiene relaciones, porque cada página usa una sola tabla.

![Modelo](images/24-powerbi-modelo.png)

Medidas principales: facturación total, pedidos, ticket medio, envíos entregados, SLA a tiempo ponderado por envíos y solo de envíos entregados, retraso medio, clientes en riesgo y porcentaje del LTV en riesgo.

La página Comercial y ventas muestra facturación, pedidos, ticket medio y unidades, la evolución mensual, la facturación por categoría y por ciudad, y el ticket medio por segmento.

![Comercial y ventas](images/21-powerbi-comercial.png)

La página Operaciones y SLA logístico muestra los envíos entregados, el SLA a tiempo, el retraso y el coste, y los compara por operador, estado y ciudad.

![Operaciones y SLA logístico](images/22-powerbi-operaciones.png)

La página Fidelización y RFM muestra los clientes por nivel, su LTV, la frecuencia frente al valor y los diez clientes con más LTV.

![Fidelización y RFM](images/23-powerbi-fidelizacion.png)

## Cambios sobre el enunciado

- Clúster local en lugar de Azure Databricks, por la cuota de la suscripción.
- Las rutas `dbfs:/tmp/...` pasan a `file:/opt/datos/iberian_logistics_polyglot`, una carpeta compartida entre el driver y los dos workers.
- `entorno_local.py` crea `spark`, `dbutils` y `display`. Las celdas `%scala` usan un intérprete de Scala en el driver y los workers cargan sus clases desde `/opt/repl`.
- Las celdas 0.1, 0.2 y el generador del enunciado se mantienen. Solo cambia la ruta base de la 0.1.
- Añado tres extras: el cuadre de filas de Bronze a Silver, las comprobaciones automáticas de Silver y Gold, y el diagrama.
- Power BI lee por Spark Thrift con vistas, en lugar del conector de Databricks con token.

## Problemas y soluciones

| Problema | Solución |
| --- | --- |
| Con Spark 3.5.6 y Delta 3.3.2, `overwrite` falla con "does not support truncate in batch mode" | Uso Spark 3.5.3 |
| `sc.defaultParallelism` valía 2 al arrancar | Espera al registro de los executors en `spark-defaults.conf` y vale 4 |
| Power BI no ve columnas en tablas Delta | Una vista por cada tabla Gold |
| El metastore Derby solo admite una sesión | Cerramos el kernel antes de arrancar el servidor para Power BI |

## Límites

- Los dos workers y el driver son contenedores del mismo equipo, así que el reparto es real a nivel de Spark pero no hay tres máquinas.
- Las tablas Gold son pequeñas y `OPTIMIZE` no cambia el número de ficheros.
- Octubre de 2026 está incompleto porque los datos llegan hasta el 08/10/2026, y su caída en la serie mensual no indica una tendencia.
