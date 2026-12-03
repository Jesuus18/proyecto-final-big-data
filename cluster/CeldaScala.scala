import java.io.{ByteArrayOutputStream, PrintWriter}
import scala.tools.nsc.Settings
import scala.tools.nsc.interpreter.{IMain, Results}

/** Ejecuta las celdas %scala dentro del mismo driver y la misma SparkSession que usa Python.
  * Las clases compiladas se guardan en spark.repl.class.outputDir para que los workers puedan cargarlas.
  */
object CeldaScala {
  private val salida = new ByteArrayOutputStream
  private val escritor = new PrintWriter(salida, true)

  private lazy val interprete: IMain = {
    val ajustes = new Settings
    ajustes.usejavacp.value = true
    val carpeta = org.apache.spark.sql.SparkSession.active.conf.get("spark.repl.class.outputDir")
    ajustes.processArguments(List("-Yrepl-class-based", "-Yrepl-outdir", carpeta), true)
    val i = new IMain(ajustes, escritor)
    i.interpret("@transient val spark: org.apache.spark.sql.SparkSession = org.apache.spark.sql.SparkSession.active")
    salida.reset()
    i
  }

  /** Devuelve "OK" o "ERROR" en la primera línea y después la salida de la celda. */
  def ejecutar(codigo: String): String = {
    val i = interprete
    salida.reset()
    val resultado = Console.withOut(salida) {
      Console.withErr(salida) { i.interpret(codigo) }
    }
    escritor.flush()
    val estado = if (resultado == Results.Success) "OK" else "ERROR"
    estado + "\n" + salida.toString("UTF-8")
  }
}
