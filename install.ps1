# Install g3rm0n for the current user, on Windows 10 or 11 (no administrator rights).
#
#   irm https://raw.githubusercontent.com/iamgerwin/g3rm0n/main/install.ps1 | iex
#   .\install.cmd                    from an unpacked release or a clone
#   .\install.cmd -Version 0.1.8     install a specific release
#   .\install.cmd -From DIR          install from an unpacked release or checkout, offline
#   .\install.cmd -Uninstall         remove g3rm0n (your config is kept)
#
# The same installer as install.sh, for PowerShell and Command Prompt. Only the files
# g3rm0n needs at run time are installed (see Get-RuntimeFiles), with just the Windows
# backend: no Linux or macOS backend, no shell completions, no tests or docs.
#
# g3rm0n runs in the bash of Git for Windows. When that is missing, the installer says
# so and asks before installing it with winget; nothing is installed unasked.
#
# This script must keep working in Windows PowerShell 5.1, the version every Windows
# 10 and 11 has, and must stay plain ASCII (5.1 reads a script without a byte order
# mark in the system code page).
param(
  [string]$Version = '',
  [string]$From = '',
  [string]$GitRoot = '',
  [switch]$Uninstall,
  [switch]$Yes,
  [switch]$NoDeps,
  [switch]$NoPath,
  [switch]$Help
)

$Repo = 'iamgerwin/g3rm0n'
$MinVersion = '0.2.0'   # the first release with a Windows backend

function Say($text) { Write-Host "  $text" }

function Show-Usage {
  @'
Install g3rm0n for the current user, on Windows 10 or 11 (no administrator rights).

  irm https://raw.githubusercontent.com/iamgerwin/g3rm0n/main/install.ps1 | iex
  .\install.cmd                    from an unpacked release or a clone
  .\install.cmd -Version 0.1.8     install a specific release
  .\install.cmd -From DIR          install from an unpacked release or checkout, offline
  .\install.cmd -Uninstall         remove g3rm0n (your config is kept)

Options
  -Yes          install what is missing (Git for Windows, jq) with winget, without asking
  -NoDeps       never install anything but g3rm0n; say what is missing instead
  -NoPath       leave your PATH as it is
  -GitRoot DIR  where Git for Windows is, when the installer does not find it

Piped into iex, options come from the environment instead: G3_INSTALL_VERSION,
G3_INSTALL_YES=1, G3_INSTALL_NO_DEPS=1, G3_INSTALL_NO_PATH=1, G3_INSTALL_GIT_ROOT.
'@ | Write-Host
}

# ---- where things go ----------------------------------------------------------------

function Get-ShareDir {
  if ($env:G3RM0N_INSTALL_DIR) { return $env:G3RM0N_INSTALL_DIR }
  $base = $env:LOCALAPPDATA
  if (-not $base) { $base = Join-Path $env:USERPROFILE 'AppData\Local' }
  return (Join-Path $base 'g3rm0n')
}

function Get-BinDir($share) {
  if ($env:G3RM0N_BIN_DIR) { return $env:G3RM0N_BIN_DIR }
  return (Join-Path $share 'bin')
}

