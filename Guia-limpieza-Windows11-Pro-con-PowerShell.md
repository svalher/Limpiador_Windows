# Guía: limpieza de Windows 11 Pro sin herramientas externas (con PowerShell)

Versión del 8 de diciembre de 2026 · Sergio Valdez Hernández

## Resumen

Con tres scripts de PowerShell y unos ajustes en Configuración, se reducen la telemetría y la IA de Windows 11 Pro y se quitan las apps de relleno, sin tocar Windows Update. Todo usa herramientas que ya trae Windows y se puede revertir.

**Qué se logra:**

- Telemetría en el nivel más bajo que permite Pro ("Requerido"), sin ID de publicidad, sin historial de actividad y sin experiencias personalizadas.
- Recall eliminado del equipo. Click to Do y la IA de Paint (Cocreator, relleno generativo, Image Creator) desactivados.
- Widgets desactivados y sin resultados de Bing al buscar en el menú Inicio.
- Servicio WSAIFabricSvc (Windows AI Fabric Service) en Manual: deja de iniciar con Windows.
- Copilot, Microsoft 365 Copilot, Noticias, El tiempo, Solitario, Power Automate, Centro de opiniones y Clipchamp desinstalados. Outlook nuevo, Teams y To Do solo si los pides.

**Qué no se puede lograr en Pro:**

- **Apagar la telemetría al 100%.** Microsoft indica que el nivel "Diagnostic data off" solo existe en Windows Server, Enterprise y Education. En Pro el mínimo es "Requerido", que además es el mínimo que Microsoft recomienda para que Windows Update reporte fallos.
- **Que las apps quitadas no regresen nunca.** Una actualización anual (por ejemplo, 25H2 → 26H2) puede reinstalar alguna. La sección de mantenimiento explica cómo detectarlo.
- **Usar la política oficial para quitar apps en bloque** ("Remove Default Microsoft Store packages"). Microsoft la documenta solo para Enterprise y Education 25H2. Por eso la guía usa PowerShell.

**Requisitos:**

- Windows 11 Pro 24H2 o posterior. Las políticas de Recall piden 24H2 con KB5055627 (compilación 26100.3915) o superior.
- Tu propia cuenta debe ser de administrador. Ejecuta todo desde esa cuenta, no con las credenciales de otro usuario, porque varios ajustes se guardan en tu perfil (HKCU).
- Usar **Windows PowerShell 5.1** (`powershell.exe`), que ya viene en Windows. No PowerShell 7: los comandos de apps (Appx) funcionan de forma nativa solo en 5.1.
- Unos 20 minutos y dos reinicios.

## Paso 0: preparación

Antes de cambiar nada, confirma la versión de Windows, ten tu clave de BitLocker a la mano y deja Windows al día.

1. Abre la terminal de administrador. Haz clic derecho en el botón Inicio y elige **Terminal (Administrador)**. Acepta el aviso de Control de cuentas de usuario.
2. Confirma que la pestaña abierta es **Windows PowerShell** y no PowerShell 7. Ejecuta:

    ```powershell
    $PSVersionTable.PSEdition
    ```

    Debe responder `Desktop`. Si responde `Core`, abre una pestaña nueva con la flecha ∨ y elige **Windows PowerShell**.

3. Revisa la versión y la edición:

    ```powershell
    Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' | Select-Object EditionID, DisplayVersion, CurrentBuild, UBR
    ```

    `EditionID` debe decir `Professional`. `DisplayVersion` debe ser `24H2` o posterior. Anota los cuatro valores.

4. Comprueba que tienes la clave de recuperación de BitLocker. Entra a https://aka.ms/myrecoverykey desde el celular o desde otra computadora. Si no aparece ahí, ejecuta:

    ```powershell
    manage-bde -protectors -get C:
    ```

    Copia el número de 48 dígitos que aparece bajo "Contraseña numérica" y guárdalo fuera de la laptop. Estos cambios no deberían pedirte esa clave, pero si algo sale mal, sin ella no recuperas tus archivos.

