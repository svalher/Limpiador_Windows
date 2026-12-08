#Requires -RunAsAdministrator
<#
    03-Revertir.ps1  (v2 - revisado para Windows 11 24H2, 25H2 y 26H2)
    Deshace lo que hizo 01-Aplicar.ps1 usando el respaldo de C:\DebloatRespaldo:
      - Devuelve cada valor de registro a su estado original (o lo borra si no existia)
        y lo vuelve a leer para comprobarlo.
      - Vuelve a habilitar Recall si estaba habilitado antes.
      - Restaura el tipo de inicio original de DiagTrack y de WSAIFabricSvc.
      - Lista las apps quitadas para reinstalarlas desde Microsoft Store.
    Si hay algun error, CONSERVA el respaldo para que puedas volver a intentarlo.
    Termina con codigo 0 si todo salio bien, o 2 si hubo errores.
    Uso: powershell.exe -ExecutionPolicy Bypass -File .\03-Revertir.ps1
#>
$ErrorActionPreference = 'Stop'
$script:errores = 0
function Anotar-Error([string]$texto) {
    $script:errores++
    Write-Host "  ERROR  $texto" -ForegroundColor Red
}

if ($PSVersionTable.PSEdition -ne 'Desktop') {
    Write-Host 'Ejecuta este script en Windows PowerShell 5.1 (powershell.exe), no en PowerShell 7.' -ForegroundColor Red
    exit 1
}

$respaldo = Join-Path $env:SystemDrive 'DebloatRespaldo'
$archivoRespaldo = Join-Path $respaldo 'respaldo-registro.json'
if (-not (Test-Path $archivoRespaldo)) {
    Write-Host "No se encontro $archivoRespaldo. No hay nada que revertir con este script." -ForegroundColor Red
    Write-Host 'Alternativa: usa un punto de restauracion (rstrui.exe).'
    exit 1
}
$fecha = Get-Date -Format 'yyyyMMdd-HHmmss'
Start-Transcript -Path (Join-Path $respaldo "revertir-$fecha.log") | Out-Null

# --- 1. Registro ------------------------------------------------------------
Write-Host "`n[1/5] Registro" -ForegroundColor Cyan
foreach ($e in (Get-Content $archivoRespaldo -Raw | ConvertFrom-Json)) {
    try {
        if ($e.Existia) {
            if (-not (Test-Path $e.Ruta)) { New-Item -Path $e.Ruta -Force | Out-Null }
            New-ItemProperty -Path $e.Ruta -Name $e.Nombre -PropertyType DWord -Value ([int]$e.Valor) -Force | Out-Null
            $leido = (Get-ItemProperty -Path $e.Ruta -Name $e.Nombre).($e.Nombre)
            if ($leido -eq [int]$e.Valor) {
                Write-Host "  OK  $($e.Nombre) restaurado a $($e.Valor) (comprobado)"
            } else {
                Anotar-Error "$($e.Nombre): al releer vale '$leido', se esperaba $($e.Valor)"
            }
        } else {
            if ((Test-Path $e.Ruta) -and ($null -ne (Get-ItemProperty -Path $e.Ruta -Name $e.Nombre -ErrorAction SilentlyContinue))) {
                Remove-ItemProperty -Path $e.Ruta -Name $e.Nombre
            }
            $sigue = (Test-Path $e.Ruta) -and ($null -ne (Get-ItemProperty -Path $e.Ruta -Name $e.Nombre -ErrorAction SilentlyContinue))
            if ($sigue) {
                Anotar-Error "$($e.Nombre): sigue existiendo despues de borrarlo"
            } else {
                Write-Host "  OK  $($e.Nombre) eliminado (no existia originalmente)"
            }
        }
    } catch {
        Anotar-Error "$($e.Nombre): $($_.Exception.Message)"
    }
}

# --- 2. Recall ----------------------------------------------------------------
Write-Host "`n[2/5] Recall" -ForegroundColor Cyan
$archivoRecall = Join-Path $respaldo 'estado-recall.txt'
if ((Test-Path $archivoRecall) -and ((Get-Content $archivoRecall -Raw).Trim() -eq 'Enabled')) {
    try {
        Enable-WindowsOptionalFeature -Online -FeatureName 'Recall' -NoRestart | Out-Null
        Write-Host '  OK  Recall habilitado de nuevo (se completa al reiniciar).'
    } catch {
        Anotar-Error "Recall: $($_.Exception.Message)"
    }
} else {
    Write-Host '  Recall no estaba habilitado antes. Sin cambios.'
}