# The run-time file set, relative to a source tree. Tests, docs, rules, CI, maintainer
# scripts, the installers, the completions (bash, zsh and fish: none of them is the
# shell of Command Prompt or PowerShell) and the other backends are never installed.
function Get-RuntimeFiles($tree) {
  $files = @('g3rm0n', 'LICENSE', 'lib\platform\windows.sh')
  foreach ($f in @(Get-ChildItem -LiteralPath (Join-Path $tree 'lib') -Filter '*.sh' -File)) { $files += ('lib\' + $f.Name) }
  return $files
}

# ---- Git for Windows (its bash runs g3rm0n) and jq (the AI panels) ----------------------

function Get-GitRoots {
  $roots = @()
  foreach ($key in 'HKLM:\SOFTWARE\GitForWindows', 'HKCU:\SOFTWARE\GitForWindows', 'HKLM:\SOFTWARE\WOW6432Node\GitForWindows') {
    try { $p = (Get-ItemProperty -Path $key -ErrorAction Stop).InstallPath; if ($p) { $roots += $p } } catch {}
  }
  if ($env:ProgramFiles) { $roots += (Join-Path $env:ProgramFiles 'Git') }
  if (${env:ProgramFiles(x86)}) { $roots += (Join-Path ${env:ProgramFiles(x86)} 'Git') }
  if ($env:LOCALAPPDATA) { $roots += (Join-Path $env:LOCALAPPDATA 'Programs\Git') }
  # a portable or package-manager copy: git.exe is in <root>\cmd or <root>\bin
  $git = Get-Command git.exe -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($git) { $roots += (Split-Path -Parent (Split-Path -Parent $git.Source)) }
  return $roots
}

function Find-Bash($gitRoot) { # -> path of Git for Windows' bash.exe, or $null
  $roots = @()
  if ($gitRoot) { $roots = @($gitRoot) } else { $roots = @(Get-GitRoots) }
  foreach ($r in $roots) {
    if (-not $r) { continue }
    $b = Join-Path $r 'bin\bash.exe'
    if (Test-Path -LiteralPath $b) { return $b }
  }
  return $null
}

function Get-BashMajor($bash) { # "GNU bash, version 5.2.37(1)-release (x86_64-pc-msys)" -> 5
  # (asked with --version: Windows PowerShell 5.1 garbles quotes inside an argument)
  try {
    $first = "$(@(& $bash --version 2>$null)[0])"
    if ($first -match 'version ([0-9]+)\.') { return [int]$Matches[1] }
  } catch {}
  return 0
}

function Test-Interactive {
  try { return ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected) } catch { return $false }
}

function Confirm-Install($question, $defaultYes) { # asks; -Yes answers yes, a script answers no
  if ($script:OptYes) { return $true }
  if (-not (Test-Interactive)) { return $false }
  $hint = '[y/N]'; if ($defaultYes) { $hint = '[Y/n]' }
  $answer = (Read-Host "  $question $hint").Trim()
  if ($answer -eq '') { return [bool]$defaultYes }
  return ($answer -match '^(y|yes)$')
}

function Install-WithWinget($id, $name) { # -> $true when winget reports success
  if (-not (Get-Command winget.exe -ErrorAction SilentlyContinue)) {
    Say "winget is not on this PC, so $name cannot be installed from here."
    return $false
  }
  Say "Installing $name with winget"
  & winget.exe install --id $id -e --source winget --accept-package-agreements --accept-source-agreements | Out-Host
  return ($LASTEXITCODE -eq 0)
}

function Resolve-Bash { # -> bash.exe, installing Git for Windows first when asked to
  $bash = Find-Bash $script:OptGitRoot
  if (-not $bash -and $script:OptGitRoot) { throw "no Git for Windows in $($script:OptGitRoot) (bin\bash.exe is missing)" }
  if (-not $bash) {
    $how = 'Install it with:  winget install --id Git.Git -e   (or from https://git-scm.com/download/win), then run this installer again.'
    if ($script:OptNoDeps) { throw "g3rm0n runs in the bash of Git for Windows, which was not found. $how" }
    Say 'g3rm0n runs in the bash of Git for Windows, which was not found on this PC.'
    if (-not (Confirm-Install 'Install Git for Windows now, with winget?' $true)) { throw "Git for Windows is required. $how" }
    if (-not (Install-WithWinget 'Git.Git' 'Git for Windows')) { throw "Git for Windows could not be installed. $how" }
    $bash = Find-Bash ''
    if (-not $bash) { throw 'Git for Windows was installed, but its bash was not found. Open a new terminal and run this installer again.' }
  }
  $major = Get-BashMajor $bash
  if ($major -lt 5) { throw "g3rm0n needs bash 5 or newer; $bash is older. Update Git for Windows:  winget upgrade --id Git.Git -e" }
  return $bash
}

function Resolve-Jq($bash) { # jq is optional: it enables the AI panels
  $has = [bool](Get-Command jq.exe -ErrorAction SilentlyContinue)
  if (-not $has) { try { & $bash -c 'command -v jq' *> $null; $has = ($LASTEXITCODE -eq 0) } catch {} }
  if ($has) { return }
  $how = 'Optional: winget install --id jqlang.jq -e, to enable the AI panels.'
  if ($script:OptNoDeps) { Say $how; return }
  if (Confirm-Install 'Optional: jq enables the AI panels. Install it now, with winget?' $false) {
    if (-not (Install-WithWinget 'jqlang.jq' 'jq')) { Say $how }
  } else { Say $how }
}

# ---- getting a release ---------------------------------------------------------------

function Get-LatestVersion { # -> the newest release's version, e.g. 0.2.0, or ''
  $v = ''
  # the releases/latest page redirects to .../releases/tag/vX.Y.Z; unlike the API it
  # has no per-IP rate limit, which shared networks and CI machines run into
  try {
    $req = [Net.WebRequest]::Create("https://github.com/$Repo/releases/latest")
    $req.AllowAutoRedirect = $false; $req.Method = 'HEAD'; $req.UserAgent = 'g3rm0n-install'
    $resp = $req.GetResponse(); $loc = "$($resp.Headers['Location'])"; $resp.Close()
    if ($loc -match '/releases/tag/v?([0-9]+\.[0-9]+\.[0-9]+)$') { $v = $Matches[1] }
  } catch {}
  if (-not $v) {
    try {
      $tag = "$((Invoke-RestMethod -UseBasicParsing -Uri "https://api.github.com/repos/$Repo/releases/latest" -Headers @{ 'User-Agent' = 'g3rm0n-install' }).tag_name)"
      if ($tag -match '^v?([0-9]+\.[0-9]+\.[0-9]+)$') { $v = $Matches[1] }
    } catch {}
  }
  return $v
}

function Get-Release($version, $tmp) { # downloads and unpacks a release -> its source tree
  $zip = Join-Path $tmp 'g3rm0n.zip'
  try { Invoke-WebRequest -UseBasicParsing -Uri "https://github.com/$Repo/archive/refs/tags/v$version.zip" -OutFile $zip }
  catch { throw "could not download g3rm0n v$version (see https://github.com/$Repo/releases): $($_.Exception.Message)" }
  Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $tmp 'x') -Force
  $tree = @(Get-ChildItem -LiteralPath (Join-Path $tmp 'x') -Directory)[0]
  if (-not $tree -or -not (Test-Path -LiteralPath (Join-Path $tree.FullName 'g3rm0n'))) { throw 'the download did not contain g3rm0n' }
  return $tree.FullName
}

