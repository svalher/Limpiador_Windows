#Requires -RunAsAdministrator
<#
    01-Aplicar.ps1  (v2 - revisado para Windows 11 24H2, 25H2 y 26H2)
    Reduce telemetria, desactiva Recall, Click to Do, IA de Paint, Widgets y
    sugerencias web; quita apps preinstaladas. NO toca Windows Update.

    Uso (Windows PowerShell 5.1 como administrador, desde la carpeta del script):
        powershell.exe -ExecutionPolicy Bypass -File .\01-Aplicar.ps1
    Opciones:
        -DesactivarDiagTrack   Tambien deshabilita el servicio DiagTrack.
        -IncluirOpcionales     Tambien quita Outlook (nuevo), Teams (personal) y To Do.

    Novedades v2:
      - Antes de escribir cada politica, comprueba en las plantillas ADMX de ESTE
        Windows (C:\Windows\PolicyDefinitions) en que clave la declara Microsoft.
        Si una actualizacion la movio de lugar, NO la escribe y lo reporta.
      - No intenta quitar paquetes que Windows marca como no removibles
        (NonRemovable) o de firma de sistema (SignatureKind = System).
      - Despues de cada eliminacion vuelve a consultar el sistema; si el paquete
        sigue ahi, lo cuenta como error (evita fallos silenciosos).
      - Al final muestra el total de errores y termina con codigo 2 si hubo alguno.
      - Pone el servicio WSAIFabricSvc (Windows AI Fabric Service) en Manual: deja de
        iniciar con Windows, pero puede arrancar si una funcion de IA lo pide.
        Guarda su tipo de inicio original para 03-Revertir.ps1.

    Respaldo y registro: C:\DebloatRespaldo     Para revertir: 03-Revertir.ps1
    (Texto sin acentos a proposito, para evitar problemas de codificacion en PowerShell 5.1.)
#>
param(
    [switch]$DesactivarDiagTrack,
    [switch]$IncluirOpcionales
)

$ErrorActionPreference = 'Stop'
$script:errores = 0
function Anotar-Error([string]$texto) {
    $script:errores++
    Write-Host "  ERROR  $texto" -ForegroundColor Red
}

# --- Comprobaciones previas -------------------------------------------------
if ($PSVersionTable.PSEdition -ne 'Desktop') {
    Write-Host 'Ejecuta este script en Windows PowerShell 5.1 (powershell.exe), no en PowerShell 7.' -ForegroundColor Red
    exit 1
}

$infoSO  = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$edicion = $infoSO.EditionID
$build   = [int]$infoSO.CurrentBuild
Write-Host "Sistema: Windows $($infoSO.DisplayVersion) compilacion $($infoSO.CurrentBuild).$($infoSO.UBR) - Edicion: $edicion"

# Compilaciones verificadas: 26100 = 24H2, 26200 = 25H2, 26300 = 26H2
if ($build -lt 26100) {
    Write-Host 'Este equipo tiene una version anterior a 24H2. Las politicas de Recall no existen en ella.' -ForegroundColor Yellow
    $r = Read-Host 'Escribe SI para continuar de todos modos'
    if ($r -ne 'SI') { exit 1 }
} elseif ($build -gt 26300) {
    Write-Host 'Version mas nueva que las verificadas (24H2, 25H2, 26H2). El script comprobara cada politica' -ForegroundColor Yellow
    Write-Host 'contra las plantillas de este Windows antes de escribirla.' -ForegroundColor Yellow
}
if ($edicion -ne 'Professional') {
    Write-Host 'La edicion detectada no es Professional. Este script esta pensado para Windows 11 Pro.' -ForegroundColor Yellow
    $r = Read-Host 'Escribe SI para continuar de todos modos'
    if ($r -ne 'SI') { exit 1 }
}

$respaldo = Join-Path $env:SystemDrive 'DebloatRespaldo'
New-Item -ItemType Directory -Path $respaldo -Force | Out-Null
$fecha = Get-Date -Format 'yyyyMMdd-HHmmss'
Start-Transcript -Path (Join-Path $respaldo "aplicar-$fecha.log") | Out-Null