5. Actualiza Windows. Ve a **Configuración → Windows Update → Buscar actualizaciones**. Instala todo y reinicia hasta que ya no aparezcan nuevas.
6. Cierra todas las apps que vas a quitar (Copilot, Outlook, Teams y las demás). Una app abierta puede fallar al desinstalarse.

No hace falta que crees el punto de restauración a mano. El script lo crea y comprueba que exista. Windows solo permite un punto cada 24 horas. Si ya creaste uno hoy, el script te lo avisa y te pregunta si quieres seguir usando ese.

## Paso 1: guardar los scripts y comprobar que no tienen errores

Guarda los tres scripts en una carpeta y deja que el propio analizador de PowerShell confirme que no tienen errores de sintaxis antes de ejecutar nada.

1. Usa la carpeta `Scripts` de este paquete, o cópiala a otro lugar (por ejemplo `C:\Scripts\Debloat`). No copies los scripts a mano: un carácter mal copiado puede cambiar lo que hace el script.
2. Entra a la carpeta y desbloquea los archivos. Windows marca como "de internet" lo que descargas, y eso puede impedir que se ejecuten:

    ```powershell
    Set-Location "<ruta de la carpeta Scripts>"
    Get-ChildItem *.ps1 | Unblock-File
    ```

3. **Comprueba la huella** para confirmar que los archivos están completos y sin cambios. Cada huella debe coincidir con la de la tabla:

    ```powershell
    Get-FileHash *.ps1 -Algorithm SHA256 | Format-Table Hash, Path -AutoSize
    ```

    | Archivo | SHA256 |
    | --- | --- |
    | 01-Aplicar.ps1 | EFB094AC8F698DA3C5DD90DC302614637ECE8FF2B1F8693E6412E50A6E923456 |
    | 02-Verificar.ps1 | 062D43BB972C168519BE0B4B5812E28A8BF452FA077ADBD09956AFC1BD647FF4 |
    | 03-Revertir.ps1 | 540E628942C23F294AD0F32F1013E02EAF5C19CB586150BEA9843FD90820B293 |
    | 04-Monitorear-IA.ps1 | 575590E5D159278B424F6B1987C9E918ADA71D23A56F5C8C8C6AF8CC7F62C528 |

4. Revisa la sintaxis con el analizador oficial de PowerShell. Esto **no ejecuta** los scripts, solo los lee:

    ```powershell
    foreach ($f in Get-ChildItem *.ps1) {
        $errores = $null
        [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$errores) | Out-Null
        if ($errores.Count -eq 0) { "OK     $($f.Name)" }
        else { "ERROR  $($f.Name)"; $errores | ForEach-Object { "  Linea $($_.Extent.StartLineNumber): $($_.Message)" } }
    }
    ```

    Deben salir tres líneas `OK`. Si aparece `ERROR`, no sigas: el archivo se dañó. Descárgalo de nuevo.

Los scripts no usan acentos a propósito. Windows PowerShell 5.1 lee mal los acentos de archivos sin la marca de codificación (BOM), y así se evita ese problema.

## Paso 2: ejecutar 01-Aplicar.ps1

Ejecuta el script desde la terminal de administrador, dentro de la carpeta de los scripts. `-ExecutionPolicy Bypass` permite el script solo esta vez y no cambia la configuración permanente de PowerShell.

**Opción recomendada** (no toca DiagTrack ni Outlook, Teams y To Do):

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\01-Aplicar.ps1
```

**Con opciones** (puedes usar una, las dos o ninguna):

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\01-Aplicar.ps1 -DesactivarDiagTrack -IncluirOpcionales
```

