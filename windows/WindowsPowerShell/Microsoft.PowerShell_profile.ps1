# ==========================================
# WSL Shortcuts
# ==========================================


function wslgit {
    wsl git @args
}

# ==========================================
# Maintenance
# ==========================================
function updateall {
    gsudo winget upgrade --all --silent --accept-package-agreements --accept-source-agreements
}

# ==========================================
# PSReadLine, Autocomplete & Suggestions
# ==========================================
Import-Module PSReadLine

# Fish-style inline ghost text prediction from history & installed commands
try {
    Set-PSReadLineOption -PredictionSource History
    Set-PSReadLineOption -PredictionViewStyle InlineView
} catch {
    # Suppress error when running in non-interactive / redirected consoles
}

# Tab completion menu (like zsh / fish) for installed executables, cmdlets & files
Set-PSReadLineKeyHandler -Key Tab -Function MenuComplete
Set-PSReadLineKeyHandler -Key 'Ctrl+Spacebar' -Function MenuComplete

# Up/Down arrows search history matching current typed prefix
Set-PSReadLineKeyHandler -Key UpArrow -Function HistorySearchBackward
Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward

# Ensure installed executables in PATH (like fastfetch) appear in predictions
$psHistoryFile = (Get-PSReadLineOption).HistorySavePath
$psCacheFile = "$env:TEMP\ps_installed_commands.cache"
if ($psHistoryFile -and (Test-Path $psHistoryFile)) {
    if (-not (Test-Path $psCacheFile) -or (Get-Item $psCacheFile).LastWriteTime -lt (Get-Date).AddDays(-1)) {
        try {
            $pathDirs = ($env:PATH -split ';') | Where-Object { $_ -and (Test-Path $_) }
            $installedExes = Get-ChildItem -Path $pathDirs -Filter *.exe -File -ErrorAction SilentlyContinue |
                Select-Object -ExpandProperty BaseName -Unique
            $knownHistory = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($hLine in (Get-Content $psHistoryFile -ErrorAction SilentlyContinue)) {
                if ($hLine) { $null = $knownHistory.Add($hLine.Trim()) }
            }
            $missingExes = $installedExes | Where-Object { -not $knownHistory.Contains($_) }
            if ($missingExes) {
                Add-Content -Path $psHistoryFile -Value $missingExes -Encoding utf8
            }
            Set-Content -Path $psCacheFile -Value (Get-Date).ToString() -Force
        } catch {}
    }
}

# ==========================================
# OpenSSH & GnuPG Shortcuts
# ==========================================
function gpg {
    & "C:\Program Files\Git\usr\bin\gpg.exe" @args
}

function ssh {
    & "C:\Program Files\Git\usr\bin\ssh.exe" @args
}

function ssh-add {
    & "C:\Program Files\Git\usr\bin\ssh-add.exe" @args
}

