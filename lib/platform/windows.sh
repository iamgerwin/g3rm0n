#!/usr/bin/env bash
# platform/windows.sh — the Windows 10/11 backend: Windows PowerShell, WMI and .NET.
#
# Implements the platform contract documented in ARCHITECTURE.md ("Platforms").
# g3rm0n itself runs in the bash 5 that Git for Windows ships; every reading comes
# from Windows through Windows PowerShell 5.1, which every Windows 10 and 11 has.
# No administrator rights, nothing is installed and nothing is changed.
#
# Starting PowerShell takes about a second, far too long for a frame. So one helper
# (WIN_PS below) runs for as long as the dashboard does and writes a snapshot of the
# machine once a second; each frame reads the last finished snapshot, the way the
# macOS backend reads its background `iostat`. The helper stops when g3rm0n removes
# its "on" file, and by itself if g3rm0n is killed.
#
# What Windows doesn't have, and what is shown instead:
#   load average   the same 1/5/15-minute damped average, of busy threads plus the
#                  processor queue length (what `uptime` counts on Linux)
#   running tasks  processes that used the CPU during the last second
# The helper reads WMI classes and .NET APIs only: their names are the same in every
# display language, unlike performance counter names.

# shellcheck disable=SC2016  # a PowerShell program: "$" is PowerShell's
read -r -d '' WIN_PS <<'POWERSHELL' || true
$ErrorActionPreference = 'SilentlyContinue'
$inv = [Globalization.CultureInfo]::InvariantCulture
[Threading.Thread]::CurrentThread.CurrentCulture = $inv
$utf8 = New-Object Text.UTF8Encoding($false)
function F1($v) { ([double]$v).ToString('0.0', $inv) }
function F2($v) { ([double]$v).ToString('0.00', $inv) }
function Clean($s) { ("$s" -replace '[\t\r\n]+', ' ').Trim() }

function Temps {   # ACPI thermal zones: the only temperatures Windows gives every user
  $seen = 0; $ok = 0
  try {
    foreach ($z in @(Get-CimInstance -ClassName Win32_PerfFormattedData_Counters_ThermalZoneInformation)) {
      $seen++
      $k = 0.0
      try { $k = [double]$z.HighPrecisionTemperature / 10 } catch {}
      if ($k -le 0) { try { $k = [double]$z.Temperature } catch {} }
      $c = $k - 273.15
      if ($c -gt 0 -and $c -lt 130) {
        $name = Clean ("$($z.Name)" -replace '^\\_TZ\.', '')
        if ($name -eq '') { $name = "zone $seen" }
        $kind = 'other'; if ($name -match 'CPU|PKG|PROC') { $kind = 'cpu' }
        "temp`t$kind`t$(F1 $c)`t$name"; $ok++
      }
    }
  } catch {}
  "temp`tnote`t-`tWindows thermal zones: $seen reported, $ok readable"
}

if ($env:G3_WIN_MODE -eq 'sensors') {
  $text = (@(Temps) -join "`n") + "`n"
  $o = [Console]::OpenStandardOutput(); $b = $utf8.GetBytes($text); $o.Write($b, 0, $b.Length); $o.Flush()
  exit 0
}

$out = $env:G3_WIN_OUT; $on = $env:G3_WIN_ON; $parent = $env:G3_WIN_PPID
if (-not $out -or -not $on) { exit 2 }