| Opción | Qué hace | Cuándo usarla |
| --- | --- | --- |
| `-DesactivarDiagTrack` | Detiene y deshabilita el servicio "Experiencias del usuario y telemetría asociadas", que es el que envía los datos de diagnóstico. | Si quieres el mínimo envío posible. A cambio, Microsoft deja de recibir reportes cuando falla una actualización. Windows Update sigue funcionando. |
| `-IncluirOpcionales` | También quita Outlook (nuevo), Teams y To Do. | Solo si no usas esas apps. Si tu escuela usa Teams o correo de Microsoft 365, no la uses. |

**Qué vas a ver**, en siete bloques:

1. **Punto de restauración.** Debe decir `OK  Punto de restauracion creado y comprobado`. Si ya había uno de las últimas 24 horas, o la Protección del sistema está apagada, te avisa y te pide escribir `SI` para seguir sin crear otro. Cualquier otra respuesta cancela sin cambiar nada.
2. **Políticas.** Diecisiete líneas `OK`. Antes de cambiar algo, guarda el valor original de cada clave en `C:\DebloatRespaldo\respaldo-registro.json`.
3. **Componente Recall.** Lo deshabilita si estaba activo. Si dice que no existe, está bien.
4. **Apps.** `Quitada` o `No instalada` por cada app. También quita la copia "provisionada", la que se instalaría en un usuario nuevo.
5. **DiagTrack.** Dice `Omitido` si no usaste la opción.
6. **WSAIFabricSvc.** Lo pone en Manual y lo comprueba. Si ya estaba en Manual dice "ya estaba aplicada"; si estaba Deshabilitado, lo deja así. Guarda el tipo de inicio original en `C:\DebloatRespaldo\estado-wsaifabric.txt`.
7. **Servicios de Windows Update.** Muestra siete servicios. Ninguno debe aparecer en rojo ni como `Disabled`. El script no los toca: este bloque es solo una comprobación.

Si alguna línea dice `ERROR`, el script sigue con lo demás. Al final revisa el registro completo en `C:\DebloatRespaldo\aplicar-<fecha>.log`.

**Protecciones de la versión 2 (revisada para 24H2, 25H2 y 26H2):**

- **Políticas movidas.** Antes de escribir cada política, el script lee las plantillas ADMX de tu propio Windows (`C:\Windows\PolicyDefinitions`) y compara la clave del registro que declara Microsoft con la que usa el script. Si una actualización la movió, **no la escribe** y muestra `ERROR` con la ubicación nueva. Si la política no aparece en ninguna plantilla (no pasa en tu 26H2: las 17 tienen plantilla; podría pasar con `DisableClickToDo` en versiones anteriores, donde aún no tenía plantilla), la escribe igual y lo marca en amarillo: Windows ignora un valor que no reconoce.
- **Paquetes no removibles.** Antes de quitar una app, revisa si Windows la marca como `NonRemovable` o con firma de sistema (`SignatureKind = System`). Si es así, la omite y lo dice en lugar de fallar.
- **Errores silenciosos.** Después de cada eliminación, de cada valor escrito, de Recall y de DiagTrack, vuelve a consultar al sistema. Si algo sigue igual, lo cuenta como error aunque el comando no se haya quejado.
- **Resumen final.** Muestra cuántos errores hubo y termina con código de salida 2 si hubo alguno (0 si todo salió bien). `02-Verificar.ps1` y `03-Revertir.ps1` hacen lo mismo. Si la reversión tiene errores, conserva el respaldo para que puedas reintentar.

**Si una política marca ERROR al escribirse** (caso real, 3 de diciembre de 2026, Windows 11 Pro 26H2, compilación 26300.10075): `Widgets desactivados: Intento de realizar una operación no válida`. Windows rechazó la escritura directa de `AllowNewsAndInterests` aunque los permisos de la clave eran los normales (Administradores con control total). No se identificó la causa de fondo. Lo que sí funcionó fue aplicarla por gpedit, que escribe con la cuenta del sistema:

