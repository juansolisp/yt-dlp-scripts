# yt-dlp-scripts en Windows (PowerShell y CMD)

Variante para Windows de `yt-dlp.sh` / `yt-dlp.zsh`. Tiene los **mismos 8 comandos**, las **mismas variables `YTDLP_*`** y las mismas etiquetas ID3 y nombres de archivo `Artist - Title` para Mixxx, Serato y rekordbox. Funciona en:

- **PowerShell 7+** (`pwsh`) y **Windows PowerShell 5.1** (el que viene con Windows)
- **CMD** (`cmd.exe`), mediante los wrappers `bin\*.cmd`

No necesita `jq`: `dlmix` lee los capítulos con `ConvertFrom-Json`.

| Archivo | Para qué sirve |
|---|---|
| `yt-dlp.ps1` | Las 8 funciones. Se carga desde tu `$PROFILE` de PowerShell |
| `bin\dlsong.cmd` … `bin\dlmix.cmd` | Comandos para CMD (llaman a `yt-dlp.ps1` por debajo) |
| `bin\yt-dlp-run.ps1` | El lanzador que usan los `.cmd` |
| `install.ps1` | Instala las dependencias y configura el perfil y el PATH |

---

## 1. Instalación rápida (recomendada)

Abre **PowerShell normal** (sin administrador):

```powershell
# 1. Clonar el repo (o descargar el ZIP y extraerlo)
git clone <url-del-repo> "$HOME\projects\yt-dlp-scripts"
cd "$HOME\projects\yt-dlp-scripts"

# 2. Ejecutar el instalador
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

¿Estás en **CMD** (el prompt es `C:\...>` sin `PS` delante)? Ahí `$HOME` no existe. Usa `%USERPROFILE%`:

```bat
cd /d "%USERPROFILE%\projects\yt-dlp-scripts"
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

El instalador hace lo siguiente (puedes ejecutarlo varias veces sin problema):

1. Instala con `winget` lo que falte:
   - `yt-dlp.yt-dlp`: el descargador
   - `Gyan.FFmpeg`: conversión a MP3/FLAC, carátula y etiquetas
   - `DenoLand.Deno`: el runtime de JavaScript que yt-dlp necesita hoy para YouTube
2. Si Windows bloquea los scripts, pone la política de ejecución `RemoteSigned` para tu usuario.
3. Agrega `. "<repo>\yt-dlp.ps1"` a tus perfiles de PowerShell 7 y de PowerShell 5.1.
4. Agrega `<repo>\bin` a tu PATH de usuario para que los comandos funcionen en CMD.

**Cierra y vuelve a abrir la terminal** y prueba:

```powershell
dlsong "https://www.youtube.com/watch?v=XXXXXXXXXXX"
```

Opciones del instalador:

```powershell
.\install.ps1 -SkipDeps      # no instala nada, solo configura el perfil y el PATH
.\install.ps1 -SkipPath      # no toca el PATH (solo PowerShell, sin CMD)
.\install.ps1 -SkipProfile   # no toca el $PROFILE (solo CMD)
.\install.ps1 -Uninstall     # quita la línea del perfil y la entrada del PATH
```

---

## 2. Instalación manual (paso a paso)

Úsala si prefieres no ejecutar el instalador, o si no tienes `winget`.

### 2.1 Dependencias

**Con winget** (viene incluido en Windows 10/11 como "App Installer"):

```powershell
winget install --id yt-dlp.yt-dlp -e
winget install --id Gyan.FFmpeg -e
winget install --id DenoLand.Deno -e
```

**Con Scoop:**

```powershell
scoop install yt-dlp ffmpeg deno
```

**Con Chocolatey** (en una terminal de administrador):

```powershell
choco install yt-dlp ffmpeg deno
```

**Con pip** (si ya usas Python):

```powershell
pip install -U "yt-dlp[default]"
winget install --id Gyan.FFmpeg -e   # ffmpeg igual hace falta aparte
```

> Con pip, instala `yt-dlp[default]` y no solo `yt-dlp`: así se instala también `mutagen`, que hace falta para incrustar la carátula en FLAC.

Cierra y abre la terminal, y verifica:

```powershell
yt-dlp --version
ffmpeg -version
deno --version
```

### 2.2 Permitir scripts en PowerShell

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

Si descargaste el repo como ZIP, desbloquea los archivos:

```powershell
Get-ChildItem "$HOME\projects\yt-dlp-scripts" -Recurse -Include *.ps1,*.cmd | Unblock-File
```

### 2.3 Cargar las funciones en PowerShell

```powershell
# Crea el perfil si no existe y ábrelo
if (-not (Test-Path $PROFILE)) { New-Item -ItemType File -Force $PROFILE }
notepad $PROFILE
```

Agrega esta línea, ajustando la ruta, guarda y abre una terminal nueva:

```powershell
. "$HOME\projects\yt-dlp-scripts\yt-dlp.ps1"
```

> `$PROFILE` es distinto para PowerShell 7 (`Documents\PowerShell\…`) y para PowerShell 5.1 (`Documents\WindowsPowerShell\…`). Si usas los dos, agrega la línea en cada uno.

### 2.4 Habilitar los comandos en CMD

Agrega la carpeta `bin` a tu PATH de usuario:

```powershell
$bin = "$HOME\projects\yt-dlp-scripts\bin"
$p = [Environment]::GetEnvironmentVariable('Path', 'User')
[Environment]::SetEnvironmentVariable('Path', "$p;$bin", 'User')
```

O en la interfaz: **Inicio → "Editar las variables de entorno de esta cuenta" → Path → Editar → Nuevo**.

Abre un CMD nuevo y prueba `dlsong "https://..."`.

---

## 3. Uso

Los comandos y argumentos son los mismos que en Linux/macOS. Consulta el [README](README.md) para ver qué hace cada uno. Ayuda desde PowerShell:

```powershell
Get-Help dlmix
Get-Command dl*
```

### PowerShell

```powershell
dlsong     "https://www.youtube.com/watch?v=XXXXXXXXXXX"
dlsong     "https://www.youtube.com/watch?v=XXXXXXXXXXX" D:\Music\Inbox
dlflac     "https://www.youtube.com/watch?v=XXXXXXXXXXX"
dlvideo    "https://www.youtube.com/watch?v=XXXXXXXXXXX"
dlplaylist "https://www.youtube.com/playlist?list=PLxxxxxxxx"
dlalbum    "https://www.youtube.com/playlist?list=PLxxxxxxxx" "Bicep - Isles"
dlchannel  "https://www.youtube.com/@ArtistName"
dlsearch   "Bicep Glue"
dlmix      "https://www.youtube.com/watch?v=XXXXXXXXXXX"
```

### CMD

Es exactamente igual:

```bat
dlsong "https://www.youtube.com/watch?v=XXXXXXXXXXX"
dlalbum "https://www.youtube.com/playlist?list=PLxxxxxxxx" "Bicep - Isles"
```

> **Pon siempre las URLs entre comillas.** En CMD, `&` separa comandos y en PowerShell también es un carácter especial, así que una URL como `...watch?v=abc&list=xyz` se rompe si no lleva comillas.

### Variables de entorno: equivalencias

En bash se escribe `YTDLP_GENRE=House dlsong URL`. En Windows no existe esa sintaxis "en línea", así que la variable se define antes:

| Qué quieres | PowerShell | CMD |
|---|---|---|
| Solo para un comando | `$env:YTDLP_GENRE='House'; dlsong "URL"; Remove-Item env:YTDLP_GENRE` | `set YTDLP_GENRE=House& dlsong "URL"& set YTDLP_GENRE=` |
| Para toda la sesión/ventana | `$env:YTDLP_GENRE = 'House'` | `set YTDLP_GENRE=House` |
| Quitarla | `Remove-Item env:YTDLP_GENRE` | `set YTDLP_GENRE=` |
| Permanente (ventanas nuevas) | `setx YTDLP_GENRE House` | `setx YTDLP_GENRE House` |

> En CMD, `set VAR=valor` toma literalmente todo lo que va después del `=`, incluidos espacios y comillas. Escribe `set YTDLP_GENRE=Deep House`, sin comillas. En el one-liner no dejes espacio antes del `&`, porque si no el espacio queda dentro del valor.
>
> **En archivos `.bat`/`.cmd` propios** usa `call dlsong ...`. Si no pones `call`, tu script termina después del primer comando.

Ejemplos:

```powershell
# PowerShell
$env:YTDLP_SQUARE_THUMB = '1'          # carátula cuadrada para rekordbox/Serato
$env:YTDLP_ARCHIVE = '1'               # descargas reanudables
dlplaylist "https://www.youtube.com/playlist?list=PLxxxxxxxx"

$env:YTDLP_VIDEO_FORMAT = 'bestvideo[height<=1080]+bestaudio/best'
dlvideo "https://..."
```

```bat
:: CMD
set YTDLP_ALBUM_ARTIST=Bicep
dlalbum "https://..." "Bicep - Isles"
```

Todas las variables del README funcionan igual. Estas dos solo existen en la versión de Windows:

| Variable | Descripción |
|---|---|
| `YTDLP_OUTDIR` | Carpeta de salida por defecto. Útil si tu carpeta Música está en OneDrive y no quieres sincronizar GBs de audio. Ejemplo: `setx YTDLP_OUTDIR D:\Music` |
| `YTDLP_COOKIES_FILE` | Ruta a un `cookies.txt` (formato Netscape). Es la alternativa más confiable a `YTDLP_COOKIES_BROWSER` en Windows (ver abajo) |

### Spotify → YouTube → MP3 (paso 3 del tutorial del README)

En lugar de `mv`, usa:

```powershell
Move-Item "$([Environment]::GetFolderPath('MyMusic'))\Artist - Title.mp3" `
          "$([Environment]::GetFolderPath('MyMusic'))\My Spotify Playlist\07 - Artist - Title.mp3"
```

---

## 4. Dónde quedan los archivos

| Qué | Ruta en Windows |
|---|---|
| Descargas (por defecto) | Tu carpeta **Música**: `[Environment]::GetFolderPath('MyMusic')`, normalmente `C:\Users\<tú>\Music` o `C:\Users\<tú>\OneDrive\Music` |
| Archivos de archive | `%LOCALAPPDATA%\yt-dlp\archives\<nombre>.txt` |
| Perfil de PowerShell 7 | `Documents\PowerShell\Microsoft.PowerShell_profile.ps1` |
| Perfil de PowerShell 5.1 | `Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1` |

Para ver tus archives: `explorer "$env:LOCALAPPDATA\yt-dlp\archives"`

---

## 5. Diferencias con la versión sh/zsh

Desde la corrección de los scripts `.sh`/`.zsh` (ver la nota al final), las dos versiones se comportan igual: mismas etiquetas, mismos nombres de archivo y las mismas variables `YTDLP_*`. Lo que cambia es propio de cada sistema:

- **Archives** en `%LOCALAPPDATA%\yt-dlp\archives` en vez de `~/.local/share/yt-dlp/archives`.
- **`dlmix` no necesita `jq`.** PowerShell lee el `.info.json` por sí mismo; en Linux/macOS `jq` es opcional y solo hace falta para usar los capítulos de YouTube.
- **El `.cue` se guarda en UTF-8 con BOM** para que foobar2000 en Windows lea bien los acentos. En Linux/macOS se guarda en UTF-8 sin BOM.
- **Autocompletado:** no hay `compdef` de zsh, pero PowerShell autocompleta rutas en el argumento `outdir` con **Tab**.
- **CMD:** los comandos también funcionan desde CMD gracias a los `.cmd` de `bin\`.

---

## 6. Solución de problemas

**"la ejecución de scripts está deshabilitada en este sistema"**
Ejecuta `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`. Si el repo vino en un ZIP, ejecuta también `Unblock-File` (sección 2.2).

**`dlsong : El término 'dlsong' no se reconoce…`**
- En PowerShell: el perfil no carga `yt-dlp.ps1`. Revisa con `notepad $PROFILE` que la línea y la ruta sean correctas, y abre una terminal nueva.
- En CMD: `bin` no está en el PATH, o abriste el CMD antes de agregarlo.

**`yt-dlp.exe was not found on PATH` / `ffmpeg not found`**
Cierra y abre la terminal: winget actualiza el PATH, pero solo para las ventanas nuevas. Verifica con `Get-Command yt-dlp, ffmpeg`.

**Aviso sobre "JavaScript runtime" / faltan formatos de YouTube / "Sign in to confirm you're not a bot"**
- Instala Deno: `winget install DenoLand.Deno`
- Actualiza yt-dlp: `winget upgrade yt-dlp.yt-dlp`, o `yt-dlp -U` si lo instalaste con el `.exe` oficial
- Si el problema sigue, usa cookies (abajo).

**Las cookies de Chrome/Edge no funcionan (`Failed to decrypt with DPAPI` o similar)**
Desde 2024, Chrome y Edge cifran las cookies con "app-bound encryption", y yt-dlp a menudo no puede leerlas en Windows. Tienes dos opciones:
- Usa **Firefox**: `$env:YTDLP_COOKIES_BROWSER = 'firefox'`
- Exporta un `cookies.txt` con una extensión de navegador que exporte en formato Netscape y usa `$env:YTDLP_COOKIES_FILE = 'C:\ruta\cookies.txt'`. Trátalo como una contraseña: da acceso a tu cuenta.

En ambos casos, cierra el navegador antes de descargar si yt-dlp dice que la base de cookies está bloqueada.

**Caracteres raros (`Ã©`, `?`) en la consola**
Los wrappers de CMD ya cambian la salida a UTF-8. En PowerShell 5.1 puedes agregar esto al perfil: `[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)`. Los archivos y las etiquetas se guardan bien de todas formas.

**Rutas muy largas / el archivo no se crea**
Windows limita las rutas a 260 caracteres. Usa una carpeta de salida corta (`D:\Music`) o activa las rutas largas (como administrador):

```powershell
New-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name LongPathsEnabled -Value 1 -PropertyType DWORD -Force
```

**OneDrive sincroniza toda la música**
Define `setx YTDLP_OUTDIR D:\Music`, o cualquier carpeta fuera de OneDrive.

---

## 7. Actualizar y desinstalar

```powershell
# Actualizar herramientas
winget upgrade yt-dlp.yt-dlp
winget upgrade Gyan.FFmpeg
winget upgrade DenoLand.Deno

