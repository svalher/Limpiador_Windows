#Requires -RunAsAdministrator
<#
    02-Verificar.ps1  (v2 - revisado para Windows 11 24H2, 25H2 y 26H2)
    Comprueba (sin cambiar nada):
      - que cada politica tiene el valor esperado,
      - que la ubicacion usada coincide con la que declaran las plantillas ADMX
        de ESTE Windows (detecta politicas movidas por una actualizacion),
      - que las apps siguen quitadas, tanto del usuario como la copia provisionada,
      - que los servicios de Windows Update no estan deshabilitados,
      - que WSAIFabricSvc sigue en Manual,
      - y hace una busqueda real de actualizaciones.
    Termina con codigo 0 si todo esta bien, o 2 si hubo fallas.
    Uso: powershell.exe -ExecutionPolicy Bypass -File .\02-Verificar.ps1
#>
$ErrorActionPreference = 'Stop'

if ($PSVersionTable.PSEdition -ne 'Desktop') {
    Write-Host 'Ejecuta este script en Windows PowerShell 5.1 (powershell.exe), no en PowerShell 7.' -ForegroundColor Red
    exit 1
}

$infoSO = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
Write-Host "Sistema: Windows $($infoSO.DisplayVersion) compilacion $($infoSO.CurrentBuild).$($infoSO.UBR) - Edicion: $($infoSO.EditionID)"
$fallos = 0
function Anotar-Falla([string]$texto) {
    $script:fallos++
    Write-Host "  FALLA  $texto" -ForegroundColor Red
}

# --- Plantillas ADMX de este Windows ---------------------------------------
$dirAdmx = Join-Path $env:windir 'PolicyDefinitions'
$plantillas = @()
foreach ($f in @(Get-ChildItem -Path $dirAdmx -Filter '*.admx' -ErrorAction SilentlyContinue)) {
    try {
        $xml = New-Object System.Xml.XmlDocument
        $xml.Load($f.FullName)
        $plantillas += [pscustomobject]@{ Archivo = $f.Name; Xml = $xml }
    } catch { }
}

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

