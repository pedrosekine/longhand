# Longhand's one-line install on Windows (2026-11-29; docs/install.md), in PowerShell:
#
#   irm https://raw.githubusercontent.com/pedrosekine/longhand/main/install.ps1 | iex
#
# The same as install.sh on macOS and Linux: the newest release of Longhand
# (a tag's source, as a .zip) into %LOCALAPPDATA%\Longhand\app, then that
# copy's tools\install, run by a Python of uv's own (uv installed first when
# it is not here, by astral's installer, into ~\.local\bin: told to leave
# PATH alone, UV_NO_MODIFY_PATH, its output kept and shown only when it
# fails; Longhand's own install puts that folder on PATH, and says so),
# which does the rest as it does
# from a clone and opens the page. Run again, it is the update: the Longhand
# running quit (Windows will not rename a folder a running program is in),
# the newest release put in place of the copy there (that copy's .venv moved
# into it, so Qt is not fetched again; the copy before kept as app.old), and
# the install again; an install that fails puts the copy before back.
# `longhand update` on a release copy starts this in a PowerShell window of
# its own; the update chosen in Longhand, with no window, this writing how
# it ended for the page (LONGHAND_RESULT; tools/upkeep.py, update_windows).
#
# Set to change what it does:
#   $env:LONGHAND_HOME     where the copy goes (default: %LOCALAPPDATA%\Longhand\app)
#   $env:LONGHAND_VERSION  a release's tag (v0.1.0) instead of the newest
#   $env:LONGHAND_TARBALL  a .zip to install instead, a URL or a file (tests, CI)
# Run as a file, its arguments go to tools\install:
#   powershell -ExecutionPolicy Bypass -File install.ps1 --vault C:\Notes
#
# ASCII only: Windows PowerShell 5.1 reads a file without a byte-order mark
# in the ANSI code page. Everything is in one script block, so `irm | iex`
# never ends the person's PowerShell: an error is said and the block
# returns; run as a file (-File), it then exits with 1.

& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'      # Windows PowerShell's progress bar slows a download many times over
    $asFile = [bool]$PSCommandPath
    $passed = @($args)
    $repo = 'pedrosekine/longhand'
    $fromClone = "https://github.com/$repo#from-a-copy-of-the-repo-to-work-on-longhand"

    function Say([string]$line) { Write-Host $line }
    function Fail([string]$why) { throw $why }
    function Full([string]$path) { $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($path) }
    function Here([string]$path) { Test-Path -LiteralPath $path }

    # How an update chosen in Longhand ended, for its page: written once,
    # before Longhand is started again, to $env:LONGHAND_RESULT
    # (tools/upkeep.py, update_windows, which hands the update to this and
    # ends; until 2026-12-09 it wrote ok before this had begun).
    $told = @{ said = $false }
    function Result([bool]$ok, [string]$why, [string]$from, [string]$to) {
        if (-not $env:LONGHAND_RESULT -or $told.said) { return }
        $told.said = $true
        if ($why.Length -gt 400) { $why = $why.Substring(0, 400) }
        try {
            $data = [ordered]@{ ok = $ok; from = $from; to = $to; why = $why; log = "$env:LONGHAND_RESULT_LOG"
                                at = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }
            $tmp = "$env:LONGHAND_RESULT.tmp"
            [IO.File]::WriteAllText($tmp, (($data | ConvertTo-Json -Compress) + "`n"), (New-Object Text.UTF8Encoding $false))
            Move-Item -LiteralPath $tmp -Destination $env:LONGHAND_RESULT -Force
        } catch {
            Write-Host "longhand install: how it ended could not be written ($($_.Exception.Message))"
        }
    }

    # After an install that failed: the copy before back in $app, its
    # Python with it (moved into the new copy at the swap), the one before
    # that back as app.old; the new copy goes with the work folder
    # (install.sh's put_back). Whether it could be.
    function PutBack([string]$app, [string]$old, [string]$work) {
        $venv = Join-Path $app '.venv'
        $moved = $false
        try {
            if ((Here $venv) -and -not (Here (Join-Path $old '.venv'))) {
                MoveDir $venv (Join-Path $old '.venv')
                $moved = $true
            }
            MoveDir $app (Join-Path $work 'failed')
            try {
                MoveDir $old $app
            } catch {
                MoveDir (Join-Path $work 'failed') $app
                throw
            }
            if (Here (Join-Path $work 'older')) { MoveDir (Join-Path $work 'older') $old }
            return $true
        } catch {
            Write-Host "longhand install: the copy before could not be put back ($($_.Exception.Message))" -ForegroundColor Red
            # Its Python back in the copy left in $app (until 2026-12-09 it
            # stayed in app.old, and the copy in $app had none to start on).
            if ($moved -and (Here $app) -and -not (Here $venv)) {
                try { MoveDir (Join-Path $old '.venv') $venv } catch { }
            }
            return $false
        }
    }

    # A program, what it writes to stderr left as it is: Windows PowerShell
    # makes that into errors when its own stderr is redirected (CI, a log),
    # which 'Stop' would make fatal. $LASTEXITCODE is its exit code.
    function Run([string]$exe, [object[]]$argv) {
        $ErrorActionPreference = 'Continue'
        & $exe @argv
    }

    # A folder renamed, tried again for a few seconds: what scans a folder
    # just written (an antivirus, the search indexer) can hold it a moment.
    function MoveDir([string]$from, [string]$to) {
        for ($try = 1; ; $try++) {
            try {
                Move-Item -LiteralPath $from -Destination $to
                return
            } catch {
                if ($try -ge 5) { throw }
                Start-Sleep -Seconds 1
            }
        }
    }

    # A Python that runs and is 3.11 or newer.
    function PythonOk([string]$py) {
        if (-not $py -or -not (Here $py)) { return $false }
        try {
            $null = Run $py @('-c', 'import sys; sys.exit(sys.version_info < (3, 11))')
            return ($LASTEXITCODE -eq 0)
        } catch {
            return $false
        }
    }

    # uv on PATH, else where astral's installer puts it, which this
    # PowerShell's PATH lacks when it was installed just now.
    function FindUv {
        $cmd = Get-Command uv -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { return $cmd.Source }
        $places = @()
        if ($env:XDG_BIN_HOME) { $places += $env:XDG_BIN_HOME }
        if ($env:USERPROFILE) { $places += (Join-Path $env:USERPROFILE '.local\bin'), (Join-Path $env:USERPROFILE '.cargo\bin') }
        $places += (Join-Path $HOME '.local\bin'), (Join-Path $HOME '.cargo\bin')
        foreach ($place in $places) {
            $exe = Join-Path $place 'uv.exe'
            if (Here $exe) { return $exe }
        }
        return ''
    }

    # The Longhand running from the copy asked to quit (what is typed is
    # saved as it quits), as tools/upkeep.py quit_running does on Windows;
    # then every program running from the copy waited for, since Windows
    # will not move a folder one of them is in. Whether one was running.
    function StopLonghand([string]$app) {
        $ran = $false
        $py = Join-Path $app '.venv\Scripts\python.exe'
        if (Here $py) {
            $code = 'import sys; sys.path.insert(0, sys.argv[1]); import shortcuts; sys.exit(0 if shortcuts.quit_running() else 3)'
            try {
                $null = Run $py @('-c', $code, (Join-Path $app 'windows'))
                $ran = ($LASTEXITCODE -eq 0)
            } catch {
                $ran = $false
            }
        }
        $inside = $app.TrimEnd('\') + '\'
        $until = (Get-Date).AddSeconds(30)
        while ($true) {
            $left = @(Get-Process -ErrorAction SilentlyContinue | Where-Object {
                $path = $null
                try { $path = $_.Path } catch { }
                $path -and $path.StartsWith($inside, [StringComparison]::OrdinalIgnoreCase) })
            if ($left.Count -eq 0) { break }
            if ((Get-Date) -gt $until) {
                $names = ($left | ForEach-Object { $_.ProcessName } | Sort-Object -Unique) -join ', '
                $stillRunning.yes = $true
                Fail "Longhand is still running from $app ($names): quit it (its icon by the clock, then Quit), then run this again. Nothing changed."
            }
            Start-Sleep -Milliseconds 500
        }
        return $ran
    }

    $app = ''
    $work = ''
    $new = ''
    $swapped = $false
    $hadOld = $false
    $back = $false
    $failed = $false
    $oldTag = ''
    $tag = ''
    $saved = @{}
    $outEncoding = $null
    $wasRunning = $false
    $stillRunning = @{ yes = $false }     # StopLonghand gave up: it runs still, and is not started again
    try {
        # What Python and uv print is UTF-8 (tools\install says so whatever
        # the console's code page): read as such, so a path with an accent
        # in it comes through whole.
        try {
            $outEncoding = [Console]::OutputEncoding
            [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false
        } catch {
            $outEncoding = $null
        }
        # GitHub answers TLS 1.2 only; Windows PowerShell 5.1 may offer less.
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

        # Where: Longhand's own folder in LocalAppData (not roamed), app\ in
        # it, with room beside it for app.old and a swap's temporary folder,
        # all on one volume, so each move is a rename.
        if ($env:LONGHAND_HOME) {
            $app = Full $env:LONGHAND_HOME
        } elseif ($env:LOCALAPPDATA) {
            $app = Join-Path $env:LOCALAPPDATA 'Longhand\app'
        } else {
            Fail 'LOCALAPPDATA is not set: set LONGHAND_HOME to the folder Longhand goes in'
        }
        $app = $app.TrimEnd('\', '/')
        $old = "$app.old"
        if (Here (Join-Path $app '.git')) {
            Fail "$app is a git checkout of Longhand: 'longhand update' there updates it (a git pull). Nothing changed."
        }
        $oldTag = ''
        $releaseFile = Join-Path $app 'RELEASE'
        if (Test-Path -LiteralPath $releaseFile -PathType Leaf) {
            foreach ($line in [IO.File]::ReadAllLines($releaseFile)) {
                if ($line.StartsWith('tag=')) { $oldTag = $line.Substring(4).Trim(); break }
            }
        } elseif ((Test-Path -LiteralPath $app -PathType Container) -and @(Get-ChildItem -LiteralPath $app -Force).Count -gt 0) {
            Fail "$app holds something that is not a copy of Longhand's (no RELEASE file in it): empty it, or set LONGHAND_HOME to another folder. Nothing changed."
        }

        $parent = Split-Path -Parent $app
        New-Item -ItemType Directory -Force -Path $parent | Out-Null
        $work = Join-Path $parent ('.longhand-new.' + [guid]::NewGuid().ToString('N').Substring(0, 8))
        New-Item -ItemType Directory -Path $work | Out-Null

        # Which release.
        $tag = "$env:LONGHAND_VERSION"
        $tarball = "$env:LONGHAND_TARBALL"
        if ($tarball) {
            if ($tarball -notmatch '://') { $tarball = Full $tarball }
            $source = $tarball
        } else {
            if (-not $tag) {
                try {
                    $answer = Invoke-WebRequest -UseBasicParsing -Uri "https://api.github.com/repos/$repo/releases/latest" `
                        -Headers @{ Accept = 'application/vnd.github+json' }
                    $tag = "$(($answer.Content | ConvertFrom-Json).tag_name)"
                } catch {
                    $status = 0
                    if ($_.Exception.Response) { try { $status = [int]$_.Exception.Response.StatusCode } catch { $status = 0 } }
                    if ($status -eq 404) {
                        Fail "Longhand has no release yet, so there is nothing to install this way. For now, install it from a copy of the repo: $fromClone"
                    }
                    Fail "GitHub did not say which release of Longhand is the newest ($($_.Exception.Message)): try again in a moment, or name one (`$env:LONGHAND_VERSION = 'v0.1.0'). Nothing changed."
                }
                if (-not $tag) { Fail "GitHub's answer named no release: try again in a moment, or name one (`$env:LONGHAND_VERSION = 'v0.1.0'). Nothing changed." }
            }
            $source = "https://github.com/$repo/archive/refs/tags/$tag.zip"
        }

        $again = (-not $tarball) -and $oldTag -and ($tag -eq $oldTag)
        if ($again) {
            Say "Longhand $tag is in $app already, the newest: the install runs again all the same"
        } else {
            Say "installing Longhand $(if ($tag) { $tag } else { "from $source" }) into $app"
            Say "fetching $source"
            # Expand-Archive in Windows PowerShell 5.1 takes only a name ending in .zip.
            $zip = Join-Path $work 'release.zip'
            if ($source -match '://') {
                try {
                    Invoke-WebRequest -UseBasicParsing -Uri $source -OutFile $zip
                } catch {
                    Fail "could not fetch $source ($($_.Exception.Message); the releases: https://github.com/$repo/releases). Nothing changed."
                }
            } else {
                if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { Fail "no file $source. Nothing changed." }
                Copy-Item -LiteralPath $source -Destination $zip
            }
            $unpacked = Join-Path $work 'x'
            # Expand-Archive takes a quarter of a minute and says nothing.
            Say 'unpacking...'
            try {
                Expand-Archive -LiteralPath $zip -DestinationPath $unpacked | Out-Null
            } catch {
                Fail "$source did not unpack (not a .zip, or cut short). Nothing changed."
            }
            # The one folder at the top (GitHub names it longhand-<tag without v>).
            $tops = @(Get-ChildItem -LiteralPath $unpacked -Force)
            if ($tops.Count -ne 1 -or -not $tops[0].PSIsContainer -or
                -not (Test-Path -LiteralPath (Join-Path $tops[0].FullName 'tools\install') -PathType Leaf)) {
                Fail "$source is not a release of Longhand's (no single folder with tools\install in it). Nothing changed."
            }
            $new = $tops[0].FullName
            if (-not $tag) { $tag = $tops[0].Name }
            [IO.File]::WriteAllText((Join-Path $new 'RELEASE'), "tag=$tag`nsource=$source`n", (New-Object Text.UTF8Encoding $false))
        }

        # Nothing of the copy's may run while it is moved, or while pip
        # replaces its launchers.
        if (Here $app) { $wasRunning = StopLonghand $app }

        if (-not $again) {
            # The copy's Python, Qt and all, goes into the new one: after the
            # swap it is at the same path, so its own paths, the editable
            # install and the launchers that name it stay right.
            if (Here (Join-Path $app '.venv')) {
                MoveDir (Join-Path $app '.venv') (Join-Path $new '.venv')
            }
            # The swap: the copy there becomes app.old (the one before it
            # goes), the new one app. A move that fails puts the old one back.
            if ((Here $app) -and -not (Here $releaseFile)) {
                Remove-Item -LiteralPath $app       # empty (anything else was refused above): nothing to keep
            }
            if (Here $old) { MoveDir $old (Join-Path $work 'older') }
            $hadOld = Here $app
            if ($hadOld) {
                try {
                    MoveDir $app $old
                } catch {
                    Fail "$app could not be moved aside ($($_.Exception.Message)): is a program from it still open? Quit Longhand (its icon by the clock, then Quit), then run this again. Nothing changed."
                }
            }
            try {
                MoveDir $new $app
            } catch {
                if ($hadOld) { MoveDir $old $app }
                Fail "the new copy could not be put in $app ($($_.Exception.Message)): the copy there is as it was"
            }
            $swapped = $true
            if ($oldTag) { Say "Longhand $tag in place of $oldTag (that copy kept as $old)" }
        }

        # The Python tools\install runs on: the copy's own (an update:
        # nothing fetched), else uv's. tools\install refuses the Microsoft
        # Store's Python and one older than 3.11; uv's lives under
        # AppData\Roaming\uv\python and is neither.
        $py = Join-Path $app '.venv\Scripts\python.exe'
        if (-not (PythonOk $py)) {
            $uv = FindUv
            foreach ($name in 'UV_PYTHON_PREFERENCE', 'UV_PYTHON_INSTALL_BIN', 'UV_NO_MODIFY_PATH', 'UV_INSTALL_DIR') {
                $saved[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
            }
            if (-not $uv) {
                Say "uv is not here: installing it (astral's installer, https://astral.sh/uv), which brings the Python Longhand runs on, for you alone"
                # Its own PATH advice and the registry's PATH left alone
                # (until 2026-11-29 it printed both); what it says kept.
                $uvDir = if ($env:XDG_BIN_HOME) { $env:XDG_BIN_HOME } elseif ($env:USERPROFILE) { Join-Path $env:USERPROFILE '.local\bin' } else { Join-Path $HOME '.local\bin' }
                $env:UV_NO_MODIFY_PATH = '1'
                $env:UV_INSTALL_DIR = $uvDir
                # In a PowerShell of its own, so its own `exit` ends only that one.
                $self = (Get-Process -Id $PID).Path
                $said = (Run $self @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', 'irm https://astral.sh/uv/install.ps1 | iex') 2>&1 | Out-String)
                $uv = FindUv
                if (-not $uv) {
                    Write-Host $said
                    Fail 'uv was not installed (what its installer said is above): install it (https://docs.astral.sh/uv/), then this again'
                }
                Say "uv installed in $uvDir, for Longhand"
            }
            Say "Python 3.13, uv's own (about 35 MB the first time)"
            $env:UV_PYTHON_PREFERENCE = 'only-managed'      # not one of the system's, nor the Store's
            $env:UV_PYTHON_INSTALL_BIN = '0'                # no python3.13.exe of its own put in ~\.local\bin
            Run $uv @('python', 'install', '--quiet', '3.13')
            if ($LASTEXITCODE) { Fail "uv did not install Python 3.13 (what it said is above): '$uv python install 3.13', then this again" }
            $py = "$(Run $uv @('python', 'find', '--system', '3.13'))".Trim()
            if (-not (PythonOk $py)) { Fail "uv's Python 3.13 is not there ($py): '$uv python install 3.13', then this again" }
        }

        Say ''
        Run $py (@((Join-Path $app 'tools\install')) + $passed)
        $rc = $LASTEXITCODE
        if ($rc) {
            $failed = $true
            Say ''
            Say 'the install did not end well: what it said is above (the doctor''s last).'
            if ($swapped -and $hadOld -and $oldTag) {
                # The copy before put back in its place, and its install
                # run again, so its plugins and links are its own once more.
                if (PutBack $app $old $work) {
                    $back = $true
                    Say "$oldTag is back in $app, as it was; its install runs again"
                    Say ''
                    Run $py (@((Join-Path $app 'tools\install')) + $passed)
                    if ($LASTEXITCODE) { Say "the install of $oldTag did not end well either: what it said is above" }
                } else {
                    Say "The copy before ($oldTag) is in $old."
                }
            } elseif ($swapped -and $oldTag) {
                Say "The copy before ($oldTag) is in $old."
            }
            Result $false 'the install did not end well' $oldTag $(if ($back -or -not $swapped) { $oldTag } else { $tag })
        } else {
            Result $true '' $oldTag $tag
            # What was got ready for this update (tools/upkeep.py, prepare), taken.
            foreach ($done in "$env:LONGHAND_READY_FILE", "$env:LONGHAND_READY_DIR") {
                if ($done -and (Here $done)) { Remove-Item -LiteralPath $done -Recurse -Force -ErrorAction SilentlyContinue }
            }
        }
        if ($env:LONGHAND_PAUSE_AT_END -eq '1' -and -not $failed) {
            if ($swapped -and $oldTag) { Say "`nLonghand updated: $oldTag -> $tag" }
            elseif ($again) { Say "`nLonghand was up to date ($tag); the install ran again all the same" }
        }
    } catch {
        $failed = $true
        Write-Host "longhand install: $($_.Exception.Message)" -ForegroundColor Red
        Result $false "$($_.Exception.Message)" $oldTag $(if ($swapped) { $tag } else { $oldTag })
    } finally {
        # A run that stopped before the swap leaves the copy as it was.
        if (-not $swapped -and $app) {
            try {
                if ($new -and (Here (Join-Path $new '.venv')) -and (Here $app) -and -not (Here (Join-Path $app '.venv'))) {
                    MoveDir (Join-Path $new '.venv') (Join-Path $app '.venv')
                }
                if ($work -and (Here (Join-Path $work 'older')) -and -not (Here "$app.old")) {
                    MoveDir (Join-Path $work 'older') "$app.old"
                }
            } catch {
                Write-Host "longhand install: $($_.Exception.Message)" -ForegroundColor Red
            }
        }
        if ($work -and (Here $work)) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue }
        foreach ($name in $saved.Keys) { [Environment]::SetEnvironmentVariable($name, $saved[$name], 'Process') }
        if ($outEncoding) { try { [Console]::OutputEncoding = $outEncoding } catch { } }
        # Longhand again where it was running, when the install was told
        # not to open it (`longhand update` asks so, and says it was running):
        # in the tray, or for an update chosen in its page with its window
        # open, where what is new is shown (or why the update did not end
        # well). Whatever copy is in $app now: the new one, or the one
        # before put back. Until 2026-12-09 only an install that ran to
        # its end did this, and an update that failed on the way (a
        # download, a folder that would not move, uv) left Longhand closed.
        if ($app -and -not $stillRunning.yes -and ($wasRunning -or $env:LONGHAND_START_AFTER -eq '1') -and
            ($passed -contains '--no-open')) {
            $exe = Join-Path $app '.venv\Scripts\longhand.exe'
            $which = if ($failed -and ($back -or -not $swapped)) { $oldTag } else { $tag }
            $which = if ($which) { "Longhand $which" } else { 'Longhand' }
            if (Here $exe) {
                try {
                    if ($env:LONGHAND_START_PAGE -eq '1') { Start-Process -FilePath $exe }
                    else { Start-Process -FilePath $exe -ArgumentList '--tray' }
                    Say "$which started again (by the clock)"
                } catch {
                    Say "$which did not start again ($($_.Exception.Message)): start it from the Start menu"
                }
            } else {
                Say "Longhand was not started again: $exe is not there (install it again: the line in https://github.com/$repo#install)"
            }
        }
        # An update handed over by tools/upkeep.py: its lock let go, and the
        # temporary folder this copy of the script was run from taken away.
        if ($env:LONGHAND_LOCK) { Remove-Item -LiteralPath $env:LONGHAND_LOCK -Force -ErrorAction SilentlyContinue }
        $temp = "$env:LONGHAND_UPDATE_TEMP"
        if ($temp -and (Split-Path -Leaf $temp).StartsWith('longhand-update-') -and (Here $temp)) {
            Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    if ($env:LONGHAND_PAUSE_AT_END -eq '1') {
        try { $null = Read-Host 'Press Enter to close this window' } catch { }
    }
    if ($failed -and $asFile) { exit 1 }
} @args