1. **Windows + R** → `gpedit.msc`.
2. **Configuración del equipo → Plantillas administrativas → Componentes de Windows → Widgets → Permitir widgets → Deshabilitada → Aceptar**.
3. En la terminal de administrador: `gpupdate /force` y luego `reg query "HKLM\SOFTWARE\Policies\Microsoft\Dsh" /v AllowNewsAndInterests`. Debe mostrar `REG_DWORD    0x0`.
4. Reinicia y ejecuta `02-Verificar.ps1`.

Desde la versión del 3 de diciembre, el script muestra estas instrucciones si vuelve a ocurrir. Para cualquier otra política que falle así, el camino es el mismo: busca su directiva en la tabla de referencia y aplícala con gpedit.

Puedes ejecutarlo otra vez sin problema, por ejemplo después de una actualización grande o para agregar las opciones. Las políticas que ya tienen el valor correcto no se vuelven a escribir (aparecen como "ya estaba aplicada"), y el respaldo original se conserva. No hace falta revertir antes.

## Paso 3: ajustes manuales en Configuración

Estos ajustes no tienen una política equivalente en Pro, o son de tu cuenta y se cambian más seguro a mano. Abre Configuración con **Windows + I**. Los nombres pueden variar un poco según la actualización instalada.

- [ ] **Privacidad y seguridad → General**: apaga los cuatro interruptores. El de "ID de publicidad" ya aparecerá bloqueado por la política.
- [ ] **Privacidad y seguridad → Diagnóstico y comentarios**: "Enviar datos de diagnóstico opcionales" ya aparece apagado y bloqueado por la política, y eso es lo esperado. Apaga "Mejorar la escritura a mano y la escritura con teclado" y "Experiencias personalizadas". En "Frecuencia de comentarios" elige **Nunca**. En "Eliminar datos de diagnóstico" presiona **Eliminar**.
- [ ] **Privacidad y seguridad → Permisos de búsqueda**: apaga la búsqueda de contenido en la nube (cuenta Microsoft y cuenta profesional o educativa) y el historial de búsqueda en este dispositivo.
- [ ] **Privacidad y seguridad → Historial de actividad**: apaga "Almacenar mi historial de actividad en este dispositivo" si aún aparece encendido, y presiona **Borrar historial**.
- [ ] **Personalización → Inicio**: apaga las recomendaciones de sugerencias, accesos directos y apps nuevas, y las notificaciones relacionadas con la cuenta.
- [ ] **Personalización → Pantalla de bloqueo**: apaga "Obtener datos curiosos, sugerencias, trucos y mucho más".
- [ ] **Sistema → Notificaciones → Configuración adicional**: desmarca las tres casillas (experiencia de bienvenida, sugerencias para terminar de configurar y sugerencias al usar Windows).
- [ ] **Tecla Copilot** (si tu teclado la tiene): desde la actualización de septiembre de 2026 (KB5124010), en **Bluetooth y dispositivos → Teclado** puedes hacer que funcione como **Ctrl derecho** o como tecla de menú contextual. En versiones anteriores, la opción está en **Personalización → Entrada de texto → Personalizar la tecla Copilot del teclado**, donde puedes elegir **Buscar**.

## Paso 4: reiniciar y verificar

Reinicia, ejecuta el script de verificación y confirma que Windows Update busca actualizaciones sin errores. Este script no cambia nada.

1. Reinicia el equipo. Quitar Recall y aplicar las políticas exige reiniciar.
2. Abre de nuevo **Terminal (Administrador)** con Windows PowerShell y ejecuta, dentro de la carpeta de los scripts:

    ```powershell
    powershell.exe -ExecutionPolicy Bypass -File .\02-Verificar.ps1
    ```