function Comprobar-EnPlantillas($ruta, $nombre) {
    $colmena = $ruta.Substring(0, 4)
    $claveUsada = $ruta.Substring(6).ToLowerInvariant()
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

# --- 1. Politicas -------------------------------------------------------------
Write-Host "`n[1/5] Politicas (valor y ubicacion segun las plantillas ADMX: $($plantillas.Count) leidas)" -ForegroundColor Cyan
$esperadas = @(
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; Nombre = 'AllowTelemetry'; Valor = 1 }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'; Nombre = 'DoNotShowFeedbackNotifications'; Valor = 1 }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo'; Nombre = 'DisabledByGroupPolicy'; Valor = 1 }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Nombre = 'EnableActivityFeed'; Valor = 0 }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Nombre = 'PublishUserActivities'; Valor = 0 }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System'; Nombre = 'UploadUserActivities'; Valor = 0 }
    @{ Ruta = 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\CloudContent'; Nombre = 'DisableTailoredExperiencesWithDiagnosticData'; Valor = 1 }
    @{ Ruta = 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\Explorer'; Nombre = 'DisableSearchBoxSuggestions'; Valor = 1 }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Nombre = 'AllowRecallEnablement'; Valor = 0 }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Nombre = 'DisableAIDataAnalysis'; Valor = 1 }
    @{ Ruta = 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Nombre = 'DisableAIDataAnalysis'; Valor = 1 }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Nombre = 'DisableClickToDo'; Valor = 1 }
    @{ Ruta = 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI'; Nombre = 'DisableClickToDo'; Valor = 1 }
    @{ Ruta = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint'; Nombre = 'DisableCocreator'; Valor = 1 }
    @{ Ruta = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint'; Nombre = 'DisableGenerativeFill'; Valor = 1 }
    @{ Ruta = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint'; Nombre = 'DisableImageCreator'; Valor = 1 }
    @{ Ruta = 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh'; Nombre = 'AllowNewsAndInterests'; Valor = 0 }
)
foreach ($e in $esperadas) {
    $ruta = $e.Ruta; $nombre = $e.Nombre; $valor = $e.Valor
    $actual = $null
    if (Test-Path $ruta) {
        $prop = Get-ItemProperty -Path $ruta -Name $nombre -ErrorAction SilentlyContinue
        if ($null -ne $prop) { $actual = $prop.$nombre }
    }
    $ubic = Comprobar-EnPlantillas $ruta $nombre
    if ($ubic -like 'Movida:*') {
        Anotar-Falla "$nombre : este Windows la declara en otra ubicacion -> $($ubic.Substring(8))"
    } elseif ($actual -ne $valor) {
        Anotar-Falla "$nombre = $actual (esperado $valor)  [$ruta]"
    } elseif ($ubic -eq 'SinPlantilla') {
        Write-Host "  OK     $nombre = $actual  [sin plantilla ADMX: Windows la ignora si no la reconoce]" -ForegroundColor DarkYellow
    } else {
        Write-Host "  OK     $nombre = $actual  [ubicacion confirmada por ADMX]"
    }
}

# --- 2. Recall ----------------------------------------------------------------
Write-Host "`n[2/5] Componente Recall" -ForegroundColor Cyan
$recall = $null
$motivo = ''
try { $recall = Get-WindowsOptionalFeature -Online -FeatureName 'Recall' } catch { $motivo = $_.Exception.Message }
if ($null -eq $recall) {
    Write-Host "  OK     Recall no aparece en el equipo. Detalle de Windows: $motivo"
} elseif ("$($recall.State)" -eq 'Enabled') {
    Anotar-Falla 'Recall sigue habilitado (reinicia y vuelve a comprobar).'
} else {
    Write-Host "  OK     Estado: $($recall.State)"
}

# --- 3. Apps (usuario actual y copia provisionada) -------------------------
Write-Host "`n[3/5] Apps quitadas" -ForegroundColor Cyan
$archivoApps = Join-Path (Join-Path $env:SystemDrive 'DebloatRespaldo') 'apps-quitadas.txt'
$lista = @('Microsoft.Copilot','Microsoft.MicrosoftOfficeHub','Microsoft.BingNews','Microsoft.BingWeather',
           'Microsoft.MicrosoftSolitaireCollection','Microsoft.PowerAutomateDesktop',
           'Microsoft.WindowsFeedbackHub','Clipchamp.Clipchamp')
if (Test-Path $archivoApps) { $lista += @(Get-Content $archivoApps) }
$provisionados = @(Get-AppxProvisionedPackage -Online)
foreach ($a in ($lista | Sort-Object -Unique)) {
    $todas = @(Get-AppxPackage -AllUsers -Name $a)
    if (@($todas | Where-Object { $_.NonRemovable -eq $true -or "$($_.SignatureKind)" -eq 'System' }).Count -gt 0) {
        Write-Host "  Info   $a : Windows la marca como no removible/de sistema (01 la omite a proposito)" -ForegroundColor Yellow
        continue
    }
    $usuario = @(Get-AppxPackage -Name $a).Count
    $prov    = @($provisionados | Where-Object { $_.DisplayName -eq $a }).Count
    if ($usuario -eq 0 -and $prov -eq 0) {
        Write-Host "  OK     No instalada: $a"
    } else {
        Anotar-Falla "$a sigue presente (usuario: $usuario, provisionada: $prov)"
    }
}

# --- 4. Servicios de Windows Update -------------------------------------------
Write-Host "`n[4/5] Servicios de Windows Update" -ForegroundColor Cyan
foreach ($s in 'wuauserv','BITS','UsoSvc','WaaSMedicSvc','CryptSvc','DoSvc','TrustedInstaller') {
    $x = Get-Service -Name $s -ErrorAction SilentlyContinue
    if ($null -eq $x) { Write-Host "  ??     $s no encontrado" -ForegroundColor Yellow; continue }
    if ("$($x.StartType)" -eq 'Disabled') {
        Anotar-Falla "$s esta DESHABILITADO"
    } else {
        Write-Host ("  OK     {0,-17} Inicio: {1}" -f $s, $x.StartType)
    }
}
$dt = Get-Service -Name 'DiagTrack' -ErrorAction SilentlyContinue
if ($dt) { Write-Host "  Info   DiagTrack: Inicio $($dt.StartType), Estado $($dt.Status)" }
$archivoFabric = Join-Path (Join-Path $env:SystemDrive 'DebloatRespaldo') 'estado-wsaifabric.txt'
$regFabric = Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\WSAIFabricSvc' -ErrorAction SilentlyContinue
if ($null -eq $regFabric) {
    Write-Host '  Info   WSAIFabricSvc no existe en este equipo'
} else {
    $inicioFabric = "$($regFabric.Start)"
    if ($inicioFabric -eq '3') {
        Write-Host '  OK     WSAIFabricSvc: Manual'
    } elseif ($inicioFabric -eq '2' -and (Test-Path $archivoFabric)) {
        Anotar-Falla 'WSAIFabricSvc volvio a Automatico (esperado Manual). Vuelve a ejecutar 01-Aplicar.ps1'
    } elseif ($inicioFabric -eq '4') {
        Write-Host '  Info   WSAIFabricSvc: Deshabilitado'
    } else {
        Write-Host "  Info   WSAIFabricSvc: Start=$inicioFabric (2 = Automatico)"
    }
}

# --- 5. Busqueda real de actualizaciones (API oficial de Windows Update) ------
Write-Host "`n[5/5] Busqueda de actualizaciones (puede tardar 1-5 minutos)" -ForegroundColor Cyan
try {
    $sesion   = New-Object -ComObject Microsoft.Update.Session
    $buscador = $sesion.CreateUpdateSearcher()
    $res      = $buscador.Search("IsInstalled=0 and IsHidden=0")
    # ResultCode: 2 = correcto, 3 = correcto con errores, 4 = fallo
    if ($res.ResultCode -eq 2) {
        Write-Host "  OK     Windows Update respondio. Actualizaciones pendientes: $($res.Updates.Count)"
        foreach ($u in $res.Updates) { Write-Host "         - $($u.Title)" }
    } else {
        Anotar-Falla "Codigo de resultado de Windows Update: $($res.ResultCode)"
    }
} catch {
    Anotar-Falla "Windows Update: $($_.Exception.Message)"
}

if ($fallos -eq 0) {
    Write-Host "`nTodo correcto." -ForegroundColor Green
    exit 0
} else {
    Write-Host "`nSe encontraron $fallos problemas. Revisa las lineas FALLA." -ForegroundColor Yellow
    exit 2
}