# ==========================================
# Git Profile Switcher (gitset)
# ==========================================
function gitset {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0, Mandatory = $false)]
        [string]$ProfileArg
    )

    # Helper: Ensure ssh-agent process is running and environment is set
    function Start-SshAgentProcess {
        if ($env:SSH_AUTH_SOCK -and $env:SSH_AGENT_PID -and (Get-Process -Id $env:SSH_AGENT_PID -ErrorAction SilentlyContinue)) {
            return
        }
        $gitAgent = "C:\Program Files\Git\usr\bin\ssh-agent.exe"
        if (Test-Path $gitAgent) {
            $agentLines = & $gitAgent
            foreach ($line in ($agentLines -split "`r?`n")) {
                if ($line -match '^(SSH_[A-Z_]+)=([^;]+);') {
                    [Environment]::SetEnvironmentVariable($matches[1], $matches[2], "Process")
                    Set-Item -Path "Env:$($matches[1])" -Value $matches[2]
                }
            }
        }
    }

    # Clear / reset profile
    if ($ProfileArg -in @("0", "clear", "unset", "reset")) {
        Start-SshAgentProcess
        & "C:\Program Files\Git\usr\bin\ssh-add.exe" -D 2>$null | Out-Null
        git config --global --unset user.name 2>$null
        git config --global --unset user.email 2>$null
        git config --global --unset user.signingkey 2>$null
        git config --unset user.name 2>$null
        git config --unset user.email 2>$null
        git config --unset user.signingkey 2>$null
        Write-Host "Git profile cleared. No active GitHub account." -ForegroundColor Yellow
        return
    }

    $profile = ""

    # 1. Manual selection: 1 (ArtRuntime) or 2 (alex5402)
    if ($ProfileArg) {
        if ($ProfileArg -eq "1" -or $ProfileArg -match "(?i)ArtRuntime") {
            $profile = "ArtRuntime"
        } elseif ($ProfileArg -eq "2" -or $ProfileArg -match "(?i)alex5402") {
            $profile = "alex5402"
        } else {
            Write-Host "Invalid argument. Use '1' for ArtRuntime, '2' for alex5402, or '0' to clear." -ForegroundColor Yellow
            return
        }
    } else {
        # 2. Auto-detect based on current git repository remote URL
        $insideRepo = git rev-parse --is-inside-work-tree 2>$null
        if ($LASTEXITCODE -ne 0 -or $insideRepo -ne "true") {
            # Outside a git repository: do NOT activate any account by default
            return
        }

        $remoteUrl = git remote get-url origin 2>$null
        if (-not $remoteUrl) {
            return
        }

        if ($remoteUrl -match 'github\.com[:/]([^/]+)') {
            $repoUser = $matches[1]
            if ($repoUser -match '(?i)ArtRuntime') {
                $profile = "ArtRuntime"
            } elseif ($repoUser -match '(?i)alex5402') {
                $profile = "alex5402"
            } else {
                return
            }
        } else {
            return
        }
    }

    # Ensure agent is running and clear previous keys before loading the chosen key
    Start-SshAgentProcess
    & "C:\Program Files\Git\usr\bin\ssh-add.exe" -D 2>$null | Out-Null

    $isRepo = (git rev-parse --is-inside-work-tree 2>$null) -eq "true"

    if ($profile -eq "ArtRuntime") {
        Write-Host "Activating Git profile: ArtRuntime" -ForegroundColor Cyan
        $keyPath = "$HOME\.ssh\artruntime-github"
        if (Test-Path $keyPath) {
            & "C:\Program Files\Git\usr\bin\ssh-add.exe" $keyPath 2>$null
        }
        if ($isRepo) {
            git config user.name "ArtRuntime" 2>$null
            git config user.email "alexbhaiya@duck.com" 2>$null
            git config user.signingKey "38E33F18B009C9A7" 2>$null
            git config commit.gpgsign true 2>$null
        } else {
            git config --global user.name "ArtRuntime" 2>$null
            git config --global user.email "alexbhaiya@duck.com" 2>$null
            git config --global user.signingKey "38E33F18B009C9A7" 2>$null
            git config --global commit.gpgsign true 2>$null
        }

    } elseif ($profile -eq "alex5402") {
        Write-Host "Activating Git profile: alex5402" -ForegroundColor Cyan
        $keyPath = "$HOME\.ssh\alex5402-github"
        if (Test-Path $keyPath) {
            & "C:\Program Files\Git\usr\bin\ssh-add.exe" $keyPath 2>$null
        }
        if ($isRepo) {
            git config user.name "alex5402" 2>$null
            git config user.email "alex5402private@gmail.com" 2>$null
            git config user.signingKey "D64F014312B9F022" 2>$null
            git config commit.gpgsign true 2>$null
        } else {
            git config --global user.name "alex5402" 2>$null
            git config --global user.email "alex5402private@gmail.com" 2>$null
            git config --global user.signingKey "D64F014312B9F022" 2>$null
            git config --global commit.gpgsign true 2>$null
        }
    }
}

