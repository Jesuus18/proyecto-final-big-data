"""Equivalentes locales de lo que Databricks trae de serie en sus notebooks.

Crea `spark`, `dbutils` y `display`, y admite las celdas que empiezan por %python, %scala y %sql.
"""
import re
import shutil
from pathlib import Path

from IPython import get_ipython
from IPython.display import display as _mostrar
from pyspark.sql import DataFrame, SparkSession

spark = SparkSession.builder.appName("iberian_logistics").getOrCreate()
spark.sparkContext.setLogLevel("ERROR")


def display(objeto):
    _mostrar(objeto.toPandas() if isinstance(objeto, DataFrame) else objeto)


class _Ficheros:
    """Las tres operaciones de dbutils.fs que usa el proyecto, sobre la carpeta compartida."""

    @staticmethod
    def _ruta(ruta):
        return Path(re.sub(r"^file:", "", ruta))

    def rm(self, ruta, recurse=False):
        r = self._ruta(ruta)
        if r.is_dir() and recurse:
            shutil.rmtree(r)
        elif r.is_file():
            r.unlink()

    def mkdirs(self, ruta):
        self._ruta(ruta).mkdir(parents=True, exist_ok=True)

    def put(self, ruta, contenido, overwrite=False):
        r = self._ruta(ruta)
        if r.exists() and not overwrite:
            raise FileExistsError(ruta)
        r.parent.mkdir(parents=True, exist_ok=True)
        r.write_text(contenido, encoding="utf-8")


class _DbUtils:
    fs = _Ficheros()


dbutils = _DbUtils()


def _python(linea):
    """%python: el notebook ya es de Python, no hay que hacer nada."""


def _scala(linea, celda):
    respuesta = spark._jvm.CeldaScala.ejecutar(celda)
    estado, _, salida = respuesta.partition("\n")
    print(salida.rstrip())
    if estado != "OK":
        raise RuntimeError("La celda Scala ha fallado")


def _sql(linea, celda):
    sin_comentarios = re.sub(r"(?m)--.*$", "", celda)
    for sentencia in filter(str.strip, sin_comentarios.split(";")):
        display(spark.sql(sentencia))


def _como_databricks(lineas):
    """Convierte una primera línea %scala o %sql en la magia de celda de Jupyter."""
    if lineas and lineas[0].strip() in ("%scala", "%sql"):
        lineas = ["%" + lineas[0].strip() + "\n"] + lineas[1:]
    return lineas


_shell = get_ipython()
_shell.register_magic_function(_python, "line", "python")
_shell.register_magic_function(_scala, "cell", "scala")
_shell.register_magic_function(_sql, "cell", "sql")
_shell.input_transformers_cleanup.insert(0, _como_databricks)
_shell.user_ns.update(spark=spark, dbutils=dbutils, display=display)