3. Revisa el resultado de cada bloque:
    - **Políticas:** 17 líneas `OK`.
    - **Recall:** `Disabled`, `DisabledWithPayloadRemoved` o "no aparece".
    - **Apps:** todas con `No instalada`.
    - **Servicios de Windows Update:** ninguno en `Disabled`, y `WSAIFabricSvc: Manual`.
    - **Búsqueda de actualizaciones:** usa la API oficial de Windows Update (`Microsoft.Update.Session`) y tarda de 1 a 5 minutos. Debe decir `OK  Windows Update respondio` y mostrar cuántas actualizaciones hay pendientes. Cero también es correcto.
4. Al final debe aparecer `Todo correcto.`. Si hay líneas `FALLA`, vuelve a ejecutar `01-Aplicar.ps1`, reinicia y verifica otra vez. Si la falla está en Windows Update, revisa el registro del paso 2 antes de cualquier otra cosa.
5. Confírmalo también a mano: **Configuración → Windows Update → Buscar actualizaciones** debe buscar y descargar sin errores.
6. Comprueba a simple vista:
    - La barra de tareas ya no muestra el ícono de Widgets y **Windows + W** no abre nada.
    - Al buscar en Inicio solo salen resultados locales, sin "Buscar en la web".
    - Copilot ya no aparece en la lista de apps.
    - **Microsoft Store** abre y descarga apps con normalidad.

## Referencia: qué cambia exactamente

Todas las claves son DWORD. Las de `HKLM` afectan a todo el equipo y las de `HKCU` solo a tu usuario. Cada fila se comprobó con la documentación de Microsoft y, el 3 de diciembre de 2026, con las plantillas ADMX de un Windows 11 Pro 26H2 (compilación 26300.10075).

| Qué | Ruta del registro | Valor |
| --- | --- | --- |
| Datos de diagnóstico en "Requerido" | `HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection` | `AllowTelemetry` = 1 |
| Sin solicitudes de comentarios | `HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection` | `DoNotShowFeedbackNotifications` = 1 |
| ID de publicidad apagado | `HKLM\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo` | `DisabledByGroupPolicy` = 1 |
| Historial de actividad apagado | `HKLM\SOFTWARE\Policies\Microsoft\Windows\System` | `EnableActivityFeed` = 0, `PublishUserActivities` = 0, `UploadUserActivities` = 0 |
| Sin experiencias personalizadas | `HKCU\SOFTWARE\Policies\Microsoft\Windows\CloudContent` | `DisableTailoredExperiencesWithDiagnosticData` = 1 |
| Sin resultados web en Inicio | `HKCU\SOFTWARE\Policies\Microsoft\Windows\Explorer` | `DisableSearchBoxSuggestions` = 1 |
| Recall quitado del equipo | `HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI` | `AllowRecallEnablement` = 0 |
| Recall sin capturas | `HKLM` y `HKCU` `\SOFTWARE\Policies\Microsoft\Windows\WindowsAI` | `DisableAIDataAnalysis` = 1 |
| Click to Do apagado | `HKLM` y `HKCU` `\SOFTWARE\Policies\Microsoft\Windows\WindowsAI` | `DisableClickToDo` = 1 |
| Paint sin IA | `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint` | `DisableCocreator` = 1, `DisableGenerativeFill` = 1, `DisableImageCreator` = 1 |
| Widgets apagados | `HKLM\SOFTWARE\Policies\Microsoft\Dsh` | `AllowNewsAndInterests` = 0 |
| WSAIFabricSvc en Manual (servicio, no política) | `HKLM\SYSTEM\CurrentControlSet\Services\WSAIFabricSvc` | `Start` = 3 (Manual). Se cambia con `Set-Service`, no escribiendo el registro. |

**Notas que conviene saber:**

- WSAIFabricSvc (Windows AI Fabric Service) da soporte a las funciones de IA locales; Recall, Click to Do y Subtítulos en directo dependen de él. En Manual no arranca con Windows, pero puede iniciarse si una función lo pide, así que Subtítulos en directo sigue disponible. No se deshabilita: hay reportes de inestabilidad al hacerlo. Microsoft no tiene documentación pública de este servicio.

