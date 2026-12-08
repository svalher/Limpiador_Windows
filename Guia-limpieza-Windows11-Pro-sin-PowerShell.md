# Guía: limpieza de Windows 11 Pro sin PowerShell

Versión del 8 de diciembre de 2026 · Sergio Valdez Hernández

## Resumen

Sin PowerShell se logra lo mismo que con los scripts: telemetría en el mínimo de Pro, Recall quitado, IA de Paint y Click to Do apagados, Widgets apagados, sin Bing en Inicio y sin las apps de relleno. Se hace con herramientas que ya trae Windows: Editor de directivas de grupo (`gpedit.msc`), Editor del Registro (`regedit`), Configuración, Servicios (`services.msc`) y Protección del sistema. Windows Update no se toca.

**Diferencias con la versión de PowerShell:**

- **No hay respaldo automático.** Para revertir, cada directiva vuelve a "No configurada" (sección Cómo revertir).
- **Las apps se quitan solo de tu usuario.** Las copias que Windows instalaría en un usuario nuevo solo se quitan con PowerShell o DISM. Si eres el único usuario, no importa.
- **La comprobación es manual.** Cada directiva escribe un valor en el registro, y la guía te dice cuál buscar con `regedit` para confirmar que se aplicó.

**Cómo se verificó esta guía:**

- Las claves del registro y los nombres en inglés de las directivas se comprobaron contra la documentación de Microsoft Learn (sección Fuentes).
- El 3 de diciembre de 2026 se compararon las 17 directivas con las plantillas de un Windows 11 Pro 26H2 (compilación 26300.10075, archivos `.admx` y `.adml` en español). Las 17 están en la misma clave del registro y con los mismos valores que indica esta guía. Los nombres de las tablas son los que muestra gpedit en esa versión. Las carpetas "Recopilación de datos y compilaciones de versión preliminar" y "Explorador de archivos" vienen de otro archivo de idioma que no se revisó, así que podrían variar un poco.

**Requisitos:** Windows 11 Pro 24H2 o posterior, una cuenta de administrador (la tuya) y unos 40 minutos.

## Paso 1: punto de restauración y preparación

Crea un punto de restauración antes de cambiar nada. Si algo sale mal, puedes regresar el sistema a como estaba.

1. Instala todas las actualizaciones en **Configuración → Windows Update → Buscar actualizaciones**. Reinicia hasta que no aparezcan nuevas.
2. Ten a la mano tu clave de recuperación de BitLocker. Puedes verla en https://aka.ms/myrecoverykey desde otro dispositivo.
3. Presiona **Windows + R**, escribe `SystemPropertiesProtection` y presiona Enter.
4. En la pestaña **Protección del sistema**, revisa que el disco del sistema (C:) diga **Activada**. Si dice **Desactivada**, selecciónalo, presiona **Configurar…**, elige **Activar protección del sistema** y presiona **Aceptar**.
5. Presiona **Crear…**, escribe `Antes de debloat` y presiona **Crear**.
6. Espera el mensaje "El punto de restauración se creó correctamente" y presiona **Cerrar**.

Cierra todas las apps que vas a desinstalar en el paso 4 (Copilot, Outlook, Teams y las demás).

## Paso 2: directivas en el Editor de directivas de grupo

Configura 17 directivas en gpedit: 13 en Configuración del equipo y 4 en Configuración de usuario.

**Cómo cambiar cada una:**

1. Presiona **Windows + R**, escribe `gpedit.msc` y presiona Enter.
2. En el panel izquierdo, abre la carpeta de la columna **Carpeta**. Todas están dentro de **Plantillas administrativas**.
3. En el panel derecho, haz doble clic en la directiva.
4. Elige la opción de la columna **Ponla en** y presiona **Aceptar**.
5. Si no encuentras el nombre, haz clic en la carpeta y luego en el encabezado **Configuración** para ordenar alfabéticamente.

**Configuración del equipo → Plantillas administrativas**