function CpuRaw {   # name -> (idle time, timestamp), both in 100 ns: "_Total" and one per core
  $h = @{}
  try {
    foreach ($p in @(Get-CimInstance -Query 'SELECT Name, PercentProcessorTime, Timestamp_Sys100NS FROM Win32_PerfRawData_PerfOS_Processor')) {
      $h["$($p.Name)"] = @([double]$p.PercentProcessorTime, [double]$p.Timestamp_Sys100NS)
    }
  } catch {}
  , $h
}
function CpuPct($a, $b) {   # two raw samples -> busy percent
  if ($null -eq $a -or $null -eq $b) { return 0 }
  $dt = $b[1] - $a[1]
  if ($dt -le 0) { return 0 }
  $p = [math]::Round((1 - ($b[0] - $a[0]) / $dt) * 100)
  if ($p -lt 0) { return 0 }
  if ($p -gt 100) { return 100 }
  return [int]$p
}
function ProcRaw {   # pid -> (CPU ms or -1 when Windows keeps it private, working set, name)
  $h = @{}
  foreach ($p in [Diagnostics.Process]::GetProcesses()) {
    try {
      if ($p.Id -ne 0) {
        $ms = -1.0
        try { $t = $p.TotalProcessorTime; if ($null -ne $t) { $ms = $t.TotalMilliseconds } } catch {}
        $ws = 0
        try { $ws = [int64]$p.WorkingSet64 } catch {}
        $h[$p.Id] = @($ms, $ws, "$($p.ProcessName)")
      }
    } catch {}
    try { $p.Dispose() } catch {}
  }
  , $h
}
function NetRaw {   # cumulative bytes over every interface except loopback
  $rx = [int64]0; $tx = [int64]0
  try {
    foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
      if ("$($n.NetworkInterfaceType)" -eq 'Loopback') { continue }
      try { $s = $n.GetIPv4Statistics(); $rx += [int64]$s.BytesReceived; $tx += [int64]$s.BytesSent } catch {}
    }
  } catch {}
  "net`t$rx`t$tx"
}
function DiskRaw {   # cumulative bytes read and written by every physical disk
  $r = [int64]0; $w = [int64]0
  try {
    $d = Get-CimInstance -Query "SELECT DiskReadBytesPersec, DiskWriteBytesPersec FROM Win32_PerfRawData_PerfDisk_PhysicalDisk WHERE Name='_Total'"
    if ($d) { $r = [int64]$d.DiskReadBytesPersec; $w = [int64]$d.DiskWriteBytesPersec }
  } catch {}
  "dio`t$r`t$w"
}
function Mem($total) {   # available includes the standby cache, as MemAvailable does on Linux
  $avail = [int64]0; $cache = [int64]0
  try {
    $m = Get-CimInstance -Query 'SELECT AvailableBytes, StandbyCacheCoreBytes, StandbyCacheNormalPriorityBytes, StandbyCacheReserveBytes, ModifiedPageListBytes FROM Win32_PerfRawData_PerfOS_Memory'
    if ($m) {
      $avail = [int64]$m.AvailableBytes
      $cache = [int64]$m.StandbyCacheCoreBytes + [int64]$m.StandbyCacheNormalPriorityBytes + [int64]$m.StandbyCacheReserveBytes + [int64]$m.ModifiedPageListBytes
    }
  } catch {}
  if ($avail -le 0) { try { $avail = [int64](Get-CimInstance -ClassName Win32_OperatingSystem).FreePhysicalMemory * 1024 } catch {} }
  "mem`t$total`t$avail`t$cache"
}
function Swap {   # the page files
  $t = [int64]0; $u = [int64]0
  try { foreach ($f in @(Get-CimInstance -ClassName Win32_PageFileUsage)) { $t += [int64]$f.AllocatedBaseSize; $u += [int64]$f.CurrentUsage } } catch {}
  "swap`t$($t * 1048576)`t$(($t - $u) * 1048576)"
}
function Disks {   # the system drive, then the drive your profile is on when it is another one
  $names = @("$env:SystemDrive".ToUpper())
  $h = "$env:USERPROFILE"
  if ($h.Length -ge 2 -and $h.Substring(1, 1) -eq ':' -and $h.Substring(0, 2).ToUpper() -ne $names[0]) { $names += $h.Substring(0, 2).ToUpper() }
  foreach ($n in $names) {
    try {
      $d = New-Object IO.DriveInfo $n
      if ($d.IsReady -and $d.TotalSize -gt 0) {
        $used = [int64]$d.TotalSize - [int64]$d.AvailableFreeSpace
        "disk`t$n`t$("$($d.DriveFormat)".ToLower())`t$($d.TotalSize)`t$used`t$([int][math]::Floor($used * 100 / $d.TotalSize))"
      }
    } catch {}
  }
}
function Battery {
  $cap = '-'; $st = '-'; $ac = '-'
  try {
    Add-Type -AssemblyName System.Windows.Forms
    $p = [Windows.Forms.SystemInformation]::PowerStatus
    $online = ("$($p.PowerLineStatus)" -eq 'Online')
    $flags = [int]$p.BatteryChargeStatus
    if ($online) { $ac = '1' } else { $ac = '0' }
    if (($flags -band 128) -eq 0 -and $flags -ne 255) {
      $cap = [int][math]::Round([double]$p.BatteryLifePercent * 100)
      if (($flags -band 8) -ne 0) { $st = 'charging' }
      elseif ($online -and $cap -ge 100) { $st = 'full' }
      elseif ($online) { $st = 'not charging' }
      else { $st = 'discharging' }
    }
  } catch {}
  "bat`t$cap`t$st`t$ac"
}
function Gpu {   # the busiest adapter's 3D engines, as Task Manager counts them
  $best = -1.0
  try {
    $sum = @{}
    foreach ($e in @(Get-CimInstance -Query 'SELECT Name, UtilizationPercentage FROM Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine')) {
      if ("$($e.Name)" -match 'luid_(0x[0-9A-Fa-f]+_0x[0-9A-Fa-f]+).*engtype_3D') {
        $k = $Matches[1]
        if (-not $sum.ContainsKey($k)) { $sum[$k] = 0.0 }
        $sum[$k] = $sum[$k] + [double]$e.UtilizationPercentage
      }
    }
    foreach ($v in $sum.Values) { if ($v -gt $best) { $best = $v } }
  } catch {}
  if ($best -lt 0) { "gpu`t-" } else { "gpu`t$([int][math]::Min(100, [math]::Round($best)))" }
}
function Links {   # the interface of the default route, and the first VPN-style interface
  # connecting a UDP socket sends nothing: it only asks Windows which address would be
  # used, the same question `ip route get` answers on Linux
  $ip = $null
  try { $u = New-Object Net.Sockets.UdpClient; $u.Connect('1.1.1.1', 53); $ip = "$($u.Client.LocalEndPoint.Address)"; $u.Close() } catch {}
  $dev = '-'; $addr = '-'; $vdev = '-'; $vaddr = '-'
  try {
    foreach ($n in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
      if ("$($n.OperationalStatus)" -ne 'Up' -or "$($n.NetworkInterfaceType)" -eq 'Loopback') { continue }
      $v4 = @()
      try { $v4 = @($n.GetIPProperties().UnicastAddresses | Where-Object { "$($_.Address.AddressFamily)" -eq 'InterNetwork' } | ForEach-Object { "$($_.Address)" }) } catch {}
      if ($v4.Count -eq 0) { continue }
      $vpn = ("$($n.NetworkInterfaceType)" -eq 'Ppp' -or "$($n.Description) $($n.Name)" -match 'WireGuard|Wintun|Tailscale|TAP-Windows|OpenVPN|ZeroTier|AnyConnect|Fortinet|GlobalProtect|VPN')
      if ($vpn -and $vdev -eq '-') { $vdev = Clean $n.Name; $vaddr = $v4[0] }
      if (-not $vpn -and $ip -and $v4 -contains $ip) { $dev = Clean $n.Name; $addr = $ip }
    }
  } catch {}
  if ($dev -eq '-' -and $ip -and $vdev -ne '-') { $dev = $vdev; $addr = $ip }   # everything goes through the VPN
  "link`t$dev`t$addr"
  "vpn`t$vdev`t$vaddr"
}

