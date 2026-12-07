# Limpieza de Windows 11 Pro: contenido de esta carpeta

Versión del 3 de diciembre de 2026. Probado en Windows 11 Pro 26H2 (compilación 26300.10075).

| Archivo | Qué es |
| --- | --- |
| `Guia-limpieza-Windows11-Pro-con-PowerShell.docx` / `.md` | Guía paso a paso usando los tres scripts. |
| `Guia-limpieza-Windows11-Pro-sin-PowerShell.docx` / `.md` | La misma limpieza hecha a mano con gpedit, regedit, Configuración y Servicios. |
| `Scripts\01-Aplicar.ps1` | Aplica las políticas, quita Recall y las apps, y opcionalmente DiagTrack. Crea respaldo en `C:\DebloatRespaldo`. |
| `Scripts\02-Verificar.ps1` | Solo revisa. No cambia nada. |
| `Scripts\03-Revertir.ps1` | Deshace lo que hizo `01-Aplicar.ps1` usando el respaldo. |

## Huellas SHA256 de los scripts

Para comprobarlas, abre una terminal en la carpeta `Scripts` y ejecuta:

```powershell
Get-FileHash *.ps1 -Algorithm SHA256 | Format-Table Hash, Path -AutoSize
```

| Archivo | SHA256 |
| --- | --- |
| 01-Aplicar.ps1 | 81877F93E48106DE8DDF25C66BBA064D668CA2B80F6F64BBDA56210CA545302A |
| 02-Verificar.ps1 | F6B739191306E561ACE65E661BE54225707B1A5D9A616D7E8357CB99C71C9AB6 |
| 03-Revertir.ps1 | F9DABC4BFEAD65ECECE9C32A6FA472F747FBF99EBC3D9751BEFD7AD6DD317763 |

## Uso rápido

En **Terminal (Administrador)** con Windows PowerShell 5.1, dentro de la carpeta `Scripts`:

```powershell
Get-ChildItem *.ps1 | Unblock-File
powershell.exe -ExecutionPolicy Bypass -File .\02-Verificar.ps1
powershell.exe -ExecutionPolicy Bypass -File .\01-Aplicar.ps1
```

Reinicia y vuelve a ejecutar `02-Verificar.ps1`. Debe terminar con "Todo correcto." Los detalles están en las guías.