- Las políticas de Paint **no** van en la clave `WindowsAI`, aunque muchas guías lo dicen. Microsoft documenta que se guardan en `...\CurrentVersion\Policies\Paint`.
- La documentación web de Microsoft lista `DisableClickToDo` solo para compilaciones Insider, pero las plantillas de Windows 11 26H2 ya la incluyen como "Deshabilitar Click to Do".
- `DisableSearchBoxSuggestions` corresponde a la directiva "Desactivar la visualización de las entradas de búsqueda recientes en el cuadro de búsqueda del Explorador de archivos", así que también deja de mostrar búsquedas recientes en el Explorador.
- No se usa `RemoveMicrosoftCopilotApp`. Microsoft Learn la marca como no compatible con Pro en una tabla y compatible en otra. Además, solo actúa si Copilot no se abrió en 28 días. Quitar el paquete directamente es más seguro.
- No se usa `TurnOffWindowsCopilot`. Microsoft la marca como obsoleta y aclara que no aplica a la app nueva de Copilot.
- No se usa "Desactivar experiencias del consumidor de Microsoft" (`DisableWindowsConsumerFeatures`). Solo aplica a Enterprise y Education.

## Lo que no debes tocar

Esto es lo que rompe Windows Update, la Tienda o los juegos en la mayoría de las guías de "debloat". Los scripts no tocan nada de esta lista.

| No toques | Por qué |
| --- | --- |
| Servicios `wuauserv`, `BITS`, `UsoSvc`, `WaaSMedicSvc`, `CryptSvc`, `DoSvc`, `TrustedInstaller` | Son el motor de Windows Update: descargan, verifican e instalan las actualizaciones. |
| Servicio `wlidsvc` (Ayudante para el inicio de sesión de cuenta Microsoft) | Microsoft documenta que, si lo deshabilitas, Windows Update deja de ofrecer las actualizaciones de características. |
| Archivo `hosts` y bloqueos de dominios de Microsoft en el firewall | Cortan Windows Update, la activación, la Tienda y Defender. |
| Microsoft Defender y Seguridad de Windows (`Microsoft.SecHealthUI`) | Es tu antivirus. |
| `Microsoft.GetHelp` (Obtener ayuda) | Desde 2024, los solucionadores de problemas de Windows, incluido el de BITS, se abren dentro de esta app. Si la quitas, pierdes el solucionador que usarías si Windows Update falla. |
| `Microsoft.WindowsStore`, `Microsoft.StorePurchaseApp`, `Microsoft.DesktopAppInstaller` | Son la Tienda y `winget`. Sin ellas no puedes reinstalar apps ni actualizarlas. |
| Paquetes `Microsoft.VCLibs.*`, `Microsoft.UI.Xaml.*`, `Microsoft.NET.Native.*`, `Microsoft.WindowsAppRuntime.*` | Son bibliotecas que muchas apps necesitan para abrir. |
| Extensiones de códecs (HEVC, HEIF, VP9, AV1, WebMedia, Webp, Raw) y `Microsoft.Windows.Photos` | Sin ellas no se ven ciertos videos ni fotos. |
| Microsoft Edge y WebView2 | Apps como Teams y el nuevo Outlook usan WebView2 para mostrar su interfaz. En México, Edge no se puede desinstalar de forma oficial. |
| `Microsoft.GamingApp`, `Microsoft.GamingServices`, `Microsoft.XboxIdentityProvider`, `Microsoft.Xbox.TCUI` | Los juegos de PC Game Pass y de Microsoft Store los necesitan para instalarse, iniciar sesión y guardar partidas. |
| MyASUS y las demás utilidades de ASUS | Desde ahí se actualizan la BIOS y los controladores del modelo. |

Tampoco se quita `Microsoft.BingSearch`: no hay documentación de Microsoft que diga qué deja de funcionar sin él, y los resultados web ya se desactivan con la política.

