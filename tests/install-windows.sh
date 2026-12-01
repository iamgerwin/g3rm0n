#!/usr/bin/env bash
# Tests for the Windows installer (install.ps1, install.cmd).
#   1. what can be checked on any machine: the installers' own shape
#   2. on Windows (Git Bash): a real install into a temp folder, from this checkout,
#      then the launchers, an update, missing Git for Windows, and uninstall
#   3. in CI on Windows only: the user's PATH, and a download from GitHub
# Nothing outside a temp directory is touched, except in part 3 (CI machines only).
set -uo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=tests/lib/common.sh
source "$root/tests/lib/common.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

pass=0 fail=0 skip=0
check() { # description command...
  local desc=$1; shift
  if "$@" >/dev/null 2>&1; then pass=$(( pass + 1 )); printf '  ok    %s\n' "$desc"
  else fail=$(( fail + 1 )); printf '  FAIL  %s\n' "$desc"; show_on_fail "${out:-}"; fi
}
skipped() { skip=$(( skip + 1 )); printf '  skip  %s\n' "$1"; }
contains() { grep -qF -- "$2" <<<"$1"; }
lacks()    { ! grep -qF -- "$2" <<<"$1"; }
# line endings are counted in bytes: grep drops carriage returns in Git for Windows
crs()        { tr -cd '\r' <"$1" | wc -c | tr -d ' '; }
ends_lf()    { (( $(crs "$1") == 0 )); }
ends_crlf()  { (( $(crs "$1") == $(wc -l <"$1") && $(crs "$1") > 0 )); }

echo "g3rm0n Windows installer tests"

# ---- 1. the installers themselves (any machine) ---------------------------------------
ps1=$root/install.ps1 cmd=$root/install.cmd
# Windows PowerShell 5.1 reads a script without a byte order mark in the system code page
check "install.ps1 is plain ASCII"            bash -c "! LC_ALL=C grep -q '[^ -~]' '$ps1'"
check "install.ps1 has no carriage returns"   ends_lf "$ps1"
check "install.cmd ends its lines with CRLF"  ends_crlf "$cmd"
check "install.cmd runs the install.ps1 beside it" grep -qF -- '-File "%~dp0install.ps1" %*' "$cmd"
# shellcheck disable=SC2016  # PowerShell source, not expanded here
for o in Version From GitRoot Uninstall Yes NoDeps NoPath Help; do
  check "option -$o is a parameter"           grep -qE "\\[(string|switch)\\]\\\$$o\\b" "$ps1"
done
for o in -Version -From -Uninstall -Yes -NoDeps -NoPath -GitRoot; do
  check "option $o is in the installer's help" bash -c "sed -n \"/^function Show-Usage/,/^}/p\" '$ps1' | grep -qF -- '$o'"
done
# (`exit` would close the window the command was typed in; only a run from a file may)
check "piped into iex it never calls exit"    bash -c "(( \$(grep -cE '(^|[;{] *)exit( |\$)' '$ps1') == 1 )) && grep -qF 'if (\$failed -and \$PSCommandPath) { exit 1 }' '$ps1'"
# shellcheck disable=SC2016
check "only the Windows backend is in the run-time set" bash -c "sed -n '/^function Get-RuntimeFiles/,/^}/p' '$ps1' | grep -q 'platform.windows.sh' && ! sed -n '/^function Get-RuntimeFiles/,/^}/p' '$ps1' | grep -qE 'linux|darwin|completions'"
min=$(sed -n "s/^\\\$MinVersion = '\\([0-9.]*\\)'.*/\\1/p" "$ps1")
check "the first Windows release is named"    test -n "$min"
out=$(env -i PATH="$PATH" HOME="$tmp" bash "$root/install.sh" 2>&1 <<<"" || true)
case $(uname -s) in
  MINGW*|MSYS*) check "install.sh points Windows to install.ps1" contains "$out" "install.ps1 | iex" ;;
  *) check "install.sh names Windows too"     grep -qF 'install from PowerShell:  irm' "$root/install.sh" ;;
esac

case $(uname -s) in
  MINGW*|MSYS*) ;;
  *) skipped "the install itself: needs Windows (CI runs it on Windows 2022 and 2025)"
     printf '\n%d passed, %d failed, %d skipped\n' "$pass" "$fail" "$skip"
     (( fail == 0 )); exit ;;
esac

# ---- 2. a real install, into a temp folder ------------------------------------------------
w() { cygpath -w "$1"; }
share=$tmp/local/g3rm0n
mkdir -p "$tmp/local" "$tmp/profile"
# the installer's own environment: its install folder under a temp LOCALAPPDATA
inst() { LOCALAPPDATA=$(w "$tmp/local") MSYS_NO_PATHCONV=1 powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "$(w "$ps1")" "$@" 2>&1 </dev/null | tr -d '\r'; }
ver=$(sed -n 's/^G3_VERSION="\(.*\)"$/\1/p' "$root/lib/core.sh")

