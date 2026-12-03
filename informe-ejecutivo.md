# Informe ejecutivo: Iberian Cloud Logistics & E-Commerce

Jesús Martínez. Proyecto final de Big Data.

<div style="page-break-after: always"></div>

## Resumen

Un pipeline Medallion sobre Delta Lake limpia los datos de clientes y pedidos, los valida y deja tres tablas listas para analizar. Un panel de Power BI de tres páginas las presenta.

- De 853 pedidos recibidos, 609 superan las reglas de calidad. Se descartan 244, el 28,60 %.
- La facturación de los pedidos no cancelados es de 637,39 mil euros en 486 pedidos, con un ticket medio de 1.311 euros.
- El 62,2 % de los envíos entregados llega a tiempo. TransNorte es el operador con peor resultado, con el 57,3 %.
- 35 de 129 clientes están en riesgo de abandono y acumulan el 16,9 % del valor de cliente.

## Respuestas a las cuatro preguntas

### 1. Combinaciones de ciudad y categoría con más facturación

| Ciudad | Categoría | Facturación (euros) | Pedidos | Ticket medio (euros) |
| --- | --- | --- | --- | --- |
| Bilbao | Moda | 33.259,08 | 22 | 1.511,78 |
| Zaragoza | Electrónica | 33.002,19 | 18 | 1.833,46 |
| Barcelona | Electrónica | 32.312,99 | 17 | 1.900,76 |
| Bilbao | Alimentación | 31.508,37 | 19 | 1.658,34 |
| Bilbao | Deportes | 27.769,53 | 20 | 1.388,48 |

Bilbao aparece en tres de las cinco combinaciones. Electrónica da los tickets más altos, por encima de 1.800 euros.

### 2. Operador con peor SLA en envíos entregados

| Operador | Envíos entregados | A tiempo | Retraso medio (días) |
| --- | --- | --- | --- |
| TransNorte | 82 | 57,32 % | 0,93 |
| RápidoSur | 62 | 62,90 % | 0,39 |
| EcoLogix | 56 | 64,29 % | 0,84 |
| ExpressIberia | 59 | 66,10 % | 0,68 |

TransNorte tiene el peor porcentaje y el mayor retraso medio, y además mueve más envíos que ningún otro. Está casi 9 puntos por debajo de ExpressIberia.

### 3. Clientes por nivel RFM

| Nivel | Clientes | LTV acumulado (euros) | % del LTV |
| --- | --- | --- | --- |
| Champion | 28 | 225.261,77 | 35,3 |
| Loyal High-Value | 22 | 180.760,19 | 28,4 |
| Regular | 44 | 123.870,17 | 19,4 |
| At Risk / Churn | 35 | 107.494,77 | 16,9 |

Los 50 clientes Champion y Loyal High-Value concentran el 63,7 % del valor. Los 35 clientes en riesgo no han comprado en más de 90 días y suman 107.494,77 euros.

### 4. Pedidos descartados de Bronze a Silver

Se descartan 244 de 853 pedidos, el 28,60 %. Motivos, contando cada fila una sola vez con el primer motivo que cumple:

| Motivo | Pedidos |
| --- | --- |
| Sin identificador de pedido o de cliente | 52 |
| Cantidad menor o igual que 0 | 27 |
| Precio menor o igual que 0 | 26 |
| Pedido duplicado | 22 |
| Cliente que no está en Silver | 117 |
| Total descartados | 244 |

El motivo más grande, con 117 pedidos, es que su cliente no está en Silver: no existe en Bronze o se descartó al limpiar los clientes.

## Calidad de los datos de origen

![Auditoría de calidad](images/05-auditoria-calidad.png)

Filas sucias contadas en Bronze y qué se hace con ellas en Silver:

| Tabla | Problema | Filas en Bronze | Tratamiento en Silver |
| --- | --- | --- | --- |
| Clientes (167) | customer_id nulo | 5 | Se descartan |
| Clientes | Edad nula o fuera de [18, 100] | 18 | Se descartan |
| Clientes | Email sin "@" | 12 | El email queda vacío y el cliente se conserva |
| Clientes | Segmento nulo | 19 | Pasa a ESTANDAR |
| Clientes | customer_id duplicado | 12 | Se deja uno por cliente |
| Pedidos (853) | order_id nulo | 0 | Se descartan |
| Pedidos | customer_id nulo | 52 | Se descartan |
| Pedidos | Cantidad nula o menor o igual que 0 | 53 | Se descartan |
| Pedidos | Precio nulo o menor o igual que 0 | 42 | Se descartan |
| Pedidos | Días reales de entrega nulos | 26 | Se imputan con los prometidos |
| Pedidos | order_id duplicado | 53 | Se deja uno por pedido |
| Pedidos | Cliente que no existe en clientes | 52 | Se descartan |

Un mismo pedido puede tener varios problemas a la vez, por eso las cifras no se suman. Cuadre de filas: 167 clientes de Bronze quedan en 134 y 853 pedidos quedan en 609. Cada fila descartada tiene un solo motivo, y la suma coincide con lo guardado.

![Cuadre de Bronze a Silver](images/08-silver-cuadre.png)

Diez comprobaciones automáticas sobre Silver y siete sobre Gold superan sin filas que incumplan las reglas.

## Panel de Power BI

### Comercial y ventas

![Comercial y ventas](images/21-powerbi-comercial.png)

La facturación mensual se mueve entre unos 50.000 y 85.000 euros. Octubre aparece más bajo porque los datos llegan hasta el 08/10/2026.

### Operaciones y SLA logístico

![Operaciones y SLA logístico](images/22-powerbi-operaciones.png)

De los 609 pedidos, 259 están entregados. El SLA a tiempo es del 62,2 %, el retraso medio es de 0,72 días y el coste medio de envío es de 14,09 euros.

### Fidelización y RFM

![Fidelización y RFM](images/23-powerbi-fidelizacion.png)

Hay 129 clientes con pedidos no cancelados y un valor de cliente total de 637 mil euros.

## Evidencia del clúster

El proceso se ejecuta en un clúster de un driver y dos workers. `sc.defaultParallelism` devuelve 4, los dos núcleos de cada uno de los dos executors, y la Spark UI muestra el driver y los dos executors activos.

![Spark UI, pestaña Executors](images/03-spark-ui-executors.png)

## Decisiones y límites

- Un email sin "@" se deja vacío y el cliente se conserva, para no perder sus pedidos válidos.
- Si faltan los días reales de entrega, se usan los prometidos y el envío cuenta como a tiempo.
- Los pedidos cancelados no cuentan en ventas ni en RFM. Sí aparecen en el SLA, separados por estado.
- La recencia se mide hasta el último pedido del conjunto (08/10/2026), para que el resultado no dependa del día de ejecución.
- Los límites de los niveles RFM (45 y 90 días, 5 pedidos y 5.000 euros) son criterios de este análisis y se pueden ajustar.
- El clúster es local, con tres contenedores en un mismo equipo.
