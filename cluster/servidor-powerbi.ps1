# Arranca o para el servidor Thrift que usa Power BI (localhost:10000).
# Hay que cerrar antes el kernel del notebook: el metastore Derby solo admite una sesión.
# Uso:  .\servidor-powerbi.ps1 [start|stop|estado]
param([ValidateSet("start", "stop", "estado")][string]$Accion = "start")

function Escucha { docker exec iberian-driver sh -c "grep -q ':2710 ' /proc/net/tcp /proc/net/tcp6" 2>$null; $LASTEXITCODE -eq 0 }  # 0x2710 = 10000

# Power BI necesita vistas: ver vistas-powerbi.sql
function Vistas {
    Get-Content (Join-Path $PSScriptRoot "vistas-powerbi.sql") -Raw | docker exec -i iberian-driver /opt/spark/bin/beeline `
        -u jdbc:hive2://localhost:10000 --silent=true -f /dev/stdin | Out-Null
}

if (-not (docker ps -q -f name=iberian-driver)) {
    Write-Error "El clúster no está en marcha. Prueba: docker compose up -d"; exit 1
}
switch ($Accion) {
    "estado" { if (Escucha) { "Servidor activo en localhost:10000" } else { "Servidor parado" } }
    "stop"   { docker exec iberian-driver /opt/spark/sbin/stop-thriftserver.sh | Out-Null; "Servidor parado" }
    "start"  {
        if (Escucha) { Vistas; "Ya estaba activo en localhost:10000"; exit 0 }
        docker exec -e SPARK_LOG_DIR=/tmp/spark-logs iberian-driver /opt/spark/sbin/start-thriftserver.sh `
            --hiveconf hive.server2.thrift.port=10000 --hiveconf hive.server2.thrift.bind.host=0.0.0.0 | Out-Null
        for ($i = 0; $i -lt 40 -and -not (Escucha); $i++) { Start-Sleep 3 }
        if (Escucha) { Vistas; "Servidor activo en localhost:10000" }
        else { Write-Error "No ha arrancado. Revisa: docker exec iberian-driver sh -c 'tail -20 /tmp/spark-logs/*.out'"; exit 1 }
    }
}