## Cómo revertir

Hay dos formas: el script de reversión, que deshace solo estos cambios, o el punto de restauración, que regresa todo el sistema.

**Con el script** (recomendado), dentro de la carpeta de los scripts:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\03-Revertir.ps1
```

El script:

1. Lee `C:\DebloatRespaldo\respaldo-registro.json` y regresa cada valor a como estaba. Si un valor no existía antes, lo borra.
2. Vuelve a habilitar Recall solo si estaba habilitado antes.
3. Regresa DiagTrack a su tipo de inicio original, si lo habías desactivado.
4. Regresa WSAIFabricSvc a su tipo de inicio original (incluido "Automático (inicio retrasado)" si era el caso).
5. Muestra las apps que se quitaron. Esas se reinstalan a mano desde **Microsoft Store**, buscándolas por nombre.
6. Si todo salió bien, renombra los archivos de respaldo como "usados". Si hubo errores, los conserva para reintentar.

Si aplicaste Widgets con gpedit, pon también **Permitir widgets** en **No configurada**. Después reinicia.

**Con el punto de restauración:** presiona **Windows + R**, escribe `rstrui.exe` y elige el punto "Antes de debloat …". Presiona antes **Detectar programas afectados** para ver qué se desinstalaría. Esto regresa el registro y la configuración del sistema, y quita programas, drivers y actualizaciones instalados después del punto. Las apps quitadas pueden no volver, así que reinstálalas desde la Tienda si las necesitas. Tus archivos personales no se tocan.

## Monitorear la memoria de la IA de Windows (04-Monitorear-IA.ps1)

En las PC Copilot+, los procesos **WorkloadsSessionHost** (IA de Windows, servidos por WSAIFabricSvc) cargan modelos en memoria. Lo normal es que suban durante unos minutos y vuelvan a bajar solos. Este script **solo lee**: mide cada minuto y guarda todo en un CSV que puedes abrir en Excel.

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\04-Monitorear-IA.ps1
```

Ejecútalo de preferencia en **Terminal (Administrador)**, para que pueda leer la memoria de todos los procesos. Presiona **Ctrl+C** para terminar y ver el resumen.

| Opción | Valor por defecto | Qué hace |
| --- | --- | --- |
| `-IntervaloSegundos` | 60 | Cada cuánto mide (de 5 a 3600). |
| `-DuracionMinutos` | 0 (sin límite) | Termina solo después de esos minutos. |
| `-UmbralWorkloadsMB` | 5120 | Alerta si WorkloadsSessionHost supera esta memoria… |
| `-MinutosSostenido` | 15 | …durante al menos estos minutos seguidos (los picos cortos no cuentan). |
| `-UmbralRamLibreGB` | 4 | Alerta si la RAM libre baja de este valor. |
| `-Sonido` | apagado | Pitido cuando hay alerta. |
| `-Carpeta` | Documentos\MonitorIA | Dónde guardar el CSV. |

Ejemplo de 8 horas con pitido: `powershell.exe -ExecutionPolicy Bypass -File .\04-Monitorear-IA.ps1 -DuracionMinutos 480 -Sonido`

**Cómo leerlo:**

- **Normal:** picos de unos minutos que vuelven a la base, sin alertas. En la prueba del 11 de diciembre de 2026 (31 GB de RAM) la base fue de unos 1.95 GB, el máximo de 2.96 GB y la RAM libre nunca bajó de 13.7 GB.
- **Revisar:** alertas de WorkloadsSessionHost sostenido por encima del umbral, RAM libre baja mientras trabajas o juegas, o "Informe de errores de Windows" activo en muchas mediciones.
- **"Sin mediciones desde…":** el equipo se suspendió. No es un error.

## Mantenimiento después de actualizaciones grandes

