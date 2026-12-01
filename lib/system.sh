#!/usr/bin/env bash
# system.sh — system sampling and the system panels, the same on every platform.
#
# Raw numbers come from the platform backend (lib/platform/<os>.sh), which fills the
# globals of the platform contract (see ARCHITECTURE.md). This module turns them into
# rates, the health score and the six panels. Rates are deltas between two samples
# divided by the real elapsed time, so a slow frame never inflates them.

# The platform contract: every backend defines all of these (see ARCHITECTURE.md).
SYS_CONTRACT=(plat_static plat_cpu plat_load plat_mem plat_net_bytes plat_disk_bytes plat_temp
  plat_uptime plat_root_pct plat_disks plat_battery plat_gpu plat_top plat_link plat_vpn plat_sensors
  plat_mtime plat_keychain_has plat_keychain_read plat_cleanup)

sys_contract_missing() { # -> contract functions the loaded backend doesn't define
  local f
  for f in "${SYS_CONTRACT[@]}"; do declare -F "$f" >/dev/null || printf '%s\n' "$f"; done
}

# ---- static facts (read once) -----------------------------------------------

sys_static() {
  local missing; missing=$(sys_contract_missing)
  [[ -z $missing ]] || die "the $G3_PLATFORM backend is incomplete, missing: ${missing//$'\n'/ }"
  S_HOST=${HOSTNAME:-$(uname -n)}
  S_HOST=${S_HOST%%.*}                                  # "mac-mini.local" -> "mac-mini"
  (( ${#S_HOST} > 24 )) && S_HOST="${S_HOST:0:23}…"     # keep room for the OS and kernel
  S_KERNEL=$(uname -r)
  plat_static
  S_RXH=() S_TXH=()
  S_T=${EPOCHREALTIME/./}
  plat_net_bytes;  S_PRX=$NET_RX S_PTX=$NET_TX
  plat_disk_bytes; S_PDR=$DIO_R S_PDW=$DIO_W
}

# ---- one sample -------------------------------------------------------------

sys_sample() {
  local now dus
  now=${EPOCHREALTIME/./}
  dus=$(( now - S_T )); (( dus < 1 )) && dus=1
  S_T=$now

  plat_cpu
  plat_load

  plat_mem
  S_MEM_U=$(( S_MEM_T - S_MEM_A )) S_SWAP_U=$(( S_SWAP_T - S_SWAP_F ))
  (( S_SWAP_U < 0 )) && S_SWAP_U=0
  S_MEM_P=0;  (( S_MEM_T > 0 )) && S_MEM_P=$(( S_MEM_U * 100 / S_MEM_T ))
  S_SWAP_P=0; (( S_SWAP_T > 0 )) && S_SWAP_P=$(( S_SWAP_U * 100 / S_SWAP_T ))

  # network + disk throughput
  plat_net_bytes
  S_RX=$(( (NET_RX - S_PRX) * 1000000 / dus )); S_TX=$(( (NET_TX - S_PTX) * 1000000 / dus ))
  (( S_RX < 0 )) && S_RX=0; (( S_TX < 0 )) && S_TX=0
  S_PRX=$NET_RX S_PTX=$NET_TX
  S_RXH+=("$S_RX") S_TXH+=("$S_TX")
  (( ${#S_RXH[@]} > 16 )) && S_RXH=("${S_RXH[@]:1}") S_TXH=("${S_TXH[@]:1}")

  plat_disk_bytes
  S_DR=$(( (DIO_R - S_PDR) * 1000000 / dus )); S_DW=$(( (DIO_W - S_PDW) * 1000000 / dus ))
  (( S_DR < 0 )) && S_DR=0; (( S_DW < 0 )) && S_DW=0
  S_PDR=$DIO_R S_PDW=$DIO_W

  sys_temp_pick < <(plat_temp)
  plat_uptime
  plat_root_pct
}

# sensor lines ("kind<TAB>°C<TAB>name") on stdin -> S_TEMP (whole °C) and S_TEMP_SRC:
# the hottest CPU sensor when the machine names one ("CPU", as iStat Menus shows it),
# else the hottest sensor of any kind; both empty when nothing is readable
sys_temp_pick() {
  local kind v name cpu=-1 any=-1
  while IFS=$'\t' read -r kind v name; do
    v=${v%.*}
    [[ $v =~ ^[0-9]+$ ]] || continue
    (( v > any )) && any=$v
    [[ $kind == cpu ]] && (( v > cpu )) && cpu=$v
  done
  if (( cpu >= 0 )); then S_TEMP=$cpu S_TEMP_SRC=CPU
  elif (( any >= 0 )); then S_TEMP=$any S_TEMP_SRC="hottest sensor"
  else S_TEMP="" S_TEMP_SRC=""; fi
}

sys_sensors_report() { # `g3rm0n sensors`: every readable sensor, and which one Temp shows
  local kind v name n=0
  local -a lines=()
  local -a notes=()
  mapfile -t lines < <(plat_sensors | grep -v '^note' | sort -t $'\t' -k1,1 -k2,2nr)
  mapfile -t notes < <(plat_sensors | sed -n 's/^note\t-\t//p')
  printf '%s\n' "${c_bold}Temperature sensors g3rm0n can read${c_off} ${c_dim}(${G3_PLATFORM})${c_off}"
  for kind in "${lines[@]}"; do
    IFS=$'\t' read -r kind v name <<<"$kind"
    printf '  %-6s %6s°C  %s\n' "${kind/cpu/CPU}" "$v" "$name"
    n=$(( n + 1 ))
  done
  local note
  if (( n == 0 )); then
    printf '  %s\n' "${c_dim}none readable on this machine: the Power panel shows \"no sensors exposed\"${c_off}"
    for note in "${notes[@]}"; do printf '  %s\n' "${c_dim}${note}${c_off}"; done
    return 0
  fi
  for note in "${notes[@]}"; do printf '  %s\n' "${c_dim}${note}${c_off}"; done
  sys_temp_pick < <(printf '%s\n' "${lines[@]}")
  printf '\n  %s\n' "Temp shows ${c_bold}${S_TEMP}°C${c_off} ${c_dim}(${S_TEMP_SRC}: the hottest $( [[ $S_TEMP_SRC == CPU ]] && echo "CPU sensor" || echo "sensor, as none is named CPU"))${c_off}"
}

# ---- health ------------------------------------------------------------------

sys_health() { # -> H_SCORE H_LABEL H_DOT
  local s=100
  (( S_CPU > 75 ))      && s=$(( s - (S_CPU - 75) / 2 ))
  (( S_MEM_P > 80 ))    && s=$(( s - (S_MEM_P - 80) ))
  (( S_SWAP_P > 60 ))   && s=$(( s - (S_SWAP_P - 60) / 4 ))
  [[ -n $S_TEMP ]] && (( S_TEMP > 80 )) && s=$(( s - (S_TEMP - 80) ))
  (( ${S_ROOT_P:-0} > 90 )) && s=$(( s - (S_ROOT_P - 90) * 2 ))
  (( s < 0 )) && s=0
  H_SCORE=$s
  if   (( s >= 90 )); then H_LABEL="Healthy";  H_DOT="${c_green}●${c_off}"
  elif (( s >= 70 )); then H_LABEL="Busy";     H_DOT="${c_yellow}●${c_off}"
  elif (( s >= 50 )); then H_LABEL="Strained"; H_DOT="${c_yellow}◐${c_off}"
  else                     H_LABEL="Critical"; H_DOT="${c_red}○${c_off}"; fi
}

# ---- panels ------------------------------------------------------------------
# Renderers for panel.sh: each fills PANEL_BODY (rows, no title) and sets PANEL_SUM,
# the one-line summary shown in the title while the panel is folded.

declare -gA SYS_ICON=([cpu]="◉" [memory]="◫" [disk]="▤" [power]="◪" [processes]="≡" [network]="⇅")
declare -gA SYS_TITLE=([cpu]="CPU" [memory]="Memory" [disk]="Disk" [power]="Power" [processes]="Processes" [network]="Network")

sys_panel_cpu() {
  local bar pct
  PANEL_BODY=()
  ui_bar_r "$S_CPU"; bar=$REPLY
  ui_pct_r "$S_CPU"; pct=$REPLY
  panel_row Usage "$bar $pct"
  panel_row Cores "${S_CORES}"
  panel_row Load "$S_L1 · $S_L5 · $S_L15 ${c_dim}· $S_THREADS threads${c_off}"
  panel_row Model "${c_dim}${S_MODEL:0:38}${c_off}"
  ui_tone_r "$S_CPU"
  PANEL_SUM="${REPLY}${S_CPU}%${c_off} · load $S_L1"
}

sys_panel_memory() {
  local bar pct used total
  PANEL_BODY=()
  ui_bar_r "$S_MEM_P"; bar=$REPLY
  ui_pct_r "$S_MEM_P"; pct=$REPLY
  g3_bytes_r "$S_MEM_U"; used=$REPLY
  g3_bytes_r "$S_MEM_T"; total=$REPLY
  panel_row Used "$bar $pct ${c_dim}$used/$total${c_off}"
  ui_tone_r "$S_MEM_P"
  PANEL_SUM="${REPLY}${S_MEM_P}%${c_off} · $used/$total"
  if (( S_SWAP_T > 0 )); then
    ui_bar_r "$S_SWAP_P"; bar=$REPLY
    ui_pct_r "$S_SWAP_P"; pct=$REPLY
    g3_bytes_r "$S_SWAP_U"; used=$REPLY
    g3_bytes_r "$S_SWAP_T"; total=$REPLY
    panel_row Swap "$bar $pct ${c_dim}$used/$total${c_off}"
  else
    panel_row Swap "${c_dim}not configured${c_off}"
  fi
  g3_bytes_r "$S_MEM_A"
  panel_row Free "$REPLY ${c_dim}available${c_off}"
  g3_bytes_r "$S_CACHE"
  panel_row Cache "$REPLY ${c_dim}buffers & page cache${c_off}"
}

sys_panel_disk() {
  PANEL_BODY=()
  local mnt fs size used pct label bar p rd wr
  declare -A seen=()
  while IFS=$'\t' read -r mnt fs size used pct; do
    [[ -n ${seen[$mnt]:-} ]] && continue
    seen[$mnt]=1
    label=$mnt; [[ $mnt == "$HOME" ]] && label="~"
    ui_bar_r "$pct" 10; bar=$REPLY
    ui_pct_r "$pct"; p=$REPLY
    g3_bytes_r "$used"; used=$REPLY
    g3_bytes_r "$size"; size=$REPLY
    panel_row "${label:0:6}" "$bar $p ${c_dim}$used/$size $fs${c_off}"
  done < <(plat_disks)
  g3_bytes_r "$S_DR"; rd=$REPLY
  g3_bytes_r "$S_DW"; wr=$REPLY
  panel_row I/O "${c_dim}read${c_off} $rd/s ${c_dim}· write${c_off} $wr/s"
  ui_tone_r "${S_ROOT_P:-0}"; p=$REPLY
  g3_bytes_r $(( S_DR + S_DW ))
  PANEL_SUM="${S_ROOT_LABEL:-/} ${p}${S_ROOT_P:-?}%${c_off} · io $REPLY/s"
}

sys_panel_power() {
  PANEL_BODY=()
  local bar pct up
  plat_battery
  if [[ -n $BAT_CAP ]]; then
    ui_bar_r "$BAT_CAP" 10; bar=$REPLY
    ui_pct_r "$BAT_CAP"; pct=$REPLY
    panel_row Batt "$bar $pct ${c_dim}· ${BAT_STATUS}${c_off}"
  elif [[ $BAT_AC == 1 ]]; then panel_row Batt "${c_dim}none · on AC power${c_off}"
  else panel_row Batt "${c_dim}none${c_off}"; fi

  plat_gpu
  if [[ -n $GPU_UTIL ]]; then
    local extra=""
    if [[ -n $GPU_MEM_T ]]; then
      g3_bytes_r "$GPU_MEM_U"; extra+=" · $REPLY"
      g3_bytes_r "$GPU_MEM_T"; extra+="/$REPLY"
    fi
    [[ -n $GPU_TEMP ]] && extra+=" · ${GPU_TEMP}°C"
    ui_bar_r "$GPU_UTIL" 10; bar=$REPLY
    ui_pct_r "$GPU_UTIL"; pct=$REPLY
    panel_row GPU "$bar $pct${extra:+ ${c_dim}${extra# }${c_off}}"
  fi

  if [[ -n $S_TEMP ]]; then
    local tone=$c_green
    (( S_TEMP >= 70 )) && tone=$c_yellow; (( S_TEMP >= 85 )) && tone=$c_red
    panel_row Temp "${tone}${S_TEMP}°C${c_off} ${c_dim}${S_TEMP_SRC}${c_off}"
  else
    panel_row Temp "${c_dim}no sensors exposed${c_off}"
  fi
  g3_duration_r "$S_UP"; up=$REPLY
  panel_row Uptime "$up"
  PANEL_SUM=""
  if [[ -n $BAT_CAP ]]; then PANEL_SUM="batt ${BAT_CAP}%"; elif [[ $BAT_AC == 1 ]]; then PANEL_SUM="AC"; fi
  [[ -n $S_TEMP ]] && PANEL_SUM+="${PANEL_SUM:+ · }${S_TEMP}°C"
  [[ -n $PANEL_SUM ]] || PANEL_SUM="up $up"
}

sys_panel_processes() {
  PANEL_BODY=()
  panel_row Tasks "${S_TASKS#*/} ${c_dim}total · ${S_TASKS%/*} running${c_off}"
  local pcpu rss comm rank=0 name bar cell mem
  PANEL_SUM="${S_TASKS#*/} tasks"
  while read -r pcpu rss comm; do
    comm=${comm##*/}                 # macOS reports full paths
    [[ $comm == ps ]] && continue   # ps always sees itself as busy
    rank=$(( rank + 1 ))
    (( rank == 1 )) && PANEL_SUM+=" · ${comm:0:10} ${pcpu%.*}%"
    ui_pad_r "${comm:0:16}" 17; name=$REPLY
    ui_bar_r "${pcpu%.*}" 5; bar=$REPLY
    g3_bytes_r $(( rss * 1024 ))
    printf -v cell '%5s%%' "$pcpu"
    printf -v mem '%7s' "$REPLY"
    PANEL_BODY+=("${c_dim}$rank${c_off}      $name$bar $cell $mem")
    (( rank >= 3 )) && break
  done < <(plat_top)
}

sys_panel_network() {
  PANEL_BODY=()
  local spark rate tx
  ui_spark_r "${S_RXH[@]}"; ui_pad_r "$REPLY" 16; spark=$REPLY
  g3_bytes_r "$S_RX"; rate=$REPLY
  panel_row Down "${c_cyan}$spark${c_off} $rate/s"
  ui_spark_r "${S_TXH[@]}"; ui_pad_r "$REPLY" 16; spark=$REPLY
  g3_bytes_r "$S_TX"; tx=$REPLY
  panel_row Up "${c_cyan}$spark${c_off} $tx/s"
  PANEL_SUM="↓ $rate/s · ↑ $tx/s"
  plat_link
  panel_row Link "${LINK_DEV:-offline}${LINK_ADDR:+ ${c_dim}·${c_off} $LINK_ADDR}"
  plat_vpn
  [[ -n $VPN_DEV ]] && panel_row VPN "$VPN_DEV${VPN_ADDR:+ ${c_dim}·${c_off} $VPN_ADDR}"
  return 0
}
