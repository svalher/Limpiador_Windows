<#
    04-Monitorear-IA.ps1
    Monitorea la memoria de WorkloadsSessionHost (IA de Windows), la RAM libre,
    los procesos de Informe de errores de Windows y el estado de WSAIFabricSvc.
    SOLO LEE: no cambia nada del sistema.

    Uso (Windows PowerShell 5.1; recomendado como administrador para leer todos los procesos):
        powershell.exe -ExecutionPolicy Bypass -File .\04-Monitorear-IA.ps1
    Opciones:
        -IntervaloSegundos 60     Cada cuanto mide (5 a 3600).
        -DuracionMinutos 0        0 = sin limite (Ctrl+C para terminar).
        -UmbralWorkloadsMB 5120   Alerta si WorkloadsSessionHost pasa de este valor...
        -MinutosSostenido 15      ...durante al menos estos minutos seguidos.
        -UmbralRamLibreGB 4       Alerta si la RAM libre baja de este valor.
        -Sonido                   Pitido cuando hay alerta.
        -Carpeta <ruta>           Donde guardar el CSV (por defecto Documentos\MonitorIA).

    Al terminar (Ctrl+C o al cumplirse la duracion) muestra un resumen.
    (Texto sin acentos a proposito, para evitar problemas de codificacion en PowerShell 5.1.)
#>
param(
    [ValidateRange(5, 3600)][int]$IntervaloSegundos = 60,
    [ValidateRange(0, 10080)][int]$DuracionMinutos = 0,
    [ValidateRange(100, 65536)][int]$UmbralWorkloadsMB = 5120,
    [ValidateRange(0, 1440)][int]$MinutosSostenido = 15,
    [ValidateRange(0.5, 256)][double]$UmbralRamLibreGB = 4,
    [switch]$Sonido,
    [string]$Carpeta = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'MonitorIA')
)

$ErrorActionPreference = 'Stop'

if ($PSVersionTable.PSEdition -ne 'Desktop') {
    Write-Host 'Ejecuta este script en Windows PowerShell 5.1 (powershell.exe), no en PowerShell 7.' -ForegroundColor Red
    exit 1
}
$esAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $esAdmin) {
    Write-Host 'Aviso: no estas como administrador. Algunos procesos podrian mostrar 0 MB.' -ForegroundColor Yellow
}

New-Item -ItemType Directory -Path $Carpeta -Force | Out-Null
$archivo    = Join-Path $Carpeta ("monitor-ia-{0}.csv" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
$ramTotalGB = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB, 1)

# Estadisticas para el resumen
$inicio        = Get-Date
$muestras      = 0
$maxPrivMB     = 0
$horaMaxPriv   = $null
$maxProcesos   = 0
$minLibreGB    = [double]::MaxValue
$horaMinLibre  = $null
$sumaPrivMB    = 0
$muestrasAlerta = 0
$muestrasWer   = 0
$huecos        = 0
$inicioAlto    = $null
$ultima        = $null
$fin = $null
if ($DuracionMinutos -gt 0) { $fin = $inicio.AddMinutes($DuracionMinutos) }

Write-Host ("Monitoreo iniciado {0:dd/MM/yyyy HH:mm:ss}. RAM total: {1} GB. Intervalo: {2} s." -f $inicio, $ramTotalGB, $IntervaloSegundos) -ForegroundColor Cyan
Write-Host ("Alertas: WorkloadsSessionHost >= {0} MB por {1} min | RAM libre < {2} GB | Informe de errores activo" -f $UmbralWorkloadsMB, $MinutosSostenido, $UmbralRamLibreGB)
Write-Host "Registro: $archivo"
if ($fin) { Write-Host ("Terminara a las {0:HH:mm:ss}." -f $fin) } else { Write-Host 'Presiona Ctrl+C para terminar y ver el resumen.' }
Write-Host ''