# ---- facts that don't change while g3rm0n runs ----
$osName = 'Windows'; $build = '-'; $boot = '-'; $memTotal = [int64]0; $model = '-'
try {
  $os = Get-CimInstance -ClassName Win32_OperatingSystem
  $osName = Clean ("$($os.Caption)" -replace '^Microsoft\s+', '')
  $build = Clean $os.Version
  $memTotal = [int64]$os.TotalVisibleMemorySize * 1024
  $boot = [int64][math]::Floor(($os.LastBootUpTime.ToUniversalTime() - (New-Object DateTime 1970, 1, 1)).TotalSeconds)
} catch {}
try {
  $cpu = @(Get-CimInstance -ClassName Win32_Processor)[0]
  $model = Clean ("$($cpu.Name)" -replace '\(R\)|\(TM\)', '' -replace '\s+CPU\s+@.*$', '')
} catch {}
if ($osName -eq '') { $osName = 'Windows' }
if ($model -eq '') { $model = '-' }
if ($build -eq '') { $build = '-' }
$threads = [Environment]::ProcessorCount
$static = "static`t$osName`t$model`t$threads`t$build`t$boot"

# ---- the loop: one snapshot a second ----
$sw = [Diagnostics.Stopwatch]::StartNew()
$prevCpu = CpuRaw; $prevProc = ProcRaw; $prevMs = $sw.ElapsedMilliseconds
$l1 = $null; $l5 = 0.0; $l15 = 0.0; $slow = @(); $i = 0; $seq = 0
Start-Sleep -Milliseconds 400
while ($true) {
  if (-not [IO.File]::Exists($on)) { break }
  if ($parent) { if (-not (Get-Process -Id $parent)) { break } }

  $curCpu = CpuRaw; $curProc = ProcRaw; $nowMs = $sw.ElapsedMilliseconds
  $dtMs = $nowMs - $prevMs; if ($dtMs -lt 1) { $dtMs = 1 }

  $total = CpuPct $prevCpu['_Total'] $curCpu['_Total']
  $cores = @()
  foreach ($name in @($curCpu.Keys | Where-Object { $_ -match '^[0-9]+$' } | Sort-Object { [int]$_ })) { $cores += (CpuPct $prevCpu[$name] $curCpu[$name]) }
  if ($cores.Count -eq 0) { $cores = @($total) }

  $rows = New-Object Collections.ArrayList; $running = 0
  foreach ($id in $curProc.Keys) {
    $c = $curProc[$id]; $pcpu = 0.0
    if ($prevProc.ContainsKey($id)) {
      $o = $prevProc[$id]
      if ($c[0] -ge 0 -and $o[0] -ge 0 -and $c[0] -gt $o[0]) { $pcpu = ($c[0] - $o[0]) / $dtMs * 100 }
    }
    if ($pcpu -ge 1) { $running++ }
    [void]$rows.Add((New-Object psobject -Property @{ P = $pcpu; R = $c[1]; N = $c[2] }))
  }
  $top = @($rows | Sort-Object -Property @{ Expression = 'P'; Descending = $true }, @{ Expression = 'R'; Descending = $true } | Select-Object -First 5)

  $queue = 0.0
  try { $queue = [double](Get-CimInstance -Query 'SELECT ProcessorQueueLength FROM Win32_PerfRawData_PerfOS_System').ProcessorQueueLength } catch {}
  $busy = $queue + $total / 100 * $threads
  if ($null -eq $l1) { $l1 = $busy; $l5 = $busy; $l15 = $busy }
  else {
    $s = $dtMs / 1000
    $e = [math]::Exp(-$s / 60);  $l1 = $l1 * $e + $busy * (1 - $e)
    $e = [math]::Exp(-$s / 300); $l5 = $l5 * $e + $busy * (1 - $e)
    $e = [math]::Exp(-$s / 900); $l15 = $l15 * $e + $busy * (1 - $e)
  }

  if ($i % 3 -eq 0) { $slow = @(Swap) + @(Disks) + @(Battery) + @(Gpu) + @(Links) + @(Temps) }

  $seq++
  $lines = @("seq`t$seq`t$nowMs", $static, "cpu`t$total`t$($cores -join ' ')")
  $lines += "load`t$(F2 $l1)`t$(F2 $l5)`t$(F2 $l15)`t$running/$($curProc.Count)"
  $lines += (Mem $memTotal)
  $lines += (NetRaw)
  $lines += (DiskRaw)
  foreach ($t in $top) { $lines += "top`t$(F1 $t.P)`t$([int64]($t.R / 1024))`t$(Clean $t.N)" }
  $lines += $slow
  $lines += "end`t$seq"
  try {
    [IO.File]::WriteAllText("$out.tmp", (($lines -join "`n") + "`n"), $utf8)
    if ([IO.File]::Exists($out)) { [IO.File]::Replace("$out.tmp", $out, [NullString]::Value) } else { [IO.File]::Move("$out.tmp", $out) }
  } catch {
    # g3rm0n was reading the old snapshot at that moment: the next one replaces it
    try { [IO.File]::Delete("$out.tmp") } catch {}
  }

  $prevCpu = $curCpu; $prevProc = $curProc; $prevMs = $nowMs; $i++
  Start-Sleep -Milliseconds 1000
}
POWERSHELL

