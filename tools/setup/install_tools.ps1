#Requires -Version 5.1
<#
.SYNOPSIS
    Richtet die Roblox-Werkzeuge des Projekts ein: Rokit, Rojo, StyLua, Selene.
.DESCRIPTION
    Läuft ohne Administratorrechte und schreibt nur ins Benutzerprofil und in die Projektwurzel.
    Jeder Schritt meldet OK, übersprungen oder Fehler; am Ende steht eine Zusammenfassung.
    Ein zweiter Lauf lädt nichts neu herunter, wenn Rokit schon installiert ist.
    Lädt selbst nur das Rokit-Release von github.com herunter; die übrigen Werkzeuge installiert Rokit.
    "selene generate-roblox-std" lädt zusätzlich die aktuelle Roblox-API-Beschreibung aus dem Internet.
.PARAMETER WithPython
    Zusätzlich .venv mit dem neuesten installierten Python ab 3.11 anlegen (falls es fehlt)
    und tools/requirements.txt installieren. Gesucht wird über "py -0p", Rückfall "python" im PATH.
.PARAMETER PythonVersion
    Optional, nur mit -WithPython: bevorzugte Python-Version, z. B. 3.13 (statt der neuesten).
.EXAMPLE
    .\tools\setup\install_tools.ps1
    .\tools\setup\install_tools.ps1 -WithPython
    .\tools\setup\install_tools.ps1 -WithPython -PythonVersion 3.13
#>
param(
    [switch]$WithPython,
    [string]$PythonVersion = ''
)

$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'

$ProjectRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$RokitBin    = Join-Path $env:USERPROFILE '.rokit\bin'
$RokitApi    = 'https://api.github.com/repos/rojo-rbx/rokit/releases/latest'
$RokitPrefix = 'https://github.com/rojo-rbx/rokit/releases/download/'
$UserAgent   = 'roblox-tools-setup'
$StartHint   = 'Start fehlgeschlagen. Falls die Windows-Anwendungssteuerung das Programm blockiert: Freigabe durch den Menschen klären lassen, nicht umgehen.'
$CheckNames  = @('rokit', 'rojo', 'stylua', 'selene')

$Results = New-Object System.Collections.Generic.List[object]

function Add-Result {
    param([string]$Schritt, [string]$Status, [string]$Detail)
    $Results.Add([pscustomobject]@{ Schritt = $Schritt; Status = $Status; Detail = $Detail })
    $farbe = 'Red'
    if ($Status -eq 'OK') { $farbe = 'Green' }
    if ($Status -eq 'übersprungen' -or $Status -eq 'Warnung') { $farbe = 'Yellow' }
    Write-Host ("[{0}] {1}: {2}" -f $Status, $Schritt, $Detail) -ForegroundColor $farbe
}

function Write-Step {
    param([string]$Titel)
    Write-Host ''
    Write-Host "== $Titel ==" -ForegroundColor Cyan
}

function Resolve-Tool {
    param([string]$Name)
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    return $null
}

function Find-Rokit {
    $pfad = Resolve-Tool 'rokit'
    if ($pfad) { return $pfad }
    $kandidat = Join-Path $RokitBin 'rokit.exe'
    if (Test-Path -LiteralPath $kandidat) { return $kandidat }
    return $null
}

function Add-RokitBinToPath {
    if (-not (Test-Path -LiteralPath $RokitBin)) { return }
    if (($env:Path -split ';') -notcontains $RokitBin) {
        $env:Path = "$RokitBin;$env:Path"
    }
}

# Startet ein Programm mit Konsole (Ausgabe und Rückfragen sichtbar).
# Gibt den Exitcode zurück, $null bei Startfehler (z. B. Anwendungssteuerung).
function Invoke-Native {
    param([string]$Exe, [string[]]$Arguments = @())
    try {
        # Start-Process mit -NoNewWindow: gleiche Konsole, Ausgabe nicht umgeleitet,
        # damit Rückfragen (z. B. Vertrauensabfrage von Rokit) normal erscheinen.
        $quoted = @($Arguments | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } })
        $startArgs = @{ FilePath = $Exe; NoNewWindow = $true; Wait = $true; PassThru = $true; ErrorAction = 'Stop' }
        if ($quoted.Count -gt 0) { $startArgs.ArgumentList = $quoted }
        $proc = Start-Process @startArgs
        return $proc.ExitCode
    } catch {
        return $null
    }
}

