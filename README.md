# Limpieza de Windows 11 Pro: contenido de esta carpeta

Versión del 8 de diciembre de 2026. Probado en Windows 11 Pro 26H2 (compilación 26300.10075).

| Archivo | Qué es |
| --- | --- |
| `Guia-limpieza-Windows11-Pro-con-PowerShell.docx` / `.md` | Guía paso a paso usando los tres scripts. |
| `Guia-limpieza-Windows11-Pro-sin-PowerShell.docx` / `.md` | La misma limpieza hecha a mano con gpedit, regedit, Configuración y Servicios. |
| `Scripts\01-Aplicar.ps1` | Aplica las políticas, quita Recall y las apps, pone WSAIFabricSvc en Manual y opcionalmente apaga DiagTrack. Crea respaldo en `C:\DebloatRespaldo`. |
| `Scripts\02-Verificar.ps1` | Solo revisa. No cambia nada. |
| `Scripts\03-Revertir.ps1` | Deshace lo que hizo `01-Aplicar.ps1` usando el respaldo. |
| `Scripts\04-Monitorear-IA.ps1` | Solo lee. Registra cada minuto la memoria de WorkloadsSessionHost (IA de Windows), la RAM libre y WSAIFabricSvc en un CSV, avisa si algo se sale de lo normal y da un resumen al terminar. |

## Huellas SHA256 de los scripts

Para comprobarlas, abre una terminal en la carpeta `Scripts` y ejecuta:

```powershell
Get-FileHash *.ps1 -Algorithm SHA256 | Format-Table Hash, Path -AutoSize
```

| Archivo | SHA256 |
| --- | --- |
| 01-Aplicar.ps1 | EFB094AC8F698DA3C5DD90DC302614637ECE8FF2B1F8693E6412E50A6E923456 |
| 02-Verificar.ps1 | 062D43BB972C168519BE0B4B5812E28A8BF452FA077ADBD09956AFC1BD647FF4 |
| 03-Revertir.ps1 | 540E628942C23F294AD0F32F1013E02EAF5C19CB586150BEA9843FD90820B293 |
| 04-Monitorear-IA.ps1 | 575590E5D159278B424F6B1987C9E918ADA71D23A56F5C8C8C6AF8CC7F62C528 |

## Uso rápido

En **Terminal (Administrador)** con Windows PowerShell 5.1, dentro de la carpeta `Scripts`:

```powershell
Get-ChildItem *.ps1 | Unblock-File
powershell.exe -ExecutionPolicy Bypass -File .\02-Verificar.ps1
powershell.exe -ExecutionPolicy Bypass -File .\01-Aplicar.ps1
```

Reinicia y vuelve a ejecutar `02-Verificar.ps1`. Debe terminar con "Todo correcto." Los detalles están en las guías.