| # | Carpeta | Directiva (nombre exacto en gpedit 26H2) | Ponla en | Valor que debe aparecer en el registro |
| --- | --- | --- | --- | --- |
| 1 | Componentes de Windows → Recopilación de datos y compilaciones de versión preliminar | Permitir datos de diagnóstico | **Habilitada** y, en Opciones, "Enviar datos de diagnóstico necesarios" | `HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection` → `AllowTelemetry` = 1 |
| 2 | (misma carpeta) | No volver a mostrar notificaciones de comentarios | **Habilitada** | misma clave → `DoNotShowFeedbackNotifications` = 1 |
| 3 | Sistema → Perfiles de usuario | Desactivar el identificador de publicidad | **Habilitada** | `HKLM\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo` → `DisabledByGroupPolicy` = 1 |
| 4 | Sistema → Directivas del sistema operativo | Habilita la fuente de actividades | **Deshabilitada** | `HKLM\SOFTWARE\Policies\Microsoft\Windows\System` → `EnableActivityFeed` = 0 |
| 5 | (misma carpeta) | Permitir la publicación de las actividades del usuario | **Deshabilitada** | misma clave → `PublishUserActivities` = 0 |
| 6 | (misma carpeta) | Permitir la carga de actividades del usuario | **Deshabilitada** | misma clave → `UploadUserActivities` = 0 |
| 7 | Componentes de Windows → Windows AI | Permitir que se habiliten los Recuerdos | **Deshabilitada** (quita Recall, que en español se llama "Recuerdos"; pide reiniciar) | `HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI` → `AllowRecallEnablement` = 0 |
| 8 | (misma carpeta) | Desactivar el almacenamiento de instantáneas para su uso con Recuerdos | **Habilitada** | misma clave → `DisableAIDataAnalysis` = 1 |
| 9 | (misma carpeta) | Deshabilitar Click to Do | **Habilitada** | misma clave → `DisableClickToDo` = 1 |
| 10 | Componentes de Windows → Paint | Deshabilitar Cocreador | **Habilitada** | `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint` → `DisableCocreator` = 1 |
| 11 | (misma carpeta) | Deshabilitar relleno generativo | **Habilitada** | misma clave → `DisableGenerativeFill` = 1 |
| 12 | (misma carpeta) | Deshabilitar Generador de imágenes | **Habilitada** | misma clave → `DisableImageCreator` = 1 |
| 13 | Componentes de Windows → Widgets | Permitir widgets | **Deshabilitada** | `HKLM\SOFTWARE\Policies\Microsoft\Dsh` → `AllowNewsAndInterests` = 0 |

**Configuración de usuario → Plantillas administrativas**

| # | Carpeta | Directiva (nombre exacto en gpedit 26H2) | Ponla en | Valor que debe aparecer en el registro |
| --- | --- | --- | --- | --- |
| 14 | Componentes de Windows → Contenido de la nube | No usar los datos de diagnóstico para las experiencias personalizadas | **Habilitada** | `HKCU\SOFTWARE\Policies\Microsoft\Windows\CloudContent` → `DisableTailoredExperiencesWithDiagnosticData` = 1 |
| 15 | Componentes de Windows → Explorador de archivos | Desactivar la visualización de las entradas de búsqueda recientes en el cuadro de búsqueda del Explorador de archivos | **Habilitada** (quita Bing de Inicio y las búsquedas recientes del Explorador) | `HKCU\SOFTWARE\Policies\Microsoft\Windows\Explorer` → `DisableSearchBoxSuggestions` = 1 |
| 16 | Componentes de Windows → Windows AI | Desactivar el almacenamiento de instantáneas para su uso con Recuerdos | **Habilitada** | `HKCU\SOFTWARE\Policies\Microsoft\Windows\WindowsAI` → `DisableAIDataAnalysis` = 1 |
| 17 | (misma carpeta) | Deshabilitar Click to Do | **Habilitada** | misma clave → `DisableClickToDo` = 1 |

**Cuidado con la doble negación.** Las directivas que empiezan con "Permitir" o "Habilita" se ponen en **Deshabilitada**. Las que empiezan con "Desactivar", "Deshabilitar" o "No" se ponen en **Habilitada**. Si las inviertes, activas justo lo que querías quitar.

**No uses** "Desactivar experiencias del consumidor de Microsoft" (Contenido de la nube) ni "Desactivar Windows Copilot": la primera solo funciona en Enterprise y Education, y Microsoft marca la segunda como obsoleta y sin efecto en la app nueva de Copilot.

**Comprueba que se aplicó:**

1. Cierra gpedit. Los cambios se guardan al presionar Aceptar.
2. Abre una terminal o **Símbolo del sistema** como administrador y ejecuta `gpupdate /force`.
3. Presiona **Windows + R**, escribe `regedit` y presiona Enter.
4. Pega la ruta de la última columna en la barra de dirección de arriba. Cambia `HKLM` por `HKEY_LOCAL_MACHINE` y `HKCU` por `HKEY_CURRENT_USER`. Presiona Enter.
5. Confirma que el valor existe con el número indicado (columna "Datos", por ejemplo `0x00000001 (1)`). Si no aparece, vuelve a abrir la directiva y revisa que diga Habilitada o Deshabilitada, y no "No configurada".