# ==========================================
# Upload Utilities
# ==========================================
function upload-go {
    param(
        [Parameter(Mandatory = $false, Position = 0)]
        [string]$File
    )

    if (-not $File) {
        Write-Host "❌ ERROR: No File Specified!" -ForegroundColor Red
        return
    }

    $item = Get-Item -Path $File -ErrorAction SilentlyContinue
    if (-not $item -or $item.PSIsContainer) {
        Write-Host "❌ ERROR: File does not exist — $File" -ForegroundColor Red
        return
    }

    try {
        $serverResp = Invoke-RestMethod -Uri "https://api.gofile.io/servers" -Method Get
        $server = $serverResp.data.servers[0].name
    } catch {
        $server = $null
    }

    if (-not $server) {
        Write-Host "❌ Failed to get upload server from GoFile." -ForegroundColor Red
        return
    }

    $uploadUrl = "https://$server.gofile.io/uploadFile"
    $rawResp = & curl.exe -# -F "file=@$($item.FullName)" $uploadUrl 2>$null

    try {
        $json = $rawResp | ConvertFrom-Json
        $link = $json.data.downloadPage
    } catch {
        $link = $null
    }

    if (-not $link) {
        Write-Host "❌ Upload failed or invalid response from server." -ForegroundColor Red
        return
    }

    Write-Host "✅ Uploaded successfully:" -ForegroundColor Green
    Write-Host $link
    Write-Host ""
}

function upload-buzz {
    param(
        [Parameter(Mandatory = $false, Position = 0)]
        [string]$File
    )

    if (-not $File) {
        Write-Host "❌ ERROR: No file specified!" -ForegroundColor Red
        return
    }

    $item = Get-Item -Path $File -ErrorAction SilentlyContinue
    if (-not $item -or $item.PSIsContainer) {
        Write-Host "❌ ERROR: File does not exist — $File" -ForegroundColor Red
        return
    }

    $accountId = "TF7AZG18AKAKDMUSGO7C"
    $fileName = $item.Name
    $sizeKb = [math]::Round($item.Length / 1024)
    $mtime = $item.LastWriteTime.ToString("yyyy-MM-dd HH:mm:ss")
    $note = "$fileName • $sizeKb KB • Modified: $mtime"

    # Base64 encode and format note parameter
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($note)
    $noteBase64 = [Convert]::ToBase64String($bytes).Replace("+", "%2B").Replace("/", "%2F").TrimEnd('=')

    $uploadUrl = "https://w.buzzheavier.com/${fileName}?note=${noteBase64}"
    $response = & curl.exe -s -X PUT -T "$($item.FullName)" $uploadUrl -H "Authorization: Bearer $accountId"

    try {
        $json = $response | ConvertFrom-Json
        $fileId = $json.data.id
    } catch {
        $fileId = $null
    }

    if ($fileId) {
        Write-Host "✅ Uploaded successfully:" -ForegroundColor Green
        Write-Host "https://buzzheavier.com/$fileId"
    } else {
        Write-Host "❌ Upload failed or file ID not found." -ForegroundColor Red
        Write-Host "---- RAW RESPONSE ----"
        Write-Host $response
    }
}

# ==========================================
# Port Forwarding (srv.us Tunnel)
# ==========================================
function port-forward {
    [CmdletBinding()]
    [Alias("pf")]
    param(
        [Parameter(Mandatory = $false, Position = 0)]
        [string]$Port,

        [Parameter(ValueFromRemainingArguments = $true)]
        [string[]]$ExtraArgs
    )

    if (-not $Port) {
        Write-Host "❌ Please choose a port to forward." -ForegroundColor Red
        Write-Host "👉 Example: port-forward 3000 (or: pf 3000)" -ForegroundColor Yellow
        return
    }

    Write-Host "🌐 Forwarding localhost:$Port to https://srv.us (remote port 80)..." -ForegroundColor Cyan
    ssh -R "80:localhost:$Port" srv.us @ExtraArgs
}