try {
    while ($true) {
        $ahora = Get-Date

        # Huecos: si paso mucho mas que el intervalo, el equipo probablemente estuvo suspendido
        if ($null -ne $ultima -and ($ahora - $ultima).TotalSeconds -gt ($IntervaloSegundos * 3)) {
            $huecos++
            Write-Host ("{0:HH:mm:ss}  Aviso: sin mediciones desde las {1:HH:mm:ss} (probable suspension o hibernacion)" -f $ahora, $ultima) -ForegroundColor DarkYellow
        }
        $ultima = $ahora

        try {
            $p       = @(Get-Process -Name 'WorkloadsSessionHost' -ErrorAction SilentlyContinue)
            $privMB  = [math]::Round((($p | Measure-Object PrivateMemorySize64 -Sum).Sum) / 1MB)
            $fisMB   = [math]::Round((($p | Measure-Object WorkingSet64 -Sum).Sum) / 1MB)
            $libreGB = [math]::Round((Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB, 1)
            $wer     = @(Get-Process -Name 'WerFault', 'wermgr' -ErrorAction SilentlyContinue).Count
            $svc     = Get-CimInstance Win32_Service -Filter "Name='WSAIFabricSvc'"
            $estadoSvc = 'NoExiste'
            if ($svc) { $estadoSvc = "$($svc.State)/$($svc.StartMode)" }

            # Alertas
            $motivos = @()
            if ($privMB -ge $UmbralWorkloadsMB) {
                if ($null -eq $inicioAlto) { $inicioAlto = $ahora }
                $minutosAlto = ($ahora - $inicioAlto).TotalMinutes
                if ($minutosAlto -ge $MinutosSostenido) {
                    $motivos += ("WorkloadsSessionHost >= {0} MB desde hace {1} min" -f $UmbralWorkloadsMB, [math]::Round($minutosAlto))
                }
            } else {
                $inicioAlto = $null
            }
            if ($libreGB -lt $UmbralRamLibreGB) { $motivos += ("RAM libre < {0} GB" -f $UmbralRamLibreGB) }
            if ($wer -gt 0) { $motivos += ("Informe de errores de Windows activo ({0})" -f $wer); $muestrasWer++ }

            # Estadisticas
            $muestras++
            $sumaPrivMB += $privMB
            if ($privMB -gt $maxPrivMB) { $maxPrivMB = $privMB; $horaMaxPriv = $ahora }
            if ($p.Count -gt $maxProcesos) { $maxProcesos = $p.Count }
            if ($libreGB -lt $minLibreGB) { $minLibreGB = $libreGB; $horaMinLibre = $ahora }
            if ($motivos.Count -gt 0) { $muestrasAlerta++ }

            # Pantalla
            $linea = "{0:HH:mm:ss}  Procesos: {1,2}  |  WorkloadsSessionHost: {2,5} MB  |  RAM libre: {3,5} GB  |  WSAIFabricSvc: {4}" -f $ahora, $p.Count, $privMB, $libreGB, $estadoSvc
            if ($motivos.Count -gt 0) {
                Write-Host "$linea  |  ALERTA: $($motivos -join '; ')" -ForegroundColor Red
                if ($Sonido) { [console]::Beep(880, 300) }
            } else {
                Write-Host $linea
            }

            # CSV
            [pscustomobject]@{
                Fecha         = $ahora.ToString('yyyy-MM-dd HH:mm:ss')
                Procesos      = $p.Count
                PrivadaMB     = $privMB
                FisicaMB      = $fisMB
                RamLibreGB    = $libreGB
                RamTotalGB    = $ramTotalGB
                ProcesosWER   = $wer
                WSAIFabricSvc = $estadoSvc
                Alerta        = ($motivos -join ' | ')
            } | Export-Csv -Path $archivo -Append -NoTypeInformation -Encoding UTF8
        } catch {
            Write-Host ("{0:HH:mm:ss}  No se pudo medir: {1}" -f $ahora, $_.Exception.Message) -ForegroundColor Yellow
        }

        if ($fin -and (Get-Date) -ge $fin) { break }
        Start-Sleep -Seconds $IntervaloSegundos
    }
}
finally {
    $duracion = (Get-Date) - $inicio
    Write-Host ''
    Write-Host '================ RESUMEN ================' -ForegroundColor Cyan
    Write-Host ("Duracion: {0:0} h {1:00} min  |  Mediciones: {2}" -f [math]::Floor($duracion.TotalHours), $duracion.Minutes, $muestras)
    if ($muestras -gt 0) {
        Write-Host ("WorkloadsSessionHost: promedio {0} MB  |  maximo {1} MB ({2:HH:mm})  |  procesos maximos: {3}" -f [math]::Round($sumaPrivMB / $muestras), $maxPrivMB, $horaMaxPriv, $maxProcesos)
        Write-Host ("RAM libre minima: {0} GB de {1} GB ({2:HH:mm})" -f $minLibreGB, $ramTotalGB, $horaMinLibre)
        Write-Host ("Mediciones con alerta: {0}  |  con Informe de errores activo: {1}  |  huecos (suspension): {2}" -f $muestrasAlerta, $muestrasWer, $huecos)
        if ($muestrasAlerta -eq 0) {
            Write-Host 'Sin alertas: comportamiento normal.' -ForegroundColor Green
        } else {
            Write-Host 'Hubo alertas: revisa la columna Alerta del CSV.' -ForegroundColor Yellow
        }
    }
    Write-Host "Registro completo: $archivo"
}