## Paso 3 (opcional): lo mismo con un archivo .reg

**Sáltate este paso si ya configuraste las directivas 9 a 12 y 17 en gpedit.** Es solo una alternativa: escribe en el registro los mismos valores de Paint y Click to Do con el Editor del Registro (`regedit`), que viene con Windows.

1. Abre el **Bloc de notas**.
2. Pega exactamente este texto. La primera línea es obligatoria y debe quedar tal cual:

```
Windows Registry Editor Version 5.00

[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint]
"DisableCocreator"=dword:00000001
"DisableGenerativeFill"=dword:00000001
"DisableImageCreator"=dword:00000001

[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WindowsAI]
"DisableClickToDo"=dword:00000001

[HKEY_CURRENT_USER\Software\Policies\Microsoft\Windows\WindowsAI]
"DisableClickToDo"=dword:00000001
```

3. Elige **Archivo → Guardar como**.
4. En **Tipo**, elige **Todos los archivos (\*.\*)**.
5. En **Codificación**, deja **UTF-8**. No elijas "UTF-8 con BOM". Como el texto no tiene acentos, el Editor del Registro lo lee bien.
6. Nombre: `IA-Paint-ClickToDo.reg`. Guárdalo en Documentos.
7. Haz doble clic en el archivo. Acepta el aviso de Control de cuentas de usuario y luego presiona **Sí** en el aviso del Editor del Registro.
8. Debe aparecer: "Las claves y los valores contenidos en … se agregaron correctamente al Registro". Presiona **Aceptar**.

**Comprueba:** en `regedit`, abre `HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint` y confirma los tres valores en 1.

## Paso 4: desinstalar apps desde Configuración

Desinstala desde Configuración las apps que no usas. Esto las quita de tu usuario.

1. Abre **Configuración** (**Windows + I**) → **Aplicaciones** → **Aplicaciones instaladas**.
2. Escribe el nombre de la app en el cuadro de búsqueda de esa página.
3. Presiona **⋯** a la derecha de la app → **Desinstalar** → **Desinstalar**.
4. Repite con cada app de la tabla.

| App | Qué hacer |
| --- | --- |
| Copilot | Desinstalar |
| Microsoft 365 Copilot | Desinstalar |
| Noticias (Microsoft News) | Desinstalar |
| El tiempo (MSN Weather) | Desinstalar |
| Microsoft Solitaire Collection | Desinstalar |
| Power Automate | Desinstalar |
| Centro de opiniones (Feedback Hub) | Desinstalar |
| Microsoft Clipchamp | Desinstalar |
| Outlook (nuevo) | Opcional: solo si no usas correo de Microsoft |
| Microsoft Teams | Opcional: no la quites si tu escuela usa Teams |
| Microsoft To Do | Opcional |

Si alguna app no aparece, ya no está instalada. Sigue con la siguiente.

Si tu teclado tiene tecla Copilot, después de desinstalar Copilot ve a **Configuración → Bluetooth y dispositivos → Teclado**. Desde la actualización de septiembre de 2026 (KB5124010) puedes hacer que funcione como **Ctrl derecho** o como tecla de menú contextual. En versiones anteriores, la opción está en **Personalización → Entrada de texto**.

## Paso 5: servicio DiagTrack (opcional)

Apagar este servicio detiene el envío de los datos de diagnóstico que quedan en el nivel "Requerido". Windows Update sigue funcionando, pero Microsoft deja de recibir reportes cuando falla una actualización. Hazlo solo si quieres el mínimo envío posible.

1. Presiona **Windows + R**, escribe `services.msc` y presiona Enter.
2. Busca **Experiencias del usuario y telemetría asociadas** y haz doble clic.
3. Confirma que arriba diga **Nombre de servicio: DiagTrack**. Si dice otra cosa, cierra sin cambiar nada: es otro servicio.
4. Anota el **Tipo de inicio** actual (normalmente Automático). Lo necesitas para revertir.
5. Presiona **Detener**.
6. En **Tipo de inicio**, elige **Deshabilitado**.
7. Presiona **Aceptar**.

## Paso 5b: servicio WSAIFabricSvc a Manual

WSAIFabricSvc (Windows AI Fabric Service) da soporte a las funciones de IA locales; Recall, Click to Do y Subtítulos en directo dependen de él. En **Manual** deja de iniciar con Windows, pero puede arrancar si una función lo pide. No lo pongas en Deshabilitado: hay reportes de inestabilidad al hacerlo.