# ==========================================
# Force Delete & Unlock Utilities
# ==========================================
if (-not ('FileUnlocker' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;

public static class FileUnlocker
{
    [StructLayout(LayoutKind.Sequential)]
    struct RM_UNIQUE_PROCESS { public int dwProcessId; public System.Runtime.InteropServices.ComTypes.FILETIME ProcessStartTime; }
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct RM_PROCESS_INFO
    {
        public RM_UNIQUE_PROCESS Process;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 256)] public string strAppName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 64)] public string strServiceShortName;
        public int ApplicationType; public uint AppStatus; public uint TSSessionId;
        [MarshalAs(UnmanagedType.Bool)] public bool bRestartable;
    }
    [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)] static extern int RmStartSession(out uint pSessionHandle, int dwSessionFlags, string strSessionKey);
    [DllImport("rstrtmgr.dll")] static extern int RmEndSession(uint pSessionHandle);
    [DllImport("rstrtmgr.dll", CharSet = CharSet.Unicode)] static extern int RmRegisterResources(uint pSessionHandle, uint nFiles, string[] rgsFilenames, uint nApplications, [In] RM_UNIQUE_PROCESS[] rgApplications, uint nServices, string[] rgsServiceNames);
    [DllImport("rstrtmgr.dll")] static extern int RmGetList(uint dwSessionHandle, out uint pnProcInfoNeeded, ref uint pnProcInfo, [In, Out] RM_PROCESS_INFO[] rgAffectedApps, out uint lpdwRebootReasons);
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)] public static extern bool MoveFileEx(string lpExistingFileName, string lpNewFileName, int dwFlags);
    public const int MOVEFILE_DELAY_UNTIL_REBOOT = 0x4;

    public static List<int> GetLockingProcessIds(string path)
    {
        var pids = new List<int>();
        var files = new List<string>();
        try
        {
            if (Directory.Exists(path)) files.AddRange(Directory.GetFiles(path, "*", SearchOption.AllDirectories));
            else if (File.Exists(path)) files.Add(path);
        }
        catch { }
        if (files.Count == 0) return pids;

        uint handle;
        if (RmStartSession(out handle, 0, Guid.NewGuid().ToString()) != 0) return pids;
        try
        {
            int batchSize = 100;
            for (int b = 0; b < files.Count; b += batchSize)
            {
                int count = Math.Min(batchSize, files.Count - b);
                string[] batch = new string[count];
                files.CopyTo(b, batch, 0, count);

                if (RmRegisterResources(handle, (uint)batch.Length, batch, 0, null, 0, null) == 0)
                {
                    uint nNeeded = 0, nInfo = 0, reasons = 0;
                    int res = RmGetList(handle, out nNeeded, ref nInfo, null, out reasons);
                    if (res == 234)
                    {
                        var procInfos = new RM_PROCESS_INFO[nNeeded];
                        nInfo = nNeeded;
                        if (RmGetList(handle, out nNeeded, ref nInfo, procInfos, out reasons) == 0)
                        {
                            for (int i = 0; i < nInfo; i++)
                            {
                                int pid = procInfos[i].Process.dwProcessId;
                                if (!pids.Contains(pid) && pid > 4) pids.Add(pid);
                            }
                        }
                    }
                }
            }
        }
        finally { RmEndSession(handle); }
        return pids;
    }
}
'@ -ErrorAction SilentlyContinue
}