# How the helper is started: the script arrives on standard input and is run as one
# block, so no script file is written and no execution policy has to be changed.
WIN_PS_ARGS=(-NoLogo -NoProfile -NonInteractive -Command '& ([scriptblock]::Create([Console]::In.ReadToEnd()))')

declare -gA WIN=() WIN_PV=() WIN_PT=() WIN_RATE=() WIN_VIRT=() WIN_CALL=()
WIN_DISKS=() WIN_TOP=() WIN_TEMPS=()
WIN_PID="" WIN_RUN=""

win_path() { cygpath -w "$1" 2>/dev/null || printf '%s' "$1"; }   # /c/Users/x -> C:\Users\x

win_helper() { # start the helper, unless it is already running
  [[ -n $WIN_PID ]] && kill -0 "$WIN_PID" 2>/dev/null && return 0
  have powershell.exe || return 0
  local ppid=""
  # g3rm0n's Windows process id, so the helper can tell when g3rm0n is gone
  [[ -r /proc/$$/winpid ]] && read -r ppid </proc/$$/winpid
  : >"$WIN_RUN.on"
  G3_WIN_MODE=loop G3_WIN_OUT=$(win_path "$WIN_RUN.snap") G3_WIN_ON=$(win_path "$WIN_RUN.on") G3_WIN_PPID=$ppid \
    MSYS_NO_PATHCONV=1 powershell.exe "${WIN_PS_ARGS[@]}" <<<"$WIN_PS" >/dev/null 2>&1 &
  WIN_PID=$!
  # it runs until g3rm0n ends, so it must not be a job that a bare `wait` waits for
  disown "$WIN_PID" 2>/dev/null
  return 0
}