1. Presiona **Windows + R**, escribe `services.msc` y presiona Enter.
2. Busca el servicio de IA de Windows (en inglés, **Windows AI Fabric Service**) y haz doble clic.
3. Confirma que arriba diga **Nombre de servicio: WSAIFabricSvc**. Si dice otra cosa, cierra sin cambiar nada.
4. Anota el **Tipo de inicio** actual (por ejemplo, Automático o Automático (inicio retrasado)). Lo necesitas para revertir.
5. En **Tipo de inicio**, elige **Manual**.
6. Presiona **Aceptar**. No hace falta detenerlo: después del siguiente reinicio ya no arranca solo.

Si al presionar Aceptar aparece "Acceso denegado", Windows protege ese servicio en tu versión: déjalo como está.

## Paso 6: ajustes manuales en Configuración

Estos ajustes son de tu cuenta y no tienen una directiva equivalente en Pro. Abre Configuración con **Windows + I**. Los nombres pueden variar un poco según la actualización.

- [ ] **Privacidad y seguridad → General**: apaga los cuatro interruptores. El del ID de publicidad ya aparecerá bloqueado por la directiva 3.
- [ ] **Privacidad y seguridad → Diagnóstico y comentarios**: "Enviar datos de diagnóstico opcionales" ya aparece apagado y bloqueado por la directiva 1, y eso es lo esperado. Apaga la mejora de la escritura a mano y con teclado, y las experiencias personalizadas. En "Frecuencia de comentarios" elige **Nunca**. En "Eliminar datos de diagnóstico" presiona **Eliminar**.
- [ ] **Privacidad y seguridad → Permisos de búsqueda**: apaga la búsqueda de contenido en la nube y el historial de búsqueda en este dispositivo.
- [ ] **Privacidad y seguridad → Historial de actividad**: presiona **Borrar historial**.
- [ ] **Personalización → Inicio**: apaga las recomendaciones de sugerencias y apps nuevas, y las notificaciones de cuenta.
- [ ] **Personalización → Pantalla de bloqueo**: apaga "Obtener datos curiosos, sugerencias, trucos y mucho más".
- [ ] **Sistema → Notificaciones → Configuración adicional**: desmarca las tres casillas.

## Paso 7: reiniciar y comprobar

Reinicia y confirma con tus propios ojos que cada cambio se aplicó y que Windows Update sigue funcionando.

1. Reinicia el equipo. Quitar Recall exige reiniciar.
2. **Windows Update:** en **Configuración → Windows Update**, presiona **Buscar actualizaciones**. Debe buscar y, si hay algo, descargarlo sin errores. Esta es la comprobación más importante.
3. **Servicios de Windows Update:** en `services.msc`, revisa que ninguno de estos diga **Deshabilitado** en "Tipo de inicio": Windows Update, Servicio de transferencia inteligente en segundo plano (BITS), Servicio de orquestador de actualizaciones, Servicio Medic de Windows Update, Servicios de cifrado, Optimización de distribución e Instalador de módulos de Windows. Si un nombre no coincide, abre el servicio y revisa el "Nombre de servicio": wuauserv, BITS, UsoSvc, WaaSMedicSvc, CryptSvc, DoSvc y TrustedInstaller. Esta guía no los toca. La revisión confirma que nada más los cambió.
4. **Directivas:** en gpedit, cada una de las 17 debe decir Habilitada o Deshabilitada (columna Estado), no "No configurada". En `regedit`, revisa algunos valores de la última columna del paso 2.
5. **A simple vista:**
    - **Windows + W** no abre el panel de Widgets.
    - Al buscar en Inicio solo salen resultados locales, sin "Buscar en la web".
    - Copilot ya no está en la lista de apps.
    - **Microsoft Store** abre y descarga apps con normalidad.

Repite este paso después de cada actualización anual de Windows (por ejemplo, 26H2 → 27H2). Las directivas se conservan, pero algunas apps pueden volver a instalarse.

## Lo que no debes tocar

Esto es lo que rompe Windows Update, la Tienda o los juegos en muchas guías de limpieza. Esta guía no toca nada de la lista.