function Get-ToolVersion {
    param([string]$Path)
    try {
        $out = & $Path '--version' 2>&1
        if ($LASTEXITCODE -ne 0) {
            if (($out | Out-String) -match 'Anwendungssteuerung|application control|4551') {
                return @{ Ok = $false; Text = "von der Windows-Anwendungssteuerung blockiert. $StartHint" }
            }
            return @{ Ok = $false; Text = "--version beendete mit Exitcode $LASTEXITCODE" }
        }
        return @{ Ok = $true; Text = ([string]($out | Select-Object -First 1)).Trim() }
    } catch {
        return @{ Ok = $false; Text = $StartHint }
    }
}

# Fragt Version eines Python-Interpreters ab. Gibt $null zurück, wenn er nicht startet.
function Get-PythonInfo {
    param([string]$Exe)
    try {
        $out = & $Exe '-c' 'import sys;print(sys.version_info[0],sys.version_info[1],sys.version_info[2],sys.version_info[3])' 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { return $null }
        $zeile = ($out -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -Last 1)
        if ($zeile -match '^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\w+)\s*$') {
            return @{
                Exe     = $Exe
                Version = [version]::new([int]$Matches[1], [int]$Matches[2], [int]$Matches[3])
                Stufe   = $Matches[4]
            }
        }
    } catch { }
    return $null
}

# Sucht installierte Python-Interpreter (py -0p, py -3, python im PATH) und wählt den neuesten ab 3.11.
# Mit $Bevorzugt (z. B. '3.13') wird nur diese Haupt.Neben-Version genommen.
# Rückgabe: @{ Best = <Info oder $null>; Gefunden = <Liste aller lauffähigen Interpreter> }
function Find-Python {
    param([string]$Bevorzugt = '')
    $mindest = [version]'3.11'
    $kandidaten = New-Object System.Collections.Generic.List[string]

    $py = Resolve-Tool 'py'
    if ($py) {
        try {
            $zeilen = (& $py '-0p' 2>&1 | Out-String) -split "`r?`n"
            foreach ($zeile in $zeilen) {
                # Beispiel: " -V:3.15 *        C:\Python315\python.exe"
                if ($zeile -match '^\s*-V:(\S+)\s+(?:\*\s+)?([A-Za-z]:\\.+\.exe)\s*$') {
                    $tag = $Matches[1]
                    $pfad = $Matches[2].Trim()
                    # Free-threaded-Builds (z. B. 3.14t) überspringen
                    if ($tag -match '^(?:[^/]+/)?\d+\.\d+t') { continue }
                    $kandidaten.Add($pfad)
                }
            }
        } catch { }
        if ($kandidaten.Count -eq 0) {
            try {
                $exe = ([string](& $py '-3' '-c' 'import sys;print(sys.executable)' 2>&1 | Select-Object -Last 1)).Trim()
                if ($LASTEXITCODE -eq 0 -and $exe -and (Test-Path -LiteralPath $exe)) { $kandidaten.Add($exe) }
            } catch { }
        }
    }
    foreach ($name in @('python', 'python3')) {
        $pfad = Resolve-Tool $name
        # Store-Platzhalter (WindowsApps) nicht ausführen; echte Installationen findet "py -0p".
        if ($pfad -and $pfad -notmatch '\\WindowsApps\\') { $kandidaten.Add($pfad) }
    }

    $gefunden = @()
    $gesehen = @{}
    foreach ($k in $kandidaten) {
        if ($gesehen.ContainsKey($k.ToLowerInvariant())) { continue }
        $gesehen[$k.ToLowerInvariant()] = $true
        $info = Get-PythonInfo $k
        if ($info) { $gefunden += , $info }
    }

    $passend = @($gefunden | Where-Object { $_.Version -ge $mindest })
    if ($Bevorzugt) {
        $passend = @($passend | Where-Object { ('{0}.{1}' -f $_.Version.Major, $_.Version.Minor) -eq $Bevorzugt })
    }
    $best = $null
    if ($passend.Count -gt 0) { $best = $passend | Sort-Object { $_.Version } -Descending | Select-Object -First 1 }
    return @{ Best = $best; Gefunden = $gefunden }
}