win_load() { # the helper's last finished snapshot -> WIN, WIN_DISKS, WIN_TOP, WIN_TEMPS
  local f=$WIN_RUN.snap n=0 k a b c d e
  local -a disks=() top=() temps=()
  local -A w=()
  # the very first snapshot is waited for: PowerShell takes a moment to start
  while [[ ! -e $f && -n $WIN_PID ]] && (( n < 150 )) && kill -0 "$WIN_PID" 2>/dev/null; do
    sleep 0.1; n=$(( n + 1 ))
  done
  [[ -r $f ]] || return 0
  while IFS=$'\t' read -r k a b c d e; do
    case $k in
      seq)    w[seq]=$a w[t]=$b ;;
      static) w[os]=$a w[model]=$b w[threads]=$c w[build]=$d w[boot]=$e ;;
      cpu)    w[cpu]=$a w[cores]=$b ;;
      load)   w[l1]=$a w[l5]=$b w[l15]=$c w[tasks]=$d ;;
      mem)    w[mem_t]=$a w[mem_a]=$b w[cache]=$c ;;
      swap)   w[swap_t]=$a w[swap_f]=$b ;;
      net)    w[rx]=$a w[tx]=$b ;;
      dio)    w[dr]=$a w[dw]=$b ;;
      bat)    w[bat_cap]=$a w[bat_status]=$b w[bat_ac]=$c ;;
      gpu)    w[gpu]=$a ;;
      link)   w[link_dev]=$a w[link_addr]=$b ;;
      vpn)    w[vpn_dev]=$a w[vpn_addr]=$b ;;
      disk)   disks+=("$a"$'\t'"$b"$'\t'"$c"$'\t'"$d"$'\t'"$e") ;;
      top)    top+=("$a $b $c") ;;
      temp)   temps+=("$a"$'\t'"$b"$'\t'"$c") ;;
      end)    w[end]=$a ;;
    esac
  done <"$f" 2>/dev/null
  # a snapshot counts only when it is whole; otherwise the last good one stays
  [[ -n ${w[seq]:-} && ${w[end]:-} == "${w[seq]}" ]] || return 0
  WIN=()
  for k in "${!w[@]}"; do WIN[$k]=${w[$k]}; done
  WIN_DISKS=("${disks[@]}") WIN_TOP=("${top[@]}") WIN_TEMPS=("${temps[@]}")
}