| No toques | Por qué |
| --- | --- |
| Servicios de Windows Update (wuauserv, BITS, UsoSvc, WaaSMedicSvc, CryptSvc, DoSvc, TrustedInstaller) | Son los que descargan, verifican e instalan las actualizaciones. |
| Servicio Ayudante para el inicio de sesión de cuenta Microsoft (`wlidsvc`) | Microsoft documenta que, si lo deshabilitas, Windows Update deja de ofrecer las actualizaciones anuales. |
| Archivo `hosts` y bloqueos de dominios de Microsoft en el firewall | Cortan Windows Update, la activación, la Tienda y Defender. |
| Microsoft Defender y Seguridad de Windows | Es tu antivirus. Microsoft no recomienda desactivarlo. |
| App **Obtener ayuda** | Desde 2024, los solucionadores de problemas de Windows se abren dentro de ella, incluido el de BITS. |
| Microsoft Store, Instalador de aplicaciones, Fotos y las extensiones de video e imagen (HEVC, HEIF, VP9, AV1, WebP, RAW) | Sin ellas no puedes instalar ni actualizar apps, o no se ven ciertos videos y fotos. |
| Microsoft Edge y WebView2 Runtime | Teams, el nuevo Outlook y otras apps usan WebView2. En México, Edge no se puede desinstalar oficialmente. |
| Xbox, Servicios de juego y Xbox Identity Provider | Los juegos de PC Game Pass y de Microsoft Store los necesitan. |
| MyASUS y las demás utilidades de ASUS | Desde ahí se actualizan la BIOS y los controladores del modelo. |

## Cómo revertir

Cada cambio se deshace por el mismo camino por el que lo aplicaste. Si quieres regresar todo de una vez, usa el punto de restauración.

- **Directivas (paso 2):** abre cada directiva en gpedit, elige **No configurada** y presiona **Aceptar**. El valor desaparece del registro.
- **Archivo .reg (paso 3):** crea otro archivo, `Revertir-IA-Paint-ClickToDo.reg`, con este texto. El signo `-` después del `=` borra el valor:

```
Windows Registry Editor Version 5.00

[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Paint]
"DisableCocreator"=-
"DisableGenerativeFill"=-
"DisableImageCreator"=-

[HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\Windows\WindowsAI]
"DisableClickToDo"=-

[HKEY_CURRENT_USER\Software\Policies\Microsoft\Windows\WindowsAI]
"DisableClickToDo"=-
```

- **Apps (paso 4):** reinstálalas desde **Microsoft Store**, buscándolas por nombre.
- **WSAIFabricSvc (paso 5b):** en `services.msc`, regresa el "Tipo de inicio" al que anotaste y presiona **Aceptar**.
- **DiagTrack (paso 5):** en `services.msc`, regresa el "Tipo de inicio" al que anotaste (normalmente Automático), presiona **Aplicar** y luego **Iniciar**.
- **Recall:** con la directiva 7 en "No configurada", Recall vuelve a estar disponible. Puede tardar en reinstalarse, porque Windows lo descarga como componente.
- **Todo de una vez:** presiona **Windows + R**, escribe `rstrui`, elige el punto "Antes de debloat" y sigue el asistente. Presiona antes **Detectar programas afectados** para ver qué se desinstalaría. Esto regresa el registro y la configuración del sistema, y quita programas, drivers y actualizaciones instalados después del punto. Las apps desinstaladas pueden no volver, así que reinstálalas desde la Tienda si las necesitas. Tus archivos personales no se tocan.

Reinicia después de revertir.

## Fuentes

- [Policy CSP – WindowsAI](https://learn.microsoft.com/en-us/windows/client-management/mdm/policy-csp-windowsai) (Microsoft Learn): Recall, Click to Do, Paint, Copilot.
- [Manage Recall](https://learn.microsoft.com/en-us/windows/client-management/manage-recall) (Microsoft Learn).
- [Policy CSP – NewsAndInterests](https://learn.microsoft.com/en-us/windows/client-management/mdm/policy-csp-newsandinterests) (Microsoft Learn): Widgets.
- [Configure Windows diagnostic data](https://learn.microsoft.com/en-us/windows/privacy/configure-windows-diagnostic-data-in-your-organization) (Microsoft Learn).
- [Manage connections from Windows OS components to Microsoft services](https://learn.microsoft.com/en-us/windows/privacy/manage-connections-from-windows-operating-system-components-to-microsoft-services) (Microsoft Learn).
- [Deprecation of MSDT troubleshooters](https://support.microsoft.com/en-us/windows/deprecation-of-microsoft-support-diagnostic-tool-msdt-and-msdt-troubleshooters-0c5ac9a2-1600-4539-b9d0-069e71f9040a) (Soporte de Microsoft).
- [Understand updates to the Copilot key](https://support.microsoft.com/en-us/accessibility/windows/copilot/understand-updates-to-the-copilot-key-on-windows-devices) (Soporte de Microsoft).
- [System Restore](https://support.microsoft.com/ro-RO/Windows/Experience/backup-recovery/system-restore) (Soporte de Microsoft).
- Plantillas ADMX/ADML en español de Windows 11 Pro 26H2 (compilación 26300.10075), revisadas el 3 de diciembre de 2026: nombres exactos de las directivas.
