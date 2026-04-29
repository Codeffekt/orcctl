# orcctl installer for Windows.
#
# Usage:
#   iwr -useb https://raw.githubusercontent.com/codeffekt/orcctl/main/install.ps1 | iex
#
# Environment / parameter overrides:
#   $env:ORCCTL_VERSION       Release tag (default: latest, e.g. orcctl-v0.4.0)
#   $env:ORCCTL_INSTALL_DIR   Destination dir (default: $env:LOCALAPPDATA\orcctl\bin)
#   $env:ORCCTL_REPO          GitHub repo (default: codeffekt/orcctl)

$ErrorActionPreference = 'Stop'

function Fail($msg) {
    Write-Host "orcctl-install: $msg" -ForegroundColor Red
    exit 1
}

# Resolve config.
$Repo        = if ($env:ORCCTL_REPO)        { $env:ORCCTL_REPO }        else { 'codeffekt/orcctl' }
$Version     = if ($env:ORCCTL_VERSION)     { $env:ORCCTL_VERSION }     else { 'latest' }
$InstallDir  = if ($env:ORCCTL_INSTALL_DIR) { $env:ORCCTL_INSTALL_DIR } else { Join-Path $env:LOCALAPPDATA 'orcctl\bin' }

# Detect arch.
$Arch = $env:PROCESSOR_ARCHITECTURE
if ($Arch -ne 'AMD64') {
    Fail "unsupported architecture: $Arch (supported: AMD64). For ARM64 see project docs."
}
$AssetName = 'orcctl-windows-x64.zip'

# Build URLs.
if ($Version -eq 'latest') {
    $BaseUrl = "https://github.com/$Repo/releases/latest/download"
} else {
    $BaseUrl = "https://github.com/$Repo/releases/download/$Version"
}

$Tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("orcctl-install-" + [guid]::NewGuid().ToString('N').Substring(0,8))
New-Item -ItemType Directory -Path $Tmp | Out-Null

try {
    $ArchivePath = Join-Path $Tmp $AssetName
    $SumsPath    = Join-Path $Tmp 'SHA256SUMS'

    Write-Host "orcctl-install: downloading $AssetName ..."
    Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl/$AssetName" -OutFile $ArchivePath
    Invoke-WebRequest -UseBasicParsing -Uri "$BaseUrl/SHA256SUMS" -OutFile $SumsPath

    # Verify checksum.
    $expectedLine = (Get-Content $SumsPath) | Where-Object { $_ -match "\s$([regex]::Escape($AssetName))$" } | Select-Object -First 1
    if (-not $expectedLine) {
        Fail "no checksum for $AssetName in SHA256SUMS"
    }
    $expected = ($expectedLine -split '\s+')[0].ToLower()
    $actual   = (Get-FileHash -Algorithm SHA256 -Path $ArchivePath).Hash.ToLower()
    if ($actual -ne $expected) {
        Fail "checksum mismatch for $AssetName (expected $expected, got $actual)"
    }

    Write-Host 'orcctl-install: checksum OK'

    # Extract.
    $ExtractDir = Join-Path $Tmp 'extract'
    Expand-Archive -Path $ArchivePath -DestinationPath $ExtractDir -Force
    $ExtractedExe = Join-Path $ExtractDir 'orcctl-windows-x64\orcctl.exe'
    if (-not (Test-Path $ExtractedExe)) {
        Fail "expected binary not found at $ExtractedExe"
    }

    # Install.
    if (-not (Test-Path $InstallDir)) {
        New-Item -ItemType Directory -Path $InstallDir | Out-Null
    }
    $DestExe = Join-Path $InstallDir 'orcctl.exe'
    Move-Item -Force -Path $ExtractedExe -Destination $DestExe

    # Ensure InstallDir is on the user PATH.
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $pathParts = if ($userPath) { $userPath -split ';' } else { @() }
    if ($pathParts -notcontains $InstallDir) {
        $newUserPath = if ($userPath) { "$userPath;$InstallDir" } else { $InstallDir }
        [Environment]::SetEnvironmentVariable('Path', $newUserPath, 'User')
        Write-Host "orcctl-install: added $InstallDir to user PATH (new shells will pick it up)"
    }

    Write-Host "orcctl-install: installed to $DestExe"
    & $DestExe --version
}
finally {
    Remove-Item -Recurse -Force $Tmp -ErrorAction SilentlyContinue
}
