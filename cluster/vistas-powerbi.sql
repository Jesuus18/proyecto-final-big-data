-- Vistas para Power BI. El servidor Thrift no devuelve las columnas de las tablas Delta
-- por JDBC (Power BI dice "The table has no visible columns"), pero sí las de una vista.
CREATE OR REPLACE VIEW iberian_logistics_db.vw_gold_dm_sales_performance AS
SELECT * FROM iberian_logistics_db.gold_dm_sales_performance;

CREATE OR REPLACE VIEW iberian_logistics_db.vw_gold_dm_logistics_sla AS
SELECT * FROM iberian_logistics_db.gold_dm_logistics_sla;

CREATE OR REPLACE VIEW iberian_logistics_db.vw_gold_dm_customer_360_rfm AS
SELECT * FROM iberian_logistics_db.gold_dm_customer_360_rfm;