# --- 3. DiagTrack -------------------------------------------------------------
Write-Host "`n[3/5] DiagTrack" -ForegroundColor Cyan
$archivoSvc = Join-Path $respaldo 'estado-diagtrack.txt'
if (Test-Path $archivoSvc) {
    $tipo = (Get-Content $archivoSvc -Raw).Trim()
    try {
        Set-Service -Name 'DiagTrack' -StartupType $tipo
        if ($tipo -eq 'Automatic') { Start-Service -Name 'DiagTrack' }
        $svc = Get-Service -Name 'DiagTrack'
        if ("$($svc.StartType)" -eq $tipo) {
            Write-Host "  OK  DiagTrack con inicio $tipo (comprobado)"
        } else {
            Anotar-Error "DiagTrack quedo con inicio $($svc.StartType), se esperaba $tipo"
        }
    } catch {
        Anotar-Error "DiagTrack: $($_.Exception.Message)"
    }
} else {
    Write-Host '  DiagTrack no fue modificado. Sin cambios.'
}

# --- 4. WSAIFabricSvc ----------------------------------------------------------
Write-Host "`n[4/5] WSAIFabricSvc" -ForegroundColor Cyan
$archivoFabric = Join-Path $respaldo 'estado-wsaifabric.txt'
if (Test-Path $archivoFabric) {
    $partes    = (Get-Content $archivoFabric -Raw).Trim().Split(',')
    $inicio    = $partes[0]
    $retrasado = '0'
    if ($partes.Count -gt 1) { $retrasado = $partes[1] }
    $modo = $null
    if ($inicio -eq '2' -and $retrasado -eq '1') { $modo = 'delayed-auto' }
    elseif ($inicio -eq '2') { $modo = 'auto' }
    elseif ($inicio -eq '3') { $modo = 'demand' }
    elseif ($inicio -eq '4') { $modo = 'disabled' }
    if ($null -eq $modo) {
        Write-Host "  Tipo de inicio original desconocido ('$inicio'). Sin cambios."
    } else {
        try {
            $salida = & sc.exe config WSAIFabricSvc 'start=' $modo
            if ($LASTEXITCODE -ne 0) {
                Anotar-Error "WSAIFabricSvc: sc.exe devolvio codigo $LASTEXITCODE. $salida"
            } else {
                $nuevo = "$((Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\WSAIFabricSvc').Start)"
                if ($nuevo -eq $inicio) {
                    Write-Host "  OK  WSAIFabricSvc restaurado ($modo, comprobado)"
                } else {
                    Anotar-Error "WSAIFabricSvc quedo con Start=$nuevo, se esperaba $inicio"
                }
            }
        } catch {
            Anotar-Error "WSAIFabricSvc: $($_.Exception.Message)"
        }
    }
} else {
    Write-Host '  WSAIFabricSvc no fue modificado. Sin cambios.'
}

# --- 5. Apps ------------------------------------------------------------------
Write-Host "`n[5/5] Apps" -ForegroundColor Cyan
$archivoApps = Join-Path $respaldo 'apps-quitadas.txt'
if (Test-Path $archivoApps) {
    Write-Host '  Estas apps se quitaron. Si quieres alguna, reinstalala desde Microsoft Store:'
    Get-Content $archivoApps | Sort-Object -Unique | ForEach-Object { Write-Host "    - $_" }
} else {
    Write-Host '  No hay registro de apps quitadas.'
}

# --- Resumen ------------------------------------------------------------------
if ($script:errores -eq 0) {
    # Renombrar los archivos de estado usados para que una futura ejecucion de 01 registre el estado nuevo
    foreach ($f in @($archivoRespaldo, $archivoRecall, $archivoSvc, $archivoFabric, $archivoApps)) {
        if (Test-Path $f) {
            $nuevo = [System.IO.Path]::GetFileNameWithoutExtension($f) + "-usado-$fecha" + [System.IO.Path]::GetExtension($f)
            Rename-Item -Path $f -NewName $nuevo
        }
    }
    Write-Host "`nListo, sin errores. REINICIA el equipo para completar los cambios." -ForegroundColor Green
    Stop-Transcript | Out-Null
    exit 0
} else {
    Write-Host "`nTerminado con $($script:errores) error(es). El respaldo se conserva en $respaldo" -ForegroundColor Red
    Write-Host 'para que puedas corregir y volver a ejecutar este script.' -ForegroundColor Red
    Stop-Transcript | Out-Null
    exit 2
}