out=$(inst -From "$(w "$root")" -NoPath -NoDeps)
check "install -From succeeds"                test -f "$share/g3rm0n"
check "it says where it installed"            contains "$out" "Installed"
expected=$( { printf '%s\n' g3rm0n LICENSE lib/platform/windows.sh bin/g3rm0n bin/g3rm0n.cmd
              (cd "$root" && ls lib/*.sh); } | sort)
actual=$(cd "$share" && find . -type f | sed 's|^\./||' | sort)
out="expected:"$'\n'"$expected"$'\n'"actual:"$'\n'"$actual"
check "installs exactly the run-time files"   test "$actual" = "$expected"
for other in linux darwin; do
  check "no $other backend installed"         test ! -e "$share/lib/platform/$other.sh"
done
for d in tests rules scripts learnings completions .github .githooks .claude; do
  check "no $d/ installed"                    test ! -e "$share/$d"
done
check "no installers or docs installed"       bash -c "! ls '$share'/install.* '$share'/*.md 2>/dev/null"
check "the installed files keep LF endings"   bash -c "$(declare -f crs ends_lf); ends_lf '$share/g3rm0n' && ends_lf '$share/lib/core.sh' && ends_lf '$share/bin/g3rm0n'"
check "the .cmd launcher has CRLF endings"    ends_crlf "$share/bin/g3rm0n.cmd"
check "the launchers carry no user folder"    bash -c "! grep -qiF 'local' '$share/bin/g3rm0n' && ! grep -iF 'G3_SELF=' '$share/bin/g3rm0n.cmd' | grep -qiF 'local'"

# ---- the installed copy works from each shell ---------------------------------------------
launcher=$(w "$share/bin/g3rm0n.cmd")
out=$(MSYS_NO_PATHCONV=1 cmd.exe /d /c "$launcher" version 2>&1 | tr -d '\r')
check "Command Prompt: g3rm0n version"        test "$out" = "g3rm0n $ver"
out=$(MSYS_NO_PATHCONV=1 powershell.exe -NoLogo -NoProfile -Command "& '$launcher' version" 2>&1 | tr -d '\r')
check "PowerShell: g3rm0n version"            test "$out" = "g3rm0n $ver"
out=$("$share/bin/g3rm0n" version 2>&1)
check "Git Bash: g3rm0n version"              test "$out" = "g3rm0n $ver"
out=$(MSYS_NO_PATHCONV=1 cmd.exe /d /c "$launcher" --once --no-ai 2>&1 | tr -d '\r')
check "Command Prompt: the dashboard draws"   contains "$out" "◉ CPU"
check "Command Prompt: it is the Windows backend" bash -c "grep -qE '^[A-Z]: +' <<<\"\$1\"" _ "$out"
out=$(MSYS_NO_PATHCONV=1 cmd.exe /d /c "$launcher" --nope 2>&1; echo "code=$?")
check "the launcher passes the exit code on"  contains "$out" "code=2"
out=$(MSYS_NO_PATHCONV=1 cmd.exe /d /c "$launcher" setup --show 2>&1 | tr -d '\r')
check "hints are written for Windows shells"  contains "$out" "setx NAME"
out=$(G3_PLATFORM=linux "$share/bin/g3rm0n" --once 2>&1)
check "a missing backend is explained"        contains "$out" "has no linux support"

# ---- update: nothing from an older layout is left behind -------------------------------------
mkdir -p "$share/lib/old"; echo stale >"$share/lib/old/gone.sh"; echo stale >"$share/stale.txt"
out=$(inst -From "$(w "$root")" -NoPath -NoDeps)
check "update removes files of an older layout" bash -c "[[ ! -e '$share/stale.txt' && ! -e '$share/lib/old' ]]"
check "update leaves no staging folder"       bash -c "! ls -d '$tmp'/local/.g3rm0n.* 2>/dev/null"
check "update still runs"                     bash -c "'$share/bin/g3rm0n' version | grep -qx 'g3rm0n $ver'"

# ---- what the installer refuses, and how it says so -------------------------------------------
out=$(inst -From "$(w "$root")" -NoPath -NoDeps -GitRoot "$(w "$tmp/nogit")"; echo "code=${PIPESTATUS[0]}")
check "no Git for Windows there: says so"     contains "$out" "no Git for Windows in"
mkdir -p "$tmp/old/lib/platform"; cp "$root/g3rm0n" "$root/LICENSE" "$tmp/old/"; cp "$root"/lib/*.sh "$tmp/old/lib/"; cp "$root/lib/platform/linux.sh" "$tmp/old/lib/platform/"
out=$(inst -From "$(w "$tmp/old")" -NoPath -NoDeps)
check "a release without a Windows backend is refused" contains "$out" "has no Windows support"
check "... and the working install is untouched" bash -c "'$share/bin/g3rm0n' version | grep -qx 'g3rm0n $ver'"
out=$(inst -Version 0.1.8 -NoPath -NoDeps)
check "an older version: says which one Windows needs" contains "$out" "Windows needs $min or newer"
out=$(inst -From "$(w "$tmp/missing")" -NoPath -NoDeps)
check "-From needs a folder"                  contains "$out" "-From needs a folder"
out=$(inst -Help)
check "-Help prints the options"              contains "$out" "-Uninstall"
out=$(MSYS_NO_PATHCONV=1 LOCALAPPDATA=$(w "$tmp/local") cmd.exe /d /c "$(w "$cmd")" -Help 2>&1 | tr -d '\r')
check "install.cmd passes options to install.ps1" contains "$out" "-Uninstall"

# ---- uninstall ------------------------------------------------------------------------------
out=$(inst -Uninstall -NoPath)
check "uninstall removes the install folder"  test ! -e "$share"
check "uninstall says the config is kept"     contains "$out" "Config kept"

# ---- 3. CI only: the user's PATH, and a download ---------------------------------------------
if [[ -n ${CI:-} ]]; then
  # shellcheck disable=SC2016  # PowerShell, not expanded here
  userpath() { MSYS_NO_PATHCONV=1 powershell.exe -NoLogo -NoProfile -Command '[Microsoft.Win32.Registry]::CurrentUser.OpenSubKey("Environment").GetValue("Path", "", "DoNotExpandEnvironmentNames")' | tr -d '\r'; }
  before=$(userpath)
  out=$(inst -From "$(w "$root")" -NoDeps)
  bindir=$(w "$share/bin")
  check "PATH: the bin folder is added to the user's PATH" contains "$(userpath)" "$bindir"
  check "PATH: the installer says so"         contains "$out" "to your PATH"
  check "PATH: what was there is kept, as written" bash -c "[[ \"\$1\" == \"\$2\"* ]]" _ "$(userpath)" "${before%;}"
  out=$(inst -From "$(w "$root")" -NoDeps)
  check "PATH: installing again adds it once" bash -c "(( \$(grep -oF -- \"\$2\" <<<\"\$1\" | wc -l) == 1 ))" _ "$(userpath)" "$bindir"
  # a new process, as a new terminal would be, finds g3rm0n by name
  # shellcheck disable=SC2016
  out=$(MSYS_NO_PATHCONV=1 powershell.exe -NoLogo -NoProfile -Command '$env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [Environment]::GetEnvironmentVariable("Path", "User"); cmd.exe /d /c "g3rm0n version"' 2>&1 | tr -d '\r')
  check "PATH: a new terminal finds g3rm0n"   test "$out" = "g3rm0n $ver"
  inst -Uninstall >/dev/null
  out="before: $before"$'\n'"after:  $(userpath)"
  check "PATH: uninstall gives back the PATH exactly as it was" test "$(userpath)" = "$before"
  # the download path, against a real release: the newest one, when it supports Windows
  # shellcheck disable=SC2016
  latest=$(curl -fsSLI -o /dev/null -w '%{url_effective}' https://github.com/iamgerwin/g3rm0n/releases/latest 2>/dev/null); latest=${latest##*/v}
  # (run from a copy outside the checkout, as a downloaded installer is: beside a
  # checkout it installs that checkout)
  mkdir -p "$tmp/dl"; cp "$ps1" "$tmp/dl/install.ps1"
  out=$(LOCALAPPDATA=$(w "$tmp/local") MSYS_NO_PATHCONV=1 powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -File "$(w "$tmp/dl/install.ps1")" -NoPath -NoDeps 2>&1 </dev/null | tr -d '\r')
  if [[ $(printf '%s\n%s\n' "$min" "$latest" | sort -V | head -n1) == "$min" ]]; then
    check "download: the latest release installs" bash -c "'$share/bin/g3rm0n' version | grep -qx 'g3rm0n $latest'"
    inst -Uninstall -NoPath >/dev/null
  else
    check "download: the latest release ($latest) is found, and is too old for Windows" contains "$out" "g3rm0n v$latest has no Windows support"
  fi
else
  skipped "the user's PATH and a real download: CI only"
fi

printf '\n%d passed, %d failed, %d skipped\n' "$pass" "$fail" "$skip"
(( fail == 0 ))