Después de cada actualización anual de Windows (por ejemplo, de 26H2 a 27H2), ejecuta `02-Verificar.ps1`. Si marca alguna `FALLA`, ejecuta otra vez `01-Aplicar.ps1` y reinicia.

- Las actualizaciones mensuales normalmente no borran las políticas. Las anuales sí pueden reinstalar apps.
- Microsoft cambia las políticas de IA con frecuencia. Antes de volver a ejecutar el script tras una actualización anual, revisa la página Policy CSP WindowsAI de Microsoft Learn por si alguna se volvió obsoleta o apareció una nueva.
- No conviene programar el script para que se ejecute solo. Si una actualización cambia algo, es mejor que lo veas en la verificación.

## Archivos

| Archivo | Líneas | Qué hace | ¿Cambia algo? |
| --- | --- | --- | --- |
| `01-Aplicar.ps1` | 413 | Crea el punto de restauración, guarda el respaldo, aplica las políticas, quita Recall y las apps, pone WSAIFabricSvc en Manual y opcionalmente apaga DiagTrack | Sí |
| `02-Verificar.ps1` | 202 | Revisa políticas, Recall, apps y servicios, y hace una búsqueda real en Windows Update | No |
| `03-Revertir.ps1` | 163 | Restaura los valores del respaldo, Recall, DiagTrack y WSAIFabricSvc, y lista las apps para reinstalarlas | Sí |
| `04-Monitorear-IA.ps1` | 157 | Registra memoria de la IA de Windows, RAM libre y WSAIFabricSvc en un CSV, con alertas y resumen | No |

Todos se detienen si no se ejecutan como administrador (`#Requires -RunAsAdministrator`) o si se abren en PowerShell 7. Los respaldos y registros quedan en `C:\DebloatRespaldo`: no borres esa carpeta mientras quieras poder revertir.

## Fuentes

- [Policy CSP – WindowsAI](https://learn.microsoft.com/en-us/windows/client-management/mdm/policy-csp-windowsai) (Microsoft Learn): Recall, Click to Do, Paint, Copilot.
- [Manage Recall](https://learn.microsoft.com/en-us/windows/client-management/manage-recall) (Microsoft Learn).
- [Policy CSP – NewsAndInterests](https://learn.microsoft.com/en-us/windows/client-management/mdm/policy-csp-newsandinterests) (Microsoft Learn): Widgets.
- [Configure Windows diagnostic data in your organization](https://learn.microsoft.com/en-us/windows/privacy/configure-windows-diagnostic-data-in-your-organization) (Microsoft Learn).
- [Manage connections from Windows OS components to Microsoft services](https://learn.microsoft.com/en-us/windows/privacy/manage-connections-from-windows-operating-system-components-to-microsoft-services) (Microsoft Learn).
- [Checkpoint-Computer (PowerShell 5.1)](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/checkpoint-computer?view=powershell-5.1) (Microsoft Learn).
- [Deprecation of MSDT and MSDT troubleshooters](https://support.microsoft.com/en-us/windows/deprecation-of-microsoft-support-diagnostic-tool-msdt-and-msdt-troubleshooters-0c5ac9a2-1600-4539-b9d0-069e71f9040a) (Soporte de Microsoft).
- [Understand updates to the Copilot key](https://support.microsoft.com/en-us/accessibility/windows/copilot/understand-updates-to-the-copilot-key-on-windows-devices) (Soporte de Microsoft).
- [Policy-based removal of pre-installed Microsoft Store apps](https://techcommunity.microsoft.com/blog/windows-itpro-blog/policy-based-removal-of-pre-installed-microsoft-store-apps/4463835) (Windows IT Pro Blog).
- [System Restore](https://support.microsoft.com/ro-RO/Windows/Experience/backup-recovery/system-restore) (Soporte de Microsoft).
- Plantillas ADMX/ADML de Windows 11 Pro 26H2 (compilación 26300.10075) del propio equipo, revisadas el 3 de diciembre de 2026.