# ---- installing -----------------------------------------------------------------------

function Write-Launchers($into, $bin, $share, $bash) { # written into $into, which becomes $bin
  New-Item -ItemType Directory -Force -Path $into | Out-Null
  # the launchers find g3rm0n from their own place (one folder up) whenever they are
  # in its bin folder, so no path with your user name in it has to be written down
  $beside = Test-SamePath $bin (Join-Path $share 'bin')
  $self = 'set "G3_SELF=' + (Join-Path $share 'g3rm0n') + '"'
  $posix = '"' + ($share -replace '\\', '/') + '/g3rm0n"'
  if ($beside) {
    $self = 'set "G3_SELF=%~dp0..\g3rm0n"'
    $posix = '"$(dirname "${BASH_SOURCE[0]}")/../g3rm0n"'
  }
  # for Command Prompt and PowerShell: g3rm0n.cmd runs g3rm0n in Git for Windows' bash.
  # bash takes the script's path with forward slashes; G3_USER_SHELL makes g3rm0n's
  # hints say `setx`, which both Command Prompt and PowerShell understand.
  $cmd = @(
    '@echo off',
    'rem g3rm0n launcher, written by install.ps1: runs g3rm0n in the bash of Git for Windows.',
    'setlocal',
    ('set "G3_BASH=' + $bash + '"'),
    'if not exist "%G3_BASH%" goto nobash',
    $self,
    'set "G3_SELF=%G3_SELF:\=/%"',
    'if not defined G3_USER_SHELL set "G3_USER_SHELL=windows"',
    '"%G3_BASH%" "%G3_SELF%" %*',
    'exit /b %ERRORLEVEL%',
    ':nobash',
    'echo g3rm0n: Git for Windows was not found at "%G3_BASH%". Run the g3rm0n installer again. 1>&2',
    'exit /b 1'
  )
  # Command Prompt reads a .cmd file in the console's code page (matters for a path
  # with a non-English name in it)
  $oem = [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage)
  [IO.File]::WriteAllText((Join-Path $into 'g3rm0n.cmd'), (($cmd -join "`r`n") + "`r`n"), $oem)
  # for Git Bash, which does not run .cmd files by their bare name
  $sh = "#!/usr/bin/env bash`n# g3rm0n launcher for Git Bash, written by install.ps1`nexec $posix `"`$@`"`n"
  [IO.File]::WriteAllText((Join-Path $into 'g3rm0n'), $sh, (New-Object Text.UTF8Encoding($false)))
}