[Net.ServicePointManager]::SecurityProtocol =[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

Write-Host "Projektwurzel: $ProjectRoot"

# ---------------------------------------------------------------- Schritt 1
Write-Step 'Schritt 1: Rokit'
$rokit = Find-Rokit
if ($rokit) {
    Add-Result 'Rokit' 'übersprungen' "bereits vorhanden ($rokit)"
} else {
    $tmpDir = Join-Path $env:TEMP ('rokit-setup-' + [guid]::NewGuid().ToString('N'))
    try {
        $headers = @{ 'User-Agent' = $UserAgent; 'Accept' = 'application/vnd.github+json' }
        $release = Invoke-RestMethod -Uri $RokitApi -Headers $headers -UseBasicParsing -ErrorAction Stop
        # Dateiname z. B. rokit-<version>-windows-x86_64.zip; Reihenfolge der Teile egal.
        $asset = $release.assets | Where-Object {
            $_.name -like '*.zip' -and $_.name -match 'windows' -and $_.name -match 'x86_64|x64'
        } | Select-Object -First 1
        if (-not $asset) { throw "Kein Windows-x86_64-ZIP im Release $($release.tag_name) gefunden." }
        $url = [string]$asset.browser_download_url
        if (-not $url.StartsWith($RokitPrefix)) { throw "Unerwartete Download-URL: $url" }
        Write-Host "Version:      $($release.tag_name)"
        Write-Host "Download-URL: $url"

        New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
        $zipPath = Join-Path $tmpDir 'rokit.zip'
        Invoke-WebRequest -Uri $url -OutFile $zipPath -UseBasicParsing -Headers @{ 'User-Agent' = $UserAgent } -ErrorAction Stop

        $pruefung = 'ohne Prüfsumme, GitHub-API liefert keinen Digest'
        if ([string]$asset.digest -like 'sha256:*') {
            $erwartet = ([string]$asset.digest).Substring(7)
            $tatsaechlich = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash
            if ($tatsaechlich -ne $erwartet) { throw 'SHA256-Prüfsumme stimmt nicht; Download verworfen.' }
            $pruefung = 'SHA256 geprüft'
        }

        $entpackt = Join-Path $tmpDir 'entpackt'
        Expand-Archive -LiteralPath $zipPath -DestinationPath $entpackt -Force
        $exe = Get-ChildItem -LiteralPath $entpackt -Filter 'rokit.exe' -Recurse | Select-Object -First 1
        if (-not $exe) { throw 'rokit.exe ist nicht im ZIP enthalten.' }

        $code = Invoke-Native $exe.FullName @('self-install')
        if ($null -eq $code) { throw $StartHint }
        if ($code -ne 0) { throw "rokit self-install beendete mit Exitcode $code." }

        $rokit = Find-Rokit
        if (-not $rokit) { throw 'Nach self-install ist rokit.exe nicht auffindbar.' }
        Add-Result 'Rokit' 'OK' "Version $($release.tag_name) installiert ($pruefung)"
    } catch {
        Add-Result 'Rokit' 'Fehler' $_.Exception.Message
    } finally {
        if (Test-Path -LiteralPath $tmpDir) {
            Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

# ---------------------------------------------------------------- Schritt 2
Write-Step 'Schritt 2: Rokit-Pfad für diese Sitzung'
if (Test-Path -LiteralPath $RokitBin) {
    Add-RokitBinToPath
    Add-Result 'PATH' 'OK' "$RokitBin für diese Sitzung eingetragen (dauerhaft setzt self-install den Pfad)"
} else {
    Add-Result 'PATH' 'übersprungen' "$RokitBin existiert nicht"
}

# ---------------------------------------------------------------- Schritt 3
Write-Step 'Schritt 3: rokit install (Projektwurzel)'
if (-not $rokit) {
    Add-Result 'rokit install' 'übersprungen' 'Rokit fehlt'
} else {
    Push-Location -LiteralPath $ProjectRoot
    try {
        # Ohne --no-trust-check: die Vertrauensabfrage von Rokit beantwortet der Mensch selbst.
        $code = Invoke-Native $rokit @('install')
        if ($null -eq $code) { Add-Result 'rokit install' 'Fehler' $StartHint }
        elseif ($code -ne 0) { Add-Result 'rokit install' 'Fehler' "Exitcode $code (Vertrauensabfrage abgelehnt oder Fehler)" }
        else { Add-Result 'rokit install' 'OK' 'Werkzeuge aus rokit.toml sind installiert' }
    } finally {
        Pop-Location
    }
}

# ---------------------------------------------------------------- Schritt 4
Write-Step 'Schritt 4: Rojo-Plugin für Studio'
$rojo = Resolve-Tool 'rojo'
$pluginDir = Join-Path $env:LOCALAPPDATA 'Roblox\Plugins'
$studioExe = Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'Roblox\Versions') -Filter 'RobloxStudioBeta.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
# Studio legt den Plugin-Ordner erst beim ersten Plugin an; fehlt er, wird er hier erstellt.
if ($studioExe -and -not (Test-Path -LiteralPath $pluginDir)) {
    New-Item -ItemType Directory -Path $pluginDir -Force | Out-Null
    Write-Host "Plugin-Ordner angelegt: $pluginDir"
}
if (-not $rojo) {
    Add-Result 'rojo plugin install' 'Fehler' 'rojo nicht gefunden (Schritt 3 prüfen)'
} elseif (-not $studioExe) {
    Add-Result 'rojo plugin install' 'Fehler' 'Roblox Studio nicht gefunden: Studio installieren und einmal starten, dann das Skript erneut ausführen'
} else {
    $code = Invoke-Native $rojo @('plugin', 'install')
    if ($null -eq $code) { Add-Result 'rojo plugin install' 'Fehler' $StartHint }
    elseif ($code -ne 0) { Add-Result 'rojo plugin install' 'Fehler' "Exitcode $code" }
    else { Add-Result 'rojo plugin install' 'OK' 'Plugin installiert (in Studio ggf. neu starten)' }
}

# ---------------------------------------------------------------- Schritt 5
Write-Step 'Schritt 5: Selene-Standardbibliothek (roblox.yml)'
$selene = Resolve-Tool 'selene'
$robloxYml = Join-Path $ProjectRoot 'roblox.yml'
if (-not $selene) {
    Add-Result 'selene generate-roblox-std' 'Fehler' 'selene nicht gefunden (Schritt 3 prüfen)'
} elseif (Test-Path -LiteralPath $robloxYml) {
    Add-Result 'selene generate-roblox-std' 'übersprungen' 'roblox.yml ist bereits vorhanden'
} else {
    Push-Location -LiteralPath $ProjectRoot
    try {
        $code = Invoke-Native $selene @('generate-roblox-std')
        if ($null -eq $code) { Add-Result 'selene generate-roblox-std' 'Fehler' $StartHint }
        elseif ($code -ne 0) { Add-Result 'selene generate-roblox-std' 'Fehler' "Exitcode $code" }
        elseif (Test-Path -LiteralPath $robloxYml) { Add-Result 'selene generate-roblox-std' 'OK' 'roblox.yml erzeugt (per .gitignore ausgeschlossen)' }
        else { Add-Result 'selene generate-roblox-std' 'Fehler' 'Befehl lief, aber roblox.yml fehlt' }
    } finally {
        Pop-Location
    }
}

# ---------------------------------------------------------------- Schritt 6
Write-Step 'Schritt 6: Versionen prüfen'
foreach ($name in $CheckNames) {
    if ($name -eq 'rokit') { $path = $rokit } else { $path = Resolve-Tool $name }
    if (-not $path) {
        Add-Result "$name --version" 'Fehler' 'nicht gefunden'
        continue
    }
    $v = Get-ToolVersion $path
    if ($v.Ok) { Add-Result "$name --version" 'OK' $v.Text }
    else { Add-Result "$name --version" 'Fehler' $v.Text }
}

# ---------------------------------------------------------------- Schritt 7 (optional)
Write-Step 'Schritt 7: Python-Umgebung (nur mit -WithPython)'
if (-not $WithPython) {
    Add-Result 'Python' 'übersprungen' 'ohne -WithPython'
} else {
    $venvDir = Join-Path $ProjectRoot '.venv'
    $venvPy = Join-Path $venvDir 'Scripts\python.exe'
    $req = Join-Path $ProjectRoot 'tools\requirements.txt'
    $venvOk = $false
    $pyText = ''

    if (Test-Path -LiteralPath $venvPy) {
        $vinfo = Get-PythonInfo $venvPy
        if ($vinfo) {
            $pyText = '{0}.{1}.{2}' -f $vinfo.Version.Major, $vinfo.Version.Minor, $vinfo.Version.Build
            Add-Result '.venv' 'übersprungen' "bereits vorhanden (Python $pyText)"
            $venvOk = $true
        } else {
            Add-Result '.venv' 'Fehler' '.venv ist vorhanden, aber ihr Python startet nicht (Basis-Python entfernt oder verschoben?). Ordner .venv löschen und das Skript erneut starten.'
        }
    } else {
        $suche = Find-Python $PythonVersion
        $best = $suche.Best
        if (-not $best) {
            $gefundenText = 'keines'
            if ($suche.Gefunden.Count -gt 0) {
                $gefundenText = (@($suche.Gefunden | ForEach-Object { '{0} ({1})' -f $_.Version, $_.Exe }) -join '; ')
            }
            $wunsch = 'ab 3.11'
            if ($PythonVersion) { $wunsch = "in Version $PythonVersion" }
            Write-Host ''
            Write-Host "Kein passendes Python $wunsch gefunden. Gefundene Interpreter: $gefundenText" -ForegroundColor Red
            Write-Host 'So geht es weiter (macht der Mensch, das Skript installiert kein Python):' -ForegroundColor Yellow
            Write-Host '  1. Python 3.12 oder 3.13 von https://www.python.org/downloads/windows/ installieren'
            Write-Host '     (im Installer "Use admin privileges" nicht nötig; "Add python.exe to PATH" und "py launcher" ankreuzen).'
            Write-Host '     Alternativ in einer Eingabeaufforderung: winget install Python.Python.3.13'
            Write-Host '  2. Mit "py -0p" prüfen, ob die Installation gelistet wird.'
            Write-Host '  3. install_tools.cmd -WithPython erneut starten.'
            Add-Result 'Python' 'Fehler' "kein Python $wunsch gefunden (gefunden: $gefundenText); Anleitung siehe oben"
        } else {
            $pyText = '{0}.{1}.{2}' -f $best.Version.Major, $best.Version.Minor, $best.Version.Build
            Write-Host "Verwende Python $pyText ($($best.Stufe)): $($best.Exe)"
            Add-Result 'Python' 'OK' "$pyText ($($best.Exe))"
            if ($best.Version.Minor -gt 13 -and $best.Version.Major -eq 3) {
                Write-Host "Hinweis: Python $($best.Version.Major).$($best.Version.Minor) ist sehr neu; für manche Pakete gibt es evtl. noch keine fertigen Wheels. Scheitert pip, hilft eine zusätzliche Installation von Python 3.12/3.13 und dann: install_tools.cmd -WithPython -PythonVersion 3.13 (vorher Ordner .venv löschen)." -ForegroundColor Yellow
            }
            $code = Invoke-Native $best.Exe @('-m', 'venv', $venvDir)
            if ($null -eq $code) { Add-Result '.venv' 'Fehler' $StartHint }
            elseif ($code -ne 0) { Add-Result '.venv' 'Fehler' "$($best.Exe) -m venv: Exitcode $code" }
            elseif (-not (Test-Path -LiteralPath $venvPy)) { Add-Result '.venv' 'Fehler' 'venv lief, aber .venv\Scripts\python.exe fehlt' }
            else { Add-Result '.venv' 'OK' "angelegt mit Python $pyText"; $venvOk = $true }
        }
    }

    if ($venvOk) {
        $hinweisWheel = "Häufige Ursache: für Python $pyText gibt es für dieses Paket noch kein fertiges Wheel, pip versucht zu kompilieren und scheitert ohne C-Compiler. Abhilfe: Python 3.12/3.13 zusätzlich installieren, Ordner .venv löschen, dann install_tools.cmd -WithPython -PythonVersion 3.13."
        $code = Invoke-Native $venvPy @('-m', 'pip', 'install', '-r', $req)
        if ($null -eq $code) {
            Add-Result 'pip install' 'Fehler' $StartHint
        } elseif ($code -eq 0) {
            Add-Result 'pip install' 'OK' 'tools/requirements.txt installiert'
        } else {
            # Sammelinstallation ist gescheitert: Pakete einzeln versuchen, um das Problem einzugrenzen.
            Write-Host ''
            Write-Host 'Sammelinstallation fehlgeschlagen. Pakete werden einzeln installiert, um das fehlerhafte zu finden ...' -ForegroundColor Yellow
            $fehlgeschlagen = @()
            foreach ($zeile in (Get-Content -LiteralPath $req)) {
                $spec = ($zeile -replace '#.*$', '').Trim()
                if (-not $spec) { continue }
                $c = Invoke-Native $venvPy @('-m', 'pip', 'install', $spec)
                if ($c -ne 0) { $fehlgeschlagen += $spec }
            }
            if ($fehlgeschlagen.Count -eq 0) {
                Add-Result 'pip install' 'OK' 'tools/requirements.txt einzeln installiert'
            } else {
                $kritisch = 0
                foreach ($spec in $fehlgeschlagen) {
                    $paket = ($spec -replace '[<>=!~;\[\s].*$', '')
                    if ($paket -ieq 'soundfile') {
                        Add-Result 'pip soundfile' 'Warnung' 'nicht installiert; die Audio-Skripte weichen automatisch auf das Standardmodul wave (16 Bit PCM) aus.'
                    } else {
                        $kritisch++
                        Add-Result "pip $paket" 'Fehler' "Installation fehlgeschlagen (Ausgabe von pip oben). $hinweisWheel"
                    }
                }
                if ($kritisch -eq 0) { Add-Result 'pip install' 'OK' 'alle übrigen Pakete aus tools/requirements.txt installiert' }
            }
        }

        # Import-Test: erkennt Pakete, die installiert sind, aber nicht laden.
        $module = @(
            @{ Modul = 'PIL';          Paket = 'Pillow';      Optional = $false },
            @{ Modul = 'numpy';        Paket = 'numpy';       Optional = $false },
            @{ Modul = 'scipy';        Paket = 'scipy';       Optional = $false },
            @{ Modul = 'soundfile';    Paket = 'soundfile';   Optional = $true },
            @{ Modul = 'pretty_midi';  Paket = 'pretty_midi'; Optional = $false },
            @{ Modul = 'mido';         Paket = 'mido';        Optional = $false },
            @{ Modul = 'pyloudnorm';   Paket = 'pyloudnorm';  Optional = $false }
        )
        $importFehler = @()
        foreach ($m in $module) {
            $c = Invoke-Native $venvPy @('-c', "import $($m.Modul)")
            if ($c -ne 0) { $importFehler += $m }
        }
        if ($importFehler.Count -eq 0) {
            Add-Result 'Python-Import' 'OK' 'alle Pakete aus tools/requirements.txt lassen sich importieren'
        } else {
            foreach ($m in $importFehler) {
                if ($m.Optional) {
                    Add-Result "import $($m.Modul)" 'Warnung' 'nicht importierbar; die Audio-Skripte weichen automatisch auf das Standardmodul wave aus.'
                } else {
                    Add-Result "import $($m.Modul)" 'Fehler' "nicht importierbar (Fehlermeldung oben). Paket $($m.Paket) fehlt oder passt nicht zu Python $pyText."
                }
            }
        }
    }
}

# ---------------------------------------------------------------- Zusammenfassung
Write-Host ''
Write-Host '== Zusammenfassung ==' -ForegroundColor Cyan
foreach ($r in $Results) {
    Write-Host ("  {0,-14} {1,-30} {2}" -f $r.Status, $r.Schritt, $r.Detail)
}

$fehler = @($Results | Where-Object { $_.Status -eq 'Fehler' }).Count
Write-Host ''
if ($fehler -gt 0) {
    Write-Host "$fehler Schritt(e) mit Fehler. Bei Blockade durch die Anwendungssteuerung den Teamlead informieren." -ForegroundColor Red
    exit 1
}
Write-Host 'Alle Schritte erledigt.' -ForegroundColor Green
exit 0
