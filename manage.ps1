# Manage the video -> MP3 watcher. See README.md.
# Usage: powershell -ExecutionPolicy Bypass -File manage.ps1 <command> [-WatchDir <folder>]
param(
    [ValidateSet('install', 'start', 'stop', 'restart', 'status', 'logs', 'protect', 'unprotect', 'uninstall')]
    [string]$Command = 'status',
    [string]$WatchDir   # install only: written into watch_folder.txt
)
$Task = 'VideoToMp3Watcher'
$Dir = $PSScriptRoot
$Log = Join-Path $Dir 'video_watcher.log'
$Config = Join-Path $Dir 'watch_folder.txt'   # the folder to watch; edit it, then "restart"
$User = "$env:USERDOMAIN\$env:USERNAME"
# files that must survive an accidental delete; the json/log are recreated automatically if lost
$Protected = 'video_watcher.py', 'convertmp4to3.py', 'manage.ps1', 'manage.sh', 'requirements.txt', 'README.md'

# same rule as video_watcher.py: of the lines that aren't blank or # comments,
# the first folder that exists on this computer, else the first line
function Get-WatchDir {
    if (-not (Test-Path $Config)) { return }
    $paths = @(Get-Content $Config | ForEach-Object { $_.Trim().Trim('"', "'") } |
        Where-Object { $_ -and -not $_.StartsWith('#') })
    $found = $paths | Where-Object { Test-Path $_ -PathType Container } | Select-Object -First 1
    if ($found) { (Resolve-Path $found).Path } else { $paths | Select-Object -First 1 }
}

function Set-WatchDir([string[]]$Paths) {
    @('# Folders to watch: every .mp4 or .webm video saved there is converted to MP3.',
      '# One path per line. Each computer uses the first one that exists on it, so one file works on Windows and Ubuntu.',
      '# After editing, run: manage.ps1 restart  (Ubuntu/Linux: bash manage.sh restart)') + $Paths |
        Set-Content -Path $Config -Encoding utf8
}

function Get-Watcher {
    Get-CimInstance Win32_Process -Filter "Name like 'python%'" |
        Where-Object { $_.CommandLine -like '*video_watcher.py*' }
}

function Stop-Watcher {
    Disable-ScheduledTask -TaskName $Task | Out-Null   # otherwise the 5-minute trigger brings it back
    # /T kills the whole tree (watcher -> converter -> ffmpeg) before the task is stopped, so no orphan keeps
    # writing a .partial.mp3; also catches converters orphaned by an older stop
    Get-CimInstance Win32_Process -Filter "Name like 'python%'" |
        Where-Object { $_.CommandLine -match 'video_watcher\.py|convertmp4to3\.py' } |
        ForEach-Object { taskkill /PID $_.ProcessId /T /F 2>&1 | Out-Null }
    Stop-ScheduledTask -TaskName $Task
    'Watcher stopped (stays stopped, including after logon, until "start").'
}

function Start-Watcher {
    Enable-ScheduledTask -TaskName $Task | Out-Null
    Start-ScheduledTask -TaskName $Task
    Start-Sleep 3
    if (Get-Watcher) { 'Watcher running.' } else { "Watcher did not start - check $Log" }
}

# Deny "delete" on the protected files, and "delete child" on this folder so the parent can't override it.
# Editing files still works; deleting or renaming them is refused until "unprotect".
function Set-Protection([bool]$On) {
    foreach ($f in @($Protected | ForEach-Object { Join-Path $Dir $_ }) + $Dir) {
        if (-not (Test-Path $f)) { continue }
        # not icacls /deny: it also denies Synchronize, which blocks even reading the files
        $item = Get-Item $f
        $acl = $item.GetAccessControl('Access')
        $acl.Access | Where-Object { $_.AccessControlType -eq 'Deny' -and $_.IdentityReference.Value -eq $User } |
            ForEach-Object { [void]$acl.RemoveAccessRuleSpecific($_) }
        if ($On) {
            $acl.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule $User, 'Delete, DeleteSubdirectoriesAndFiles', 'Deny'))
        }
        $item.SetAccessControl($acl)
    }
    if ($On) { 'Delete protection ON.' } else { 'Delete protection OFF.' }
}

switch ($Command) {
    'install' {
        $python = (Get-Command python -ErrorAction Stop).Source
        $pythonw = Join-Path (Split-Path $python) 'pythonw.exe'
        if ($python -like '*WindowsApps*' -or -not (Test-Path $pythonw)) {
            throw "Install Python from python.org (tick 'Add to PATH'), then run install again."
        }
        & $python -m pip install --quiet -r (Join-Path $Dir 'requirements.txt')
        if ($WatchDir) { Set-WatchDir $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($WatchDir) }
        elseif (-not (Test-Path $Config)) { Set-WatchDir '~/Videos/Captures', '~/Videos/Screencasts' }
        $watch = Get-WatchDir
        if (-not (Test-Path $watch -PathType Container)) { throw "Folder not found: $watch  (fix it in $Config or pass -WatchDir <folder>)" }
        $action = New-ScheduledTaskAction -Execute $pythonw -WorkingDirectory $Dir `
            -Argument "`"$Dir\video_watcher.py`""
        $atLogon = New-ScheduledTaskTrigger -AtLogOn -User $User
        # re-launches within 5 min if it ever crashes; IgnoreNew + the in-script lock prevent duplicates
        $watchdog = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 5)
        $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit ([TimeSpan]::Zero) `
            -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
            -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)
        $principal = New-ScheduledTaskPrincipal -UserId $User -LogonType Interactive -RunLevel Limited
        Register-ScheduledTask -TaskName $Task -Action $action -Trigger $atLogon, $watchdog -Settings $settings `
            -Principal $principal -Description "Converts MP4s in the folder set in $Config to MP3" -Force | Out-Null
        "Installed scheduled task '$Task' watching $watch  (change it in $Config)"
        Set-Protection $true
        Start-Watcher
    }
    'start'     { Start-Watcher }
    'stop'      { Stop-Watcher }
    'restart'   { Stop-Watcher; Start-Watcher }
    'protect'   { Set-Protection $true }
    'unprotect' { Set-Protection $false }
    'status' {
        $t = Get-ScheduledTask -TaskName $Task -ErrorAction SilentlyContinue
        if (-not $t) { "Task '$Task' not installed. Run: manage.ps1 install"; break }
        "Task state : $($t.State)"
        "Watching   : $(Get-WatchDir)  (set in $Config)"
        $p = Get-Watcher
        if ($p) { "Watcher    : RUNNING (pid $($p.ProcessId -join ', '))" } else { 'Watcher    : NOT RUNNING' }
        if (Test-Path $Log) { "`nLast log lines:"; Get-Content $Log -Tail 8 }
    }
    'logs'      { Get-Content $Log -Tail 50 -Wait }
    'uninstall' {
        Stop-Watcher
        Unregister-ScheduledTask -TaskName $Task -Confirm:$false
        Set-Protection $false
        "Task '$Task' removed. This folder can now be deleted."
    }
}