function Install-Runtime($tree, $share, $bin, $bash) { # $share ends up holding exactly the run-time files
  if (-not (Test-Path -LiteralPath (Join-Path $tree 'g3rm0n')) -or -not (Test-Path -LiteralPath (Join-Path $tree 'lib\core.sh'))) {
    throw "$tree is not a g3rm0n release"
  }
  if (-not (Test-Path -LiteralPath (Join-Path $tree 'lib\platform\windows.sh'))) {
    throw "this g3rm0n release has no Windows support; Windows needs $MinVersion or newer"
  }
  $parent = Split-Path -Parent $share
  New-Item -ItemType Directory -Force -Path $parent | Out-Null
  # staged next to the install folder and swapped in, so an update never leaves files
  # from an older layout behind
  $stage = Join-Path $parent ('.g3rm0n.' + [IO.Path]::GetRandomFileName())
  try {
    foreach ($f in (Get-RuntimeFiles $tree)) {
      $src = Join-Path $tree $f
      if (-not (Test-Path -LiteralPath $src)) { throw "the release is missing $f" }
      $dst = Join-Path $stage $f
      New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
      Copy-Item -LiteralPath $src -Destination $dst -Force
    }
    $stageBin = Join-Path $stage 'bin'
    if ($bin -ne (Join-Path $share 'bin')) { $stageBin = $bin }
    Write-Launchers $stageBin $bin $share $bash
    if (Test-Path -LiteralPath $share) {
      try { Remove-Item -LiteralPath $share -Recurse -Force -ErrorAction Stop }
      catch { throw "could not replace $share (is g3rm0n running? close it and run the installer again): $($_.Exception.Message)" }
    }
    Move-Item -LiteralPath $stage -Destination $share
  } finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
  }
}

# ---- your PATH (the user's own, never the system's) --------------------------------------
# The value is read and written unexpanded, in its own registry type, so entries such
# as %USERPROFILE%\bin stay as you wrote them.

function Get-UserPath {
  $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
  if (-not $key) { return '' }
  try { return "$($key.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames))" } finally { $key.Close() }
}

function Set-UserPath($value) {
  $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Environment')
  try {
    $kind = [Microsoft.Win32.RegistryValueKind]::ExpandString
    if ($key.GetValueNames() -contains 'Path') { $kind = $key.GetValueKind('Path') }
    $key.SetValue('Path', $value, $kind)
  } finally { $key.Close() }
  # tells Explorer and new terminals that the environment changed (the variable itself
  # never exists: setting it to nothing only sends the notice)
  try { [Environment]::SetEnvironmentVariable('G3RM0N_PATH_NOTICE', $null, 'User') } catch {}
}

