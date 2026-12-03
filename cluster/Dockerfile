# Misma imagen para el master, los 2 workers y JupyterLab (driver).
# Spark 3.5 y Scala 2.12, como Databricks Runtime 15.4 LTS, más Delta Lake.
FROM spark:3.5.3-scala2.12-java17-python3-ubuntu

USER root
ARG DELTA_VERSION=3.3.2
ENV PIP_NO_CACHE_DIR=1

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates python3-pip \
 && rm -rf /var/lib/apt/lists/*

# Delta Lake
RUN for a in delta-spark_2.12 delta-storage; do \
      curl -fsSL -o /opt/spark/jars/$a-${DELTA_VERSION}.jar \
        https://repo1.maven.org/maven2/io/delta/$a/${DELTA_VERSION}/$a-${DELTA_VERSION}.jar || exit 1; \
    done

# PySpark del propio Spark y JupyterLab
RUN SITE=$(python3 -c "import site; print(site.getsitepackages()[0])") \
 && printf "/opt/spark/python\n%s\n" "$(ls /opt/spark/python/lib/py4j-*-src.zip)" > "$SITE/pyspark_spark_home.pth" \
 && python3 -m pip install "jupyterlab>=4,<5" ipykernel "numpy<2" "pandas>=2,<2.3" "pyarrow>=15,<18"

# Intérprete para las celdas %scala del notebook
COPY CeldaScala.scala /tmp/
RUN java -cp "/opt/spark/jars/*" scala.tools.nsc.Main -classpath "/opt/spark/jars/*" \
      -d /opt/spark/jars/celda-scala.jar /tmp/CeldaScala.scala

RUN mkdir -p /opt/spark/conf /home/spark/notebooks /opt/datos /opt/metastore /opt/repl \
 && usermod -d /home/spark spark \
 && printf '%s\n' \
    'rootLogger.level = error' \
    'rootLogger.appenderRef.stdout.ref = console' \
    'appender.console.type = Console' \
    'appender.console.name = console' \
    'appender.console.target = SYSTEM_ERR' \
    'appender.console.layout.type = PatternLayout' \
    'appender.console.layout.pattern = %d{yy/MM/dd HH:mm:ss} %p %c{1}: %m%n%ex' \
    > /opt/spark/conf/log4j2.properties \
 && chown -R spark:spark /home/spark /opt/datos /opt/metastore /opt/repl

ENV HOME=/home/spark
USER spark
WORKDIR /home/spark