# No command substitution below: starting a subshell costs tens of milliseconds on
# Windows, and a frame reads dozens of values. These helpers answer in REPLY instead.
win_num() { # key [default, 0 when not given] -> REPLY: the value when it is a whole number
  if [[ ${WIN[$1]:-} =~ ^[0-9]+$ ]]; then REPLY=${WIN[$1]}; else REPLY=${2-0}; fi
}
win_text() { # key -> REPLY: the value, where "-" means empty
  REPLY=${WIN[$1]:-}
  [[ $REPLY == - ]] && REPLY=""
  return 0
}

# Snapshots are taken once a second, frames whenever the dashboard asks. A counter
# read straight from the snapshot would be divided by the wrong time span, so each
# cumulative counter is turned into one that advances at the last measured rate
# (taken between two snapshots, by the helper's own clock) for the time between two
# frames (win_frame, called where the shared code reads its own clock). The shared
# code then gets the true rate back.
WIN_FRAME=0 WIN_FRAME_T="" WIN_FRAME_DT=0

win_frame() { # marks the start of a frame
  local now=${EPOCHREALTIME/./}
  WIN_FRAME_DT=0
  [[ -n $WIN_FRAME_T ]] && WIN_FRAME_DT=$(( now - WIN_FRAME_T ))
  WIN_FRAME_T=$now WIN_FRAME=$(( WIN_FRAME + 1 ))
}

win_virtual() { # key value -> WIN_VIRT[key], advanced once per frame
  local k=$1 v=$2 t=${WIN[t]:-} dv dt
  [[ ${WIN_CALL[$k]:-} == "$WIN_FRAME" ]] && return 0
  WIN_CALL[$k]=$WIN_FRAME
  if [[ $t =~ ^[0-9]+$ ]]; then
    if [[ -n ${WIN_PT[$k]:-} ]] && (( t > WIN_PT[$k] )); then
      dv=$(( v - WIN_PV[$k] )); dt=$(( t - WIN_PT[$k] ))
      (( dv < 0 )) && dv=0
      WIN_RATE[$k]=$(( dv * 1000 / dt ))                     # bytes per second
    elif [[ -n ${WIN_PT[$k]:-} ]] && (( t < WIN_PT[$k] )); then
      WIN_RATE[$k]=0                                         # the helper was restarted
    fi
    WIN_PV[$k]=$v WIN_PT[$k]=$t
  fi
  WIN_VIRT[$k]=$(( ${WIN_VIRT[$k]:-0} + ${WIN_RATE[$k]:-0} * WIN_FRAME_DT / 1000000 ))
}