# Actualizar los scripts
cd "$HOME\projects\yt-dlp-scripts"; git pull

# Desinstalar
.\install.ps1 -Uninstall
winget uninstall yt-dlp.yt-dlp; winget uninstall Gyan.FFmpeg; winget uninstall DenoLand.Deno
```

---

## Nota: bugs corregidos en `yt-dlp.sh` / `yt-dlp.zsh`

Estos bugs se encontraron al portar los scripts a Windows. Ya están corregidos también en `yt-dlp.sh`, y `yt-dlp.zsh` ahora carga ese mismo código, así que no pueden volver a aparecer en uno solo de los dos:

1. **Las variables de entorno se ignoraban.** Las funciones guardaban los argumentos en `_cookies`, `_genre_args`, etc., pero luego pasaban `$cookies`, `$genre_args`, que estaban vacías. `YTDLP_COOKIES_BROWSER`, `YTDLP_GENRE`, `YTDLP_SQUARE_THUMB`, `YTDLP_ARCHIVE` (en dlplaylist/dlalbum), `YTDLP_ALBUM_ARTIST` y `YTDLP_DATE_AFTER` no tenían efecto.
2. **`--parse-metadata "genre:House"` y `"album:Nombre"` no escribían ese valor.** yt-dlp lo interpreta como "toma el campo `genre` y aplícale la regex `House`". Ahora se usa `--parse-metadata` + `--replace-in-metadata`, que acepta cualquier texto.
3. **`--metadata-from-title` reescribía `title`** antes de calcular el nombre del archivo, así que el archivo quedaba como `Title.mp3` y no como `Artist - Title.mp3`. Ahora se usan campos `meta_*`.
4. **`YTDLP_SQUARE_THUMB` aplicaba `-vf` en EmbedThumbnail**, que para MP3 copia streams (`-c copy`), así que el filtro no se podía aplicar. Ahora el recorte se hace al convertir la miniatura.
5. **`dlmix` elegía el `.info.json` con `ls | tail -1`**, que es el último en orden alfabético y no necesariamente el recién descargado. Ahora usa `--print-to-file`.

De paso, la versión sh también ganó lo que ya tenía la de Windows:
- `--no-playlist` en `dlsong`/`dlflac`/`dlvideo`, para que un enlace `watch?v=…&list=…` no descargue la lista entera;
- cue con frames reales, `PERFORMER` y `WAVE` para FLAC;
- `YTDLP_COOKIES_FILE`;
- un archive compartido para `…/@Artist` y `…/@Artist/videos`;
- los comandos devuelven el código de salida de yt-dlp.