function rm-force {
    [CmdletBinding(SupportsShouldProcess = $true)]
    [Alias("fdel", "rmforce", "unlock-delete")]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [string[]]$Path,

        [Parameter()]
        [switch]$Kill,

        [Parameter()]
        [switch]$Reboot
    )

    process {
        foreach ($target in $Path) {
            $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($target)
            if (-not (Test-Path -LiteralPath $resolved)) {
                Write-Host "[NOT FOUND] Path does not exist: $resolved" -ForegroundColor Red
                continue
            }

            $isDir = (Get-Item -LiteralPath $resolved -Force) -is [System.IO.DirectoryInfo]

            # 1. Reset file attributes (Remove ReadOnly, Hidden, System)
            try {
                if ($isDir) {
                    Get-ChildItem -LiteralPath $resolved -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object {
                        $_.Attributes = [System.IO.FileAttributes]::Normal
                    }
                }
                (Get-Item -LiteralPath $resolved -Force).Attributes = [System.IO.FileAttributes]::Normal
            } catch {}

            # 2. Try standard deletion first
            try {
                Remove-Item -LiteralPath $resolved -Recurse -Force -ErrorAction Stop
                Write-Host "[OK] Deleted: $resolved" -ForegroundColor Green
                continue
            } catch {}

            # 3. Find locking processes via Windows Restart Manager
            $pids = [FileUnlocker]::GetLockingProcessIds($resolved)
            if ($pids.Count -gt 0) {
                Write-Host "[LOCKED] File is locked by active process(es):" -ForegroundColor Yellow
                $procs = @()
                foreach ($id in $pids) {
                    $p = Get-Process -Id $id -ErrorAction SilentlyContinue
                    if ($p) {
                        $procs += $p
                        Write-Host "   - $($p.ProcessName) (PID: $($p.Id))" -ForegroundColor Cyan
                    }
                }

                $shouldKill = $Kill.IsPresent
                if (-not $shouldKill -and [Environment]::UserInteractive) {
                    $ans = Read-Host "Kill locking process(es) and delete? (y/n)"
                    if ($ans -match '^(?i)y') {
                        $shouldKill = $true
                    }
                }

                if ($shouldKill) {
                    foreach ($p in $procs) {
                        try {
                            Stop-Process -Id $p.Id -Force -ErrorAction Stop
                            Write-Host "   Killed $($p.ProcessName) (PID: $($p.Id))" -ForegroundColor Green
                        } catch {
                            if (Get-Command gsudo -ErrorAction SilentlyContinue) {
                                gsudo taskkill /F /PID $p.Id 2>$null | Out-Null
                            }
                        }
                    }
                    Start-Sleep -Milliseconds 250
                    try {
                        Remove-Item -LiteralPath $resolved -Recurse -Force -ErrorAction Stop
                        Write-Host "[OK] Deleted after unlocking: $resolved" -ForegroundColor Green
                        continue
                    } catch {}
                }
            }

            # 4. Take ownership and reset permissions if access is denied
            try {
                if ($isDir) {
                    takeown /f "$resolved" /r /d y 2>$null | Out-Null
                    icacls "$resolved" /grant:r "$($env:USERNAME):(OI)(CI)F" /c /t /q 2>$null | Out-Null
                } else {
                    takeown /f "$resolved" /d y 2>$null | Out-Null
                    icacls "$resolved" /grant:r "$($env:USERNAME):F" /c /q 2>$null | Out-Null
                }

                Remove-Item -LiteralPath $resolved -Recurse -Force -ErrorAction Stop
                Write-Host "[OK] Deleted after taking ownership: $resolved" -ForegroundColor Green
                continue
            } catch {
                # Try with gsudo if available
                if (Get-Command gsudo -ErrorAction SilentlyContinue) {
                    Write-Host "Attempting deletion with gsudo..." -ForegroundColor Cyan
                    if ($isDir) {
                        gsudo cmd /c "takeown /f `"$resolved`" /r /d y && icacls `"$resolved`" /grant:r `"$env:USERNAME`":(OI)(CI)F /t /c /q && rd /s /q `"$resolved`"" 2>$null
                    } else {
                        gsudo cmd /c "takeown /f `"$resolved`" /d y && icacls `"$resolved`" /grant:r `"$env:USERNAME`":F /c /q && del /f /q /a `"$resolved`"" 2>$null
                    }

                    if (-not (Test-Path -LiteralPath $resolved)) {
                        Write-Host "[OK] Deleted with elevated privileges: $resolved" -ForegroundColor Green
                        continue
                    }
                }
            }

            # 5. If still locked (kernel driver / system service), schedule delete on reboot
            Write-Host "[SCHEDULED] File is locked by a Windows kernel/system component." -ForegroundColor Magenta
            [FileUnlocker]::MoveFileEx($resolved, $null, [FileUnlocker]::MOVEFILE_DELAY_UNTIL_REBOOT)
            Write-Host "[OK] Scheduled for deletion on next reboot: $resolved" -ForegroundColor Green
        }
    }
}

# Run gitset on startup to auto-detect if opened in a git repo
gitset