# --- 1. Punto de restauracion ----------------------------------------------
Write-Host "`n[1/7] Punto de restauracion" -ForegroundColor Cyan
$descPunto = "Antes de debloat $fecha"
try {
    Enable-ComputerRestore -Drive "$env:SystemDrive\"
    Checkpoint-Computer -Description $descPunto -RestorePointType 'MODIFY_SETTINGS'
} catch {
    Write-Host "  Aviso: $($_.Exception.Message)" -ForegroundColor Yellow
}
$puntos = @()
try { $puntos = @(Get-ComputerRestorePoint) } catch { $puntos = @() }
$creado = $puntos | Where-Object { $_.Description -eq $descPunto }
if ($creado) {
    Write-Host '  OK  Punto de restauracion creado y comprobado.'
} else {
    Write-Host '  No se creo un punto nuevo (Windows solo permite uno cada 24 horas,' -ForegroundColor Yellow
    Write-Host '  o la Proteccion del sistema esta desactivada).' -ForegroundColor Yellow
    if ($puntos.Count -gt 0) {
        Write-Host '  Puntos existentes (CreationTime en formato WMI, aaaammddhhmmss):'
        $puntos | Select-Object CreationTime, Description | Format-Table -AutoSize | Out-String | Write-Host
    } else {
        Write-Host '  No hay ningun punto de restauracion en el equipo.' -ForegroundColor Yellow
    }
    $r = Read-Host '  Escribe SI para continuar sin un punto nuevo (cualquier otra cosa cancela)'
    if ($r -ne 'SI') { Stop-Transcript | Out-Null; exit 1 }
}

# --- 2. Politicas de registro (verificadas contra ADMX, con respaldo) ------
Write-Host "`n[2/7] Politicas: telemetria, privacidad, IA y Widgets" -ForegroundColor Cyan