function Test-SamePath($a, $b) { return ($a.TrimEnd('\') -ieq $b.TrimEnd('\')) }

function Test-PathEntry($entry, $dir) { return ($entry -ne '' -and (Test-SamePath ([Environment]::ExpandEnvironmentVariables($entry)) $dir)) }

# Both edits change nothing but the one entry, so uninstalling gives back the PATH
# exactly as it was, a trailing ";" included.
function Add-UserPath($dir) { # -> $true when it was added
  $raw = Get-UserPath
  foreach ($p in @($raw -split ';')) { if (Test-PathEntry $p $dir) { return $false } }
  if ($raw -eq '') { Set-UserPath $dir }
  elseif ($raw.EndsWith(';')) { Set-UserPath ($raw + $dir + ';') }
  else { Set-UserPath ($raw + ';' + $dir) }
  return $true
}

function Remove-UserPath($dir) {
  $parts = @((Get-UserPath) -split ';')
  $keep = @($parts | Where-Object { -not (Test-PathEntry $_ $dir) })
  if ($keep.Count -ne $parts.Count) { Set-UserPath ($keep -join ';') }
}

# ---- the steps ------------------------------------------------------------------------

function Invoke-Uninstall($share, $bin) {
  if (Test-Path -LiteralPath $bin) { Remove-Item -LiteralPath $bin -Recurse -Force -ErrorAction SilentlyContinue }
  if (Test-Path -LiteralPath $share) {
    try { Remove-Item -LiteralPath $share -Recurse -Force -ErrorAction Stop }
    catch { throw "could not remove $share (is g3rm0n running? close it and try again): $($_.Exception.Message)" }
  }
  if (-not $script:OptNoPath) { Remove-UserPath $bin }
  Say "g3rm0n removed. Config kept in $(Join-Path $env:USERPROFILE '.config\g3rm0n'), folds in $(Join-Path $env:USERPROFILE '.local\state\g3rm0n')"
}

function Invoke-Install($share, $bin) {
  if ([Environment]::OSVersion.Version.Major -lt 10) { throw 'g3rm0n needs Windows 10 or 11' }
  $bash = Resolve-Bash

  # A checkout is only used when this script runs from a file inside one. Piped into
  # iex there is no file, so the current folder is never installed by accident.
  $here = ''
  if ($PSScriptRoot -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'g3rm0n')) -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'lib\core.sh'))) { $here = $PSScriptRoot }

  if ($script:OptFrom) {
    if (-not (Test-Path -LiteralPath $script:OptFrom -PathType Container)) { throw "-From needs a folder, e.g. -From .\g3rm0n-$MinVersion" }
    $tree = (Resolve-Path -LiteralPath $script:OptFrom).Path
    Say "Installing from $tree"
    Install-Runtime $tree $share $bin $bash
  } elseif (-not $script:OptVersion -and $here) {
    # (install.sh links a checkout; Windows needs special rights for links, so it is copied)
    Say "Installing from $here"
    Install-Runtime $here $share $bin $bash
  } else {
    $version = $script:OptVersion
    if (-not $version) {
      $version = Get-LatestVersion
      if (-not $version) { throw "could not find the latest release; pick one with -Version (see https://github.com/$Repo/releases)" }
    }
    $version = $version -replace '^v', ''
    if ($version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { throw "-Version needs a value such as $MinVersion, got '$version'" }
    if ([version]$version -lt [version]$MinVersion) { throw "g3rm0n v$version has no Windows support; Windows needs $MinVersion or newer" }
    Say "Downloading g3rm0n v$version"
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('g3rm0n-install-' + [IO.Path]::GetRandomFileName())
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    try { Install-Runtime (Get-Release $version $tmp) $share $bin $bash }
    finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
  }
  Say "Installed $share"

  if ($script:OptNoPath) {
    Say "Run it as: $(Join-Path $bin 'g3rm0n.cmd')   (your PATH was left as it is)"
  } else {
    if (Add-UserPath $bin) { Say "Added $bin to your PATH. Open a new terminal to use it everywhere." }
    # this PowerShell window can use it right away
    $now = @($env:Path -split ';' | Where-Object { $_ -ne '' -and (Test-SamePath $_ $bin) })
    if ($now.Count -eq 0) { $env:Path = $env:Path.TrimEnd(';') + ';' + $bin }
  }
  Resolve-Jq $bash
  Say "Using bash from $bash"
  Say 'Run: g3rm0n        (or g3rm0n setup to choose what it shows)'
}

function Invoke-Main {
  # piped into iex there are no parameters: the environment carries the options
  $script:OptVersion = $Version; if (-not $script:OptVersion) { $script:OptVersion = "$env:G3_INSTALL_VERSION" }
  $script:OptGitRoot = $GitRoot; if (-not $script:OptGitRoot) { $script:OptGitRoot = "$env:G3_INSTALL_GIT_ROOT" }
  $script:OptFrom = $From
  $script:OptYes = ($Yes -or $env:G3_INSTALL_YES -eq '1')
  $script:OptNoDeps = ($NoDeps -or $env:G3_INSTALL_NO_DEPS -eq '1')
  $script:OptNoPath = ($NoPath -or $env:G3_INSTALL_NO_PATH -eq '1')
  if ($Help) { Show-Usage; return }
  try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch {}
  $share = Get-ShareDir
  $bin = Get-BinDir $share
  if ($Uninstall) { Invoke-Uninstall $share $bin } else { Invoke-Install $share $bin }
}

$oldProgress = $ProgressPreference
$ProgressPreference = 'SilentlyContinue'   # the progress bar makes downloads many times slower in 5.1
$failed = $false
try { Invoke-Main }
catch { $failed = $true; [Console]::Error.WriteLine("install: $($_.Exception.Message)") }
finally { $ProgressPreference = $oldProgress }
# Run from a file, a failure is an exit code. Piped into iex, `exit` would close the
# window the command was typed in, so the message above is all there is.
if ($failed -and $PSCommandPath) { exit 1 }