# jq for Windows ends its lines with a carriage return; the shared code expects none
if type -P jq >/dev/null 2>&1; then
  jq() { command jq "$@" | tr -d '\r'; return "${PIPESTATUS[0]}"; }
fi

plat_static() { # -> S_OS S_MODEL S_THREADS S_GPU, and starts the helper
  WIN_RUN="$G3_CACHE_DIR/run.$$"
  mkdir -p "$G3_CACHE_DIR" 2>/dev/null
  win_helper
  win_load
  S_OS=${WIN[os]:-Windows}
  win_text model; S_MODEL=$REPLY
  win_num threads "${NUMBER_OF_PROCESSORS:-?}"; S_THREADS=$REPLY
  # `uname -r` is the version of Git for Windows' runtime; the Windows build is meant
  win_text build; [[ -n $REPLY ]] && S_KERNEL=$REPLY
  S_GPU=""; [[ ${WIN[gpu]:-} =~ ^[0-9]+$ ]] && S_GPU=windows
  win_frame   # the shared code reads its clock right after this
  return 0
}

plat_cpu() { # -> S_CPU (0-100) and S_CORES (one activity glyph per core, at most 40)
  local -a cores=()
  local n step k p strip=""
  win_frame    # the first reading of every sample
  win_helper   # started again if it stopped
  win_load
  win_num cpu; S_CPU=$REPLY
  (( S_CPU > 100 )) && S_CPU=100
  read -ra cores <<<"${WIN[cores]:-}"
  n=${#cores[@]}; step=1
  (( n > 40 )) && step=$(( (n + 39) / 40 ))   # keep the strip inside the panel
  for (( k = 0; k < n; k += step )); do
    p=${cores[k]}
    [[ $p =~ ^[0-9]+$ ]] || p=0
    (( p > 100 )) && p=100
    strip+=${G3_SPARK[p * 7 / 100]}
  done
  if [[ -n $strip ]]; then S_CORES="${c_cyan}${strip}${c_off}"
  else S_CORES="${c_dim}${S_THREADS} threads${c_off}"; fi
}

plat_load() { # -> S_L1 S_L5 S_L15 S_TASKS ("running/total")
  S_L1=${WIN[l1]:-0.00} S_L5=${WIN[l5]:-0.00} S_L15=${WIN[l15]:-0.00}
  S_TASKS=${WIN[tasks]:-0/0}
}

plat_mem() { # -> S_MEM_T S_MEM_A S_CACHE S_SWAP_T S_SWAP_F (bytes)
  win_num mem_t; S_MEM_T=$REPLY
  win_num mem_a; S_MEM_A=$REPLY
  win_num cache; S_CACHE=$REPLY
  win_num swap_t; S_SWAP_T=$REPLY
  win_num swap_f; S_SWAP_F=$REPLY
  (( S_MEM_A > S_MEM_T )) && S_MEM_A=$S_MEM_T
  return 0
}

plat_net_bytes() { # -> NET_RX NET_TX: bytes over every interface except loopback
  win_num rx; win_virtual rx "$REPLY"
  win_num tx; win_virtual tx "$REPLY"
  NET_RX=${WIN_VIRT[rx]:-0} NET_TX=${WIN_VIRT[tx]:-0}
}

plat_disk_bytes() { # -> DIO_R DIO_W: bytes read and written by every physical disk
  win_num dr; win_virtual dr "$REPLY"
  win_num dw; win_virtual dw "$REPLY"
  DIO_R=${WIN_VIRT[dr]:-0} DIO_W=${WIN_VIRT[dw]:-0}
}

# -> "kind<TAB>°C<TAB>name" per temperature sensor, read now (for `g3rm0n sensors`).
# Windows gives every user its ACPI thermal zones only; a zone is "cpu" when its
# firmware name says so. Many desktops and all virtual machines report none.
plat_sensors() {
  have powershell.exe || return 0
  G3_WIN_MODE=sensors MSYS_NO_PATHCONV=1 powershell.exe "${WIN_PS_ARGS[@]}" <<<"$WIN_PS" 2>/dev/null \
    | tr -d '\r' | sed -n 's/^temp\t//p'
  return 0
}

plat_temp() { # -> sensor lines for this frame, from the last snapshot
  (( ${#WIN_TEMPS[@]} )) && printf '%s\n' "${WIN_TEMPS[@]}"
  return 0
}

plat_uptime() { # -> S_UP seconds since Windows started
  win_num boot ""
  if [[ -n $REPLY ]] && (( REPLY > 0 && REPLY <= EPOCHSECONDS )); then S_UP=$(( EPOCHSECONDS - REPLY )); else S_UP=0; fi
}

plat_root_pct() { # -> S_ROOT_P S_ROOT_LABEL: the system drive, e.g. C:
  local fs size used
  S_ROOT_P="" S_ROOT_LABEL=""
  (( ${#WIN_DISKS[@]} )) && IFS=$'\t' read -r S_ROOT_LABEL fs size used S_ROOT_P <<<"${WIN_DISKS[0]}"
  return 0
}

plat_disks() { # -> lines "drive<TAB>fstype<TAB>size<TAB>used<TAB>pct": system drive, then your profile's
  (( ${#WIN_DISKS[@]} )) && printf '%s\n' "${WIN_DISKS[@]}"
  return 0
}

plat_battery() { # -> BAT_CAP BAT_STATUS (empty without a battery) BAT_AC (1 on mains)
  win_num bat_cap ""; BAT_CAP=$REPLY
  win_text bat_status; BAT_STATUS=$REPLY
  BAT_AC=""; [[ ${WIN[bat_ac]:-} == 1 ]] && BAT_AC=1
  [[ -n $BAT_CAP ]] || BAT_STATUS=""
  return 0
}

plat_gpu() { # -> GPU_UTIL (Windows reports memory per process, and no temperature)
  win_num gpu ""; GPU_UTIL=$REPLY
  GPU_MEM_U="" GPU_MEM_T="" GPU_TEMP=""
  return 0
}

plat_top() { # -> up to 5 lines "pcpu rss_kb name", busiest first
  (( ${#WIN_TOP[@]} )) && printf '%s\n' "${WIN_TOP[@]}"
  return 0
}

plat_link() { # -> LINK_DEV LINK_ADDR of the default route, empty when offline
  win_text link_dev; LINK_DEV=$REPLY
  win_text link_addr; LINK_ADDR=$REPLY
  return 0
}

plat_vpn() { # -> VPN_DEV VPN_ADDR of the first VPN-style interface, empty when none
  win_text vpn_dev; VPN_DEV=$REPLY
  win_text vpn_addr; VPN_ADDR=$REPLY
  return 0
}

plat_mtime() { stat -c %Y "$1" 2>/dev/null; }   # file -> modification time (epoch)

# The OS credential store. On Windows the CLIs g3rm0n reads (Claude Code included)
# keep their logins in files under your profile, so there is nothing to look up here.
plat_keychain_has()  { return 1; }   # service -> true when an item exists
plat_keychain_read() { return 1; }   # service -> the item's secret on stdout

plat_cleanup() { # stop the helper and remove its files
  [[ -n $WIN_RUN ]] || return 0
  rm -f "$WIN_RUN.on" 2>/dev/null
  [[ -n $WIN_PID ]] && kill "$WIN_PID" 2>/dev/null
  rm -f "$WIN_RUN".* 2>/dev/null
  return 0
}