$politicas = @(
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection';  Nombre = 'AllowTelemetry';                 Valor = 1; Desc = 'Datos de diagnostico: nivel Requerido (minimo en Pro)' }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection';  Nombre = 'DoNotShowFeedbackNotifications'; Valor = 1; Desc = 'Sin solicitudes de comentarios' }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo'; Nombre = 'DisabledByGroupPolicy';          Valor = 1; Desc = 'ID de publicidad desactivado' }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System';          Nombre = 'EnableActivityFeed';             Valor = 0; Desc = 'Historial de actividad: fuente desactivada' }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System';          Nombre = 'PublishUserActivities';          Valor = 0; Desc = 'Historial de actividad: no publicar' }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System';          Nombre = 'UploadUserActivities';           Valor = 0; Desc = 'Historial de actividad: no subir' }
    @{ Ruta = 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\CloudContent';    Nombre = 'DisableTailoredExperiencesWithDiagnosticData'; Valor = 1; Desc = 'Sin experiencias personalizadas' }
    @{ Ruta = 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\Explorer';        Nombre = 'DisableSearchBoxSuggestions';    Valor = 1; Desc = 'Sin resultados web (Bing) en Inicio' }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';       Nombre = 'AllowRecallEnablement';          Valor = 0; Desc = 'Recall no disponible (se quita del equipo)' }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';       Nombre = 'DisableAIDataAnalysis';          Valor = 1; Desc = 'Recall: sin capturas (equipo)' }
    @{ Ruta = 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';       Nombre = 'DisableAIDataAnalysis';          Valor = 1; Desc = 'Recall: sin capturas (usuario)' }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';       Nombre = 'DisableClickToDo';               Valor = 1; Desc = 'Click to Do desactivado (equipo)' }
    @{ Ruta = 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI';       Nombre = 'DisableClickToDo';               Valor = 1; Desc = 'Click to Do desactivado (usuario)' }
    @{ Ruta = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint'; Nombre = 'DisableCocreator';      Valor = 1; Desc = 'Paint: Cocreator desactivado' }
    @{ Ruta = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint'; Nombre = 'DisableGenerativeFill'; Valor = 1; Desc = 'Paint: relleno generativo desactivado' }
    @{ Ruta = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint'; Nombre = 'DisableImageCreator';   Valor = 1; Desc = 'Paint: Image Creator desactivado' }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh';                    Nombre = 'AllowNewsAndInterests';          Valor = 0; Desc = 'Widgets desactivados' }
)

# 2a. Leer las plantillas ADMX de este Windows una sola vez
$dirAdmx = Join-Path $env:windir 'PolicyDefinitions'
$plantillas = @()
foreach ($f in @(Get-ChildItem -Path $dirAdmx -Filter '*.admx' -ErrorAction SilentlyContinue)) {
    try {
        $xml = New-Object System.Xml.XmlDocument
        $xml.Load($f.FullName)
        $plantillas += [pscustomobject]@{ Archivo = $f.Name; Xml = $xml }
    } catch {
        Write-Host "  Aviso: no se pudo leer la plantilla $($f.Name)" -ForegroundColor Yellow
    }
}
Write-Host "  Plantillas ADMX leidas: $($plantillas.Count) (en $dirAdmx)"

# Indice: nombre de valor -> ubicaciones declaradas (una sola pasada por las plantillas)
$indiceAdmx = @{}
foreach ($p in $plantillas) {
    foreach ($nodo in @($p.Xml.SelectNodes('//*[@valueName]'))) {
        # La clave puede estar en el propio elemento o en la <policy> que lo contiene
        $pol = $nodo
        while ($null -ne $pol -and $pol.LocalName -ne 'policy') { $pol = $pol.ParentNode }
        if ($null -eq $pol) { continue }
        $clave = $nodo.GetAttribute('key')
        if ([string]::IsNullOrEmpty($clave)) { $clave = $pol.GetAttribute('key') }
        $vn = $nodo.GetAttribute('valueName')
        if (-not $indiceAdmx.ContainsKey($vn)) { $indiceAdmx[$vn] = @() }
        $indiceAdmx[$vn] += [pscustomobject]@{ Clave = $clave; Clase = $pol.GetAttribute('class'); Archivo = $p.Archivo }
    }
}

# Devuelve 'Coincide', 'Movida: <clave declarada>' o 'SinPlantilla'
function Comprobar-EnPlantillas($ruta, $nombre) {
    $colmena = $ruta.Substring(0, 4)                    # HKLM o HKCU
    $claveUsada = $ruta.Substring(6).ToLowerInvariant() # sin 'HKLM:\'
    $declaradas = @()
    if ($indiceAdmx.ContainsKey($nombre)) { $declaradas = @($indiceAdmx[$nombre]) }
    if ($declaradas.Count -eq 0) { return 'SinPlantilla' }
    foreach ($d in $declaradas) {
        $claseOk = ($d.Clase -eq 'Both') -or
                   ($colmena -eq 'HKLM' -and $d.Clase -eq 'Machine') -or
                   ($colmena -eq 'HKCU' -and $d.Clase -eq 'User')
        if ($claseOk -and ($d.Clave.ToLowerInvariant() -eq $claveUsada)) { return 'Coincide' }
    }
    $d = $declaradas[0]
    return "Movida: $($d.Clase) $($d.Clave) ($($d.Archivo))"
}

# 2b. Respaldo del estado actual ANTES de cambiar nada
$archivoRespaldo = Join-Path $respaldo 'respaldo-registro.json'
$datosRespaldo = @{}
if (Test-Path $archivoRespaldo) {
    foreach ($e in (Get-Content $archivoRespaldo -Raw | ConvertFrom-Json)) {
        $datosRespaldo["$($e.Ruta)|$($e.Nombre)"] = $e
    }
}
foreach ($p in $politicas) {
    $clave = "$($p.Ruta)|$($p.Nombre)"
    if ($datosRespaldo.ContainsKey($clave)) { continue }
    $existia = $false
    $valorAnterior = $null
    if (Test-Path $p.Ruta) {
        $prop = Get-ItemProperty -Path $p.Ruta -Name $p.Nombre -ErrorAction SilentlyContinue
        if ($null -ne $prop) { $existia = $true; $valorAnterior = $prop.($p.Nombre) }
    }
    $datosRespaldo[$clave] = [pscustomobject]@{ Ruta = $p.Ruta; Nombre = $p.Nombre; Existia = $existia; Valor = $valorAnterior }
}
@($datosRespaldo.Values) | ConvertTo-Json | Set-Content -Path $archivoRespaldo -Encoding UTF8
Write-Host "  Respaldo del registro guardado en $archivoRespaldo"

# 2c. Aplicar (solo si la plantilla no indica otra ubicacion) y releer el valor
foreach ($p in $politicas) {
    $estado = Comprobar-EnPlantillas $p.Ruta $p.Nombre
    if ($estado -like 'Movida:*') {
        Anotar-Error "$($p.Desc): NO aplicada. Este Windows declara $($p.Nombre) en otra ubicacion -> $($estado.Substring(8))"
        continue
    }
    # Si ya tiene el valor correcto (por ejemplo, aplicado antes o por gpedit), no se vuelve a escribir
    $actual = $null
    if (Test-Path $p.Ruta) {
        $prop = Get-ItemProperty -Path $p.Ruta -Name $p.Nombre -ErrorAction SilentlyContinue
        if ($null -ne $prop) { $actual = $prop.($p.Nombre) }
    }
    if ($null -ne $actual -and $actual -eq $p.Valor) {
        Write-Host "  OK  $($p.Desc)  [ya estaba aplicada]"
        continue
    }
    try {
        if (-not (Test-Path $p.Ruta)) { New-Item -Path $p.Ruta -Force | Out-Null }
        New-ItemProperty -Path $p.Ruta -Name $p.Nombre -PropertyType DWord -Value $p.Valor -Force | Out-Null
        $leido = (Get-ItemProperty -Path $p.Ruta -Name $p.Nombre).($p.Nombre)
        if ($leido -ne $p.Valor) {
            Anotar-Error "$($p.Desc): se escribio pero al releer vale '$leido'"
            continue
        }
        if ($estado -eq 'SinPlantilla') {
            Write-Host "  OK  $($p.Desc)  [sin plantilla ADMX en este Windows: se ignora si no la reconoce]" -ForegroundColor DarkYellow
        } else {
            Write-Host "  OK  $($p.Desc)"
        }
    } catch {
        Anotar-Error "$($p.Desc): $($_.Exception.Message)"
        Write-Host '         Solucion probada: aplicala con gpedit.msc (escribe con la cuenta del sistema).' -ForegroundColor Yellow
        if ($p.Nombre -eq 'AllowNewsAndInterests') {
            Write-Host '         Configuracion del equipo > Plantillas administrativas > Componentes de Windows >' -ForegroundColor Yellow
            Write-Host '         Widgets > "Permitir widgets" = Deshabilitada. Luego ejecuta: gpupdate /force' -ForegroundColor Yellow
        } else {
            Write-Host '         Busca la directiva en la tabla de referencia de la guia y luego ejecuta: gpupdate /force' -ForegroundColor Yellow
        }
    }
}

# --- 3. Componente opcional Recall ------------------------------------------
Write-Host "`n[3/7] Componente Recall" -ForegroundColor Cyan
$archivoRecall = Join-Path $respaldo 'estado-recall.txt'
$recall = $null
$motivo = ''
try { $recall = Get-WindowsOptionalFeature -Online -FeatureName 'Recall' } catch { $motivo = $_.Exception.Message }
if ($null -eq $recall) {
    Write-Host "  La caracteristica Recall no aparece en este equipo. Detalle de Windows: $motivo"
    if (-not (Test-Path $archivoRecall)) { Set-Content -Path $archivoRecall -Value 'NoExiste' }
} else {
    if (-not (Test-Path $archivoRecall)) { Set-Content -Path $archivoRecall -Value "$($recall.State)" }
    if ("$($recall.State)" -eq 'Enabled') {
        try {
            Disable-WindowsOptionalFeature -Online -FeatureName 'Recall' -NoRestart | Out-Null
            $nuevo = (Get-WindowsOptionalFeature -Online -FeatureName 'Recall').State
            if ("$nuevo" -eq 'Enabled') {
                Anotar-Error "Recall sigue en estado Enabled despues de deshabilitarlo"
            } else {
                Write-Host "  OK  Recall: $nuevo (se completa al reiniciar)."
            }
        } catch {
            Anotar-Error "Recall: $($_.Exception.Message)"
        }
    } else {
        Write-Host "  Estado actual: $($recall.State). No requiere cambios."
    }
}

# --- 4. Apps preinstaladas --------------------------------------------------
Write-Host "`n[4/7] Apps preinstaladas" -ForegroundColor Cyan
$apps = @(
    'Microsoft.Copilot'                       # Copilot
    'Microsoft.MicrosoftOfficeHub'            # Microsoft 365 Copilot (lanzador)
    'Microsoft.BingNews'                      # Noticias
    'Microsoft.BingWeather'                   # El tiempo
    'Microsoft.MicrosoftSolitaireCollection'  # Solitario
    'Microsoft.PowerAutomateDesktop'          # Power Automate
    'Microsoft.WindowsFeedbackHub'            # Centro de opiniones
    'Clipchamp.Clipchamp'                     # Clipchamp
)
if ($IncluirOpcionales) {
    $apps += @(
        'Microsoft.OutlookForWindows'         # Outlook (nuevo)
        'MSTeams'                             # Teams
        'Microsoft.Todos'                     # To Do
    )
}

$archivoApps = Join-Path $respaldo 'apps-quitadas.txt'
foreach ($a in $apps) {
    try {
        # Proteccion: nunca tocar paquetes que Windows marca como no removibles o de sistema
        $todas = @(Get-AppxPackage -AllUsers -Name $a)
        $protegido = @($todas | Where-Object { $_.NonRemovable -eq $true -or "$($_.SignatureKind)" -eq 'System' })
        if ($protegido.Count -gt 0) {
            Write-Host "  --  Omitida (Windows la marca como no removible/de sistema): $a" -ForegroundColor Yellow
            continue
        }

        # Usuario actual
        $instaladas = @(Get-AppxPackage -Name $a)
        foreach ($pkg in $instaladas) {
            try {
                Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop
            } catch {
                $m = $_.Exception.Message
                if ($m -match '0x80073D02') { $m = "$m (la app esta abierta: cierrala y vuelve a ejecutar el script)" }
                Anotar-Error "$a (usuario): $m"
            }
        }

        # Copia provisionada (la que se instalaria en usuarios nuevos)
        $prov = @(Get-AppxProvisionedPackage -Online | Where-Object { $_.DisplayName -eq $a })
        foreach ($pp in $prov) {
            try {
                Remove-AppxProvisionedPackage -Online -PackageName $pp.PackageName -ErrorAction Stop | Out-Null
            } catch {
                Anotar-Error "$a (provisionada): $($_.Exception.Message)"
            }
        }

        # Verificacion real: volver a consultar al sistema
        $quedaUsuario = @(Get-AppxPackage -Name $a).Count
        $quedaProv    = @(Get-AppxProvisionedPackage -Online | Where-Object { $_.DisplayName -eq $a }).Count
        if ($instaladas.Count -eq 0 -and $prov.Count -eq 0) {
            Write-Host "  --  No instalada: $a"
        } elseif ($quedaUsuario -eq 0 -and $quedaProv -eq 0) {
            Add-Content -Path $archivoApps -Value $a
            Write-Host "  OK  Quitada y comprobada: $a"
        } else {
            Anotar-Error "$a sigue presente despues de quitarla (usuario: $quedaUsuario, provisionada: $quedaProv)"
        }
    } catch {
        Anotar-Error "$a : $($_.Exception.Message)"
    }
}

# --- 5. Servicio DiagTrack (opcional) --------------------------------------
Write-Host "`n[5/7] Servicio DiagTrack" -ForegroundColor Cyan
if ($DesactivarDiagTrack) {
    $archivoSvc = Join-Path $respaldo 'estado-diagtrack.txt'
    $svc = Get-Service -Name 'DiagTrack' -ErrorAction SilentlyContinue
    if ($null -eq $svc) {
        Write-Host '  El servicio DiagTrack no existe. Nada que hacer.'
    } else {
        if (-not (Test-Path $archivoSvc)) { Set-Content -Path $archivoSvc -Value "$($svc.StartType)" }
        try {
            if ($svc.Status -ne 'Stopped') { Stop-Service -Name 'DiagTrack' -Force }
            Set-Service -Name 'DiagTrack' -StartupType Disabled
            $svc = Get-Service -Name 'DiagTrack'
            if ("$($svc.StartType)" -eq 'Disabled' -and "$($svc.Status)" -eq 'Stopped') {
                Write-Host '  OK  DiagTrack detenido y deshabilitado (comprobado).'
            } else {
                Anotar-Error "DiagTrack quedo en Inicio=$($svc.StartType), Estado=$($svc.Status)"
            }
        } catch {
            Anotar-Error "DiagTrack: $($_.Exception.Message)"
        }
    }
} else {
    Write-Host '  Omitido (usa -DesactivarDiagTrack si lo quieres).'
}

# --- 6. Servicio WSAIFabricSvc (Windows AI Fabric Service) a Manual --------
Write-Host "`n[6/7] Servicio WSAIFabricSvc (Windows AI Fabric Service) a Manual" -ForegroundColor Cyan
$archivoFabric = Join-Path $respaldo 'estado-wsaifabric.txt'
$claveFabric   = 'HKLM:\SYSTEM\CurrentControlSet\Services\WSAIFabricSvc'
$fabric = Get-Service -Name 'WSAIFabricSvc' -ErrorAction SilentlyContinue
if ($null -eq $fabric) {
    Write-Host '  El servicio WSAIFabricSvc no existe en este equipo. Nada que hacer.'
} else {
    # Tipo de inicio real (registro): 2 = Automatico, 3 = Manual, 4 = Deshabilitado
    $regFabric = Get-ItemProperty -Path $claveFabric -ErrorAction SilentlyContinue
    $inicio    = "$($regFabric.Start)"
    $retrasado = '0'
    if ($null -ne $regFabric.DelayedAutostart) { $retrasado = "$([int]$regFabric.DelayedAutostart)" }
    if (-not (Test-Path $archivoFabric)) { Set-Content -Path $archivoFabric -Value "$inicio,$retrasado" }
    if ($inicio -eq '3') {
        Write-Host '  OK  WSAIFabricSvc ya estaba en Manual  [ya estaba aplicada]'
    } elseif ($inicio -eq '4') {
        Write-Host '  --  WSAIFabricSvc esta Deshabilitado. Se deja asi (no se cambia a Manual).' -ForegroundColor Yellow
    } else {
        try {
            Set-Service -Name 'WSAIFabricSvc' -StartupType Manual
            $nuevo = "$((Get-ItemProperty -Path $claveFabric).Start)"
            if ($nuevo -eq '3') {
                Write-Host '  OK  WSAIFabricSvc en Manual (comprobado). Sigue activo hasta reiniciar; despues solo arranca si una funcion de IA lo pide.'
            } else {
                Anotar-Error "WSAIFabricSvc quedo con Start=$nuevo, se esperaba 3 (Manual)"
            }
        } catch {
            Anotar-Error "WSAIFabricSvc: $($_.Exception.Message)"
            Write-Host '         Alternativa: services.msc > abre el servicio cuyo "Nombre de servicio" es WSAIFabricSvc >' -ForegroundColor Yellow
            Write-Host '         Tipo de inicio = Manual > Aceptar.' -ForegroundColor Yellow
        }
    }
}

# --- 7. Comprobar que Windows Update no fue tocado -------------------------
Write-Host "`n[7/7] Servicios de Windows Update" -ForegroundColor Cyan
foreach ($s in 'wuauserv','BITS','UsoSvc','WaaSMedicSvc','CryptSvc','DoSvc','TrustedInstaller') {
    $x = Get-Service -Name $s -ErrorAction SilentlyContinue
    if ($null -eq $x) { Write-Host "  ??  $s no encontrado" -ForegroundColor Yellow; continue }
    if ("$($x.StartType)" -eq 'Disabled') {
        Anotar-Error "$s esta DESHABILITADO (este script no lo toca; revisa que otra cosa lo cambio)"
    } else {
        Write-Host ("  OK  {0,-17} Inicio: {1,-10} Estado: {2}" -f $s, $x.StartType, $x.Status)
    }
}

# --- Resumen ------------------------------------------------------------------
Write-Host "`nRegistro de esta ejecucion: $respaldo"
if ($script:errores -eq 0) {
    Write-Host 'Listo, sin errores. REINICIA el equipo para completar los cambios.' -ForegroundColor Green
    Stop-Transcript | Out-Null
    exit 0
} else {
    Write-Host "Terminado con $($script:errores) error(es). Revisa las lineas ERROR antes de reiniciar." -ForegroundColor Red
    Stop-Transcript | Out-Null
    exit 2
}
