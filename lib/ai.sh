#!/usr/bin/env bash
# ai.sh — AI usage panels.
#
# Two kinds of provider, each with its own normalized row and panel:
#   tokens   subscription windows that reset (Claude, Codex, Z.ai)
#            row: plan \t pct1 \t window1 \t reset1_epoch \t pct2 \t window2 \t reset2_epoch
#            (window = seconds, or a literal label such as "Tools")
#   credits  credit that runs down: a prepaid balance (DeepSeek, OpenRouter) or a plan's
#            allowance (ElevenLabs)
#            row: currency \t left \t total \t spent_day \t spent_week \t spent_month \t label \t detail [\t reset_epoch]
#            (currency "credits" = whole credits, not money; "-" = not reported by that API)
#
# Credentials are referenced, never copied. A reference says where one already lives:
#   file:<path>         the login a provider's own CLI keeps (JSON)
#   keychain:<service>  the same, or a plain API key, in the macOS Keychain
#   env:<VARIABLE>      an API key exported in your shell
#   dotenv:<path>       an API key in a NAME=value file
#   auto                look in the usual places every time (the default)
# g3rm0n reads the credential at request time, sends it only to that provider's own
# endpoint, and caches nothing but the usage numbers.
#
# Adding a provider: entries in AI_NAME/AI_KIND (+ AI_ENV or ai_default_file), then
# ai_fetch_<id> (sets AI_CODE and AI_ROW) and ai_hint_<id>.

AI_TTL=60            # default seconds between API calls per provider; frames redraw from the cache
AI_BACKOFF_MAX=3600  # longest wait after repeated rate limits (a Retry-After may ask for more)
# Providers whose usage endpoint is strict get a longer default. Claude's limits move
# slowly (5-hour and weekly windows), and its endpoint rate-limits frequent callers.
# ElevenLabs counts usage with a delay, so asking more often shows nothing new.
declare -gA AI_REFRESH=([claude]=300 [elevenlabs]=300)
AI_DIR="$G3_CACHE_DIR/ai"

declare -gA AI_NAME=([claude]="Claude" [codex]="Codex" [zai]="Z.ai" [deepseek]="DeepSeek" [openrouter]="OpenRouter" [elevenlabs]="ElevenLabs")
declare -gA AI_KIND=([claude]=tokens [codex]=tokens [zai]=tokens [deepseek]=credits [openrouter]=credits [elevenlabs]=credits)
declare -gA AI_ENV=([zai]="GLM_API_KEY ZAI_API_KEY Z_AI_API_KEY" [deepseek]="DEEPSEEK_API_KEY" [openrouter]="OPENROUTER_API_KEY"
  [elevenlabs]="ELEVENLABS_API_KEY ELEVEN_API_KEY")
# the permission a restricted key needs, as the provider's own key page names it
declare -gA AI_SCOPE=([elevenlabs]="User: Read")
# NAME=value files an API key may be kept in, most specific first, after the exported
# variable. Never the current folder: what is shown can't depend on where g3rm0n started.
AI_DOTENV=("{config}/{id}/.env" "{home}/.{id}.env" "{home}/.{id}/.env" "{home}/.env")
# where a CLI keeps its login in the OS credential store instead of a file (macOS)
declare -gA AI_KEYCHAIN=([claude]="Claude Code-credentials")
declare -gA AI_PID=()

ai_default_file() {
  case $1 in
    claude) printf '%s' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/.credentials.json" ;;
    codex)  printf '%s' "${CODEX_HOME:-$HOME/.codex}/auth.json" ;;
  esac
}

ai_dotenv() { # file id -> the provider's API key from a NAME=value file, or nothing
  # Parsed, never sourced: sourcing would run whatever is in the file. The last line that
  # sets a name wins, as in other dotenv readers. Only a regular file is read, because a
  # named pipe (some password managers use one) would block.
  local line name val re='^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*=[[:space:]]*(.*)$'
  local -A got=()
  [[ -f $1 && -r $1 ]] || return 0
  while IFS= read -r line || [[ -n $line ]]; do
    line=${line#$'\xef\xbb\xbf'} line=${line%$'\r'}   # a byte order mark, Windows line endings
    [[ $line =~ $re ]] || continue
    name=${BASH_REMATCH[2]} val=${BASH_REMATCH[3]}
    g3_has "${AI_ENV[$2]:-}" "$name" || continue
    case $val in
      \"*) val=${val#\"} val=${val%%\"*} ;;
      \'*) val=${val#\'} val=${val%%\'*} ;;
      *) val=${val%%[[:space:]]#*} val=${val%"${val##*[![:space:]]}"} ;;
    esac
    # only what a token may hold (RFC 6750), so "$(command)", "${OTHER}" and "op://..."
    # references count as not set instead of being sent as a key
    [[ $val == *[!A-Za-z0-9._~+/=-]* ]] && val=""
    got[$name]=$val
  done <"$1"
  for name in ${AI_ENV[$2]:-}; do
    [[ -n ${got[$name]:-} ]] && { printf '%s' "${got[$name]}"; return 0; }
  done
  return 0
}

ai_detect() { # id -> "file:", "keychain:", "env:" or "dotenv:" reference found here, or nothing
  local v f
  f=$(ai_default_file "$1")
  if [[ -n $f ]]; then
    if [[ -r $f ]]; then printf 'file:%s' "$f"
    elif [[ -n ${AI_KEYCHAIN[$1]:-} ]] && plat_keychain_has "${AI_KEYCHAIN[$1]}"; then
      printf 'keychain:%s' "${AI_KEYCHAIN[$1]}"
    fi
    return 0
  fi
  for v in ${AI_ENV[$1]}; do
    [[ -n ${!v:-} ]] && { printf 'env:%s' "$v"; return 0; }
  done
  for f in "${AI_DOTENV[@]}"; do
    # (the replacements are quoted: bash 5.2 gives "&" a meaning in an unquoted one)
    f=${f//'{id}'/"$1"} f=${f//'{home}'/"$HOME"} f=${f//'{config}'/"${XDG_CONFIG_HOME:-$HOME/.config}"}
    [[ -f $f && -n $(ai_dotenv "$f" "$1") ]] && { printf 'dotenv:%s' "$f"; return 0; }
  done
  return 0
}

ai_ref() { # id -> the reference to use: the place the config names, else what is detected
  # a place named in the config is the only one tried: falling back to another could show
  # a different account without saying so
  local r=${CFG[$1.credentials]:-auto}
  if [[ $r == auto ]]; then ai_detect "$1"; else printf '%s' "$r"; fi
}

ai_ref_ready() { # reference id -> true when it can be used right now
  case $1 in
    file:*) [[ -r $(g3_expand "${1#file:}") ]] ;;
    keychain:*) plat_keychain_has "${1#keychain:}" ;;
    env:*)  local v=${1#env:}; [[ $v =~ ^[A-Za-z_][A-Za-z0-9_]*$ && -n ${!v:-} ]] ;;
    dotenv:*) [[ -n $(ai_dotenv "$(g3_expand "${1#dotenv:}")" "$2") ]] ;;
    *) return 1 ;;
  esac
}

ai_providers() { # -> ids to show, in display order (subscriptions first)
  [[ ${G3_NO_AI:-0} == 1 ]] && return 0
  have curl && have jq || return 0
  local id want=${CFG[providers]:-auto}
  for id in "${G3_PROVIDERS[@]}"; do
    [[ $want == auto ]] || g3_has "$want" "$id" || continue
    g3_section_on "ai-${AI_KIND[$id]}" || continue
    ai_ref_ready "$(ai_ref "$id")" "$id" && printf '%s\n' "$id"
  done
  return 0
}

ai_secret() { # id [jq-path] -> secret from the provider's referenced credential
  # jq-path finds the token in a CLI's JSON login; an API key is the whole secret
  local ref; ref=$(ai_ref "$1")
  case $ref in
    file:*) jq -r "${2:-} // empty" "$(g3_expand "${ref#file:}")" 2>/dev/null ;;
    keychain:*) if [[ -n ${2:-} ]]; then plat_keychain_read "${ref#keychain:}" | jq -r "$2 // empty" 2>/dev/null
                else plat_keychain_read "${ref#keychain:}"; fi ;;
    env:*)  local v=${ref#env:}; printf '%s' "${!v:-}" ;;
    dotenv:*) ai_dotenv "$(g3_expand "${ref#dotenv:}")" "$1" ;;
  esac
}

ai_hint_key() { # id -> how to fix an API key, naming the place in use: "check ~/.openrouter.env"
  local ref at; ref=$(ai_ref "$1")
  case $ref in
    env:*) at=${ref#env:} ;;
    keychain:*) at="the Keychain" ;;
    *:*) at=$(g3_tilde "$(g3_expand "${ref#*:}")") ;;
    *) at=${AI_ENV[$1]%% *} ;;
  esac
  # "Key    rejected · check " leaves 22 of the panel's 46 columns
  if (( ${#at} <= 22 )); then printf 'check %s' "$at"; else printf 'see g3rm0n setup --show'; fi
}

# ---- transport ---------------------------------------------------------------

ai_get() { # url header-lines -> AI_BODY AI_CODE AI_RETRY_AFTER
  # request headers travel on stdin so tokens never appear in the process list;
  # response headers come first (-D -) so a 429's Retry-After can be honoured
  local out hdr re=$'(^|\n)[Rr][Ee][Tt][Rr][Yy]-[Aa][Ff][Tt][Ee][Rr]:[[:space:]]*([0-9]+)'
  out=$(curl -s -m 6 -D - -w '\n%{http_code}' -H @- "$1" <<<"$2")
  AI_CODE=${out##*$'\n'} out=${out%$'\n'*}
  [[ $AI_CODE =~ ^[0-9]+$ ]] || AI_CODE=000
  hdr=${out%%$'\r\n\r\n'*}
  if [[ $hdr != "$out" ]]; then AI_BODY=${out#*$'\r\n\r\n'}; else AI_BODY=$out hdr=""; fi
  AI_RETRY_AFTER=""
  [[ $hdr =~ $re ]] && AI_RETRY_AFTER=${BASH_REMATCH[2]}
  return 0
}

# ISO 8601 ("2026-10-18T17:00:00.123+00:00", "...Z") -> epoch seconds, in jq so it
# behaves the same with GNU and BSD date. null or unparsable -> 0.
# shellcheck disable=SC2016  # jq program: $m is a jq variable
AI_JQ_EPOCH='def epoch: if type != "string" then 0 else
  (capture("^(?<d>[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2})(\\.[0-9]+)?(?<z>Z|[+-][0-9]{2}:?[0-9]{2})?$")
   // null) as $m | if $m == null then 0 else
  (($m.d + "Z") | fromdateiso8601) - (if ($m.z // "Z") == "Z" then 0 else
    (($m.z[1:3] | tonumber) * 3600 + ($m.z[-2:] | tonumber) * 60) * (if $m.z[0:1] == "-" then -1 else 1 end) end)
  end end;'

# ---- subscription providers --------------------------------------------------

ai_claude_plan() { # subscriptionType rateLimitTier -> plan label
  # subscriptionType is the plan (pro, max, team, ...). rateLimitTier is an internal
  # rate-limit bucket that can hold code names unrelated to the plan, so it is shown
  # only when it refines the plan ("max" + "default_claude_max_5x" -> "max 5x")
  local sub=$1 tier=$2
  tier=${tier#default_}; tier=${tier#claude_}; tier=${tier//_/ }
  if [[ -z $sub ]]; then printf '%s' "$tier"
  elif [[ $tier == "$sub "* ]]; then printf '%s' "$tier"
  else printf '%s' "$sub"; fi
}

ai_fetch_claude() {
  local tok plan p1 r1 p2 r2
  tok=$(ai_secret claude '.claudeAiOauth.accessToken')
  [[ -n $tok ]] || { AI_CODE=nologin; return; }
  ai_get https://api.anthropic.com/api/oauth/usage \
    "Authorization: Bearer $tok"$'\n'"anthropic-beta: oauth-2025-04-20"
  [[ $AI_CODE == 200 ]] || return
  plan=$(ai_claude_plan "$(ai_secret claude '.claudeAiOauth.subscriptionType')" \
    "$(ai_secret claude '.claudeAiOauth.rateLimitTier')")
  IFS=$'\t' read -r p1 r1 p2 r2 < <(jq -r "$AI_JQ_EPOCH"' [(.five_hour.utilization // 0), (.five_hour.resets_at | epoch),
      (.seven_day.utilization // 0), (.seven_day.resets_at | epoch)] | @tsv' <<<"$AI_BODY" 2>/dev/null)
  [[ -n $p1 ]] || { AI_CODE=bad; return; }
  printf -v AI_ROW '%s\t%s\t%s\t%s\t%s\t%s\t%s' "${plan:-?}" "$p1" 18000 "$r1" "$p2" 604800 "$r2"
}
ai_hint_claude() { printf 'run claude to sign in again'; }

ai_fetch_codex() {
  local tok acc
  tok=$(ai_secret codex '.tokens.access_token')
  acc=$(ai_secret codex '.tokens.account_id')
  [[ -n $tok ]] || { AI_CODE=nologin; return; }
  ai_get https://chatgpt.com/backend-api/wham/usage \
    "Authorization: Bearer $tok"$'\n'"User-Agent: codex-cli${acc:+$'\n'ChatGPT-Account-Id: $acc}"
  [[ $AI_CODE == 200 ]] || return
  AI_ROW=$(jq -r '.rate_limit as $r | [(.plan_type // "?"),
      ($r.primary_window.used_percent // 0), ($r.primary_window.limit_window_seconds // 18000),
      ($r.primary_window.reset_at // 0),
      ($r.secondary_window.used_percent // 0), ($r.secondary_window.limit_window_seconds // 604800),
      ($r.secondary_window.reset_at // 0)] | @tsv' <<<"$AI_BODY" 2>/dev/null)
  [[ -n $AI_ROW ]] || AI_CODE=bad
}
ai_hint_codex() { printf 'run codex login'; }

# Z.ai answers errors with HTTP 200 and the real code in the body. Limit units:
# 3 = 5h tokens, 6 = weekly tokens, 5 = monthly tool calls (shown when no weekly cap).
ai_fetch_zai() {
  local key; key=$(ai_secret zai)
  [[ -n $key ]] || { AI_CODE=nologin; return; }
  ai_get https://api.z.ai/api/monitor/usage/quota/limit "Authorization: Bearer $key"
  [[ $AI_CODE == 200 ]] || return
  AI_CODE=$(jq -r '.code // 200' <<<"$AI_BODY" 2>/dev/null)
  [[ $AI_CODE == 200 ]] || return
  AI_ROW=$(jq -r '.data as $d | def lim($u): ($d.limits // [] | map(select(.unit == $u)) | first);
      lim(3) as $h | (lim(6) // lim(5)) as $w |
      [($d.level // "?"),
       ($h.percentage // 0), 18000, (($h.nextResetTime // 0) / 1000 | floor),
       ($w.percentage // 0), (if $w.unit == 6 then 604800 else "Tools" end),
       (($w.nextResetTime // 0) / 1000 | floor)] | @tsv' <<<"$AI_BODY" 2>/dev/null)
  [[ -n $AI_ROW ]] || AI_CODE=bad
}
ai_hint_zai() { ai_hint_key zai; }

# ---- credit providers --------------------------------------------------------

# DeepSeek reports a balance only (no spend history): topped-up vs granted split.
ai_fetch_deepseek() {
  local key; key=$(ai_secret deepseek)
  [[ -n $key ]] || { AI_CODE=nologin; return; }
  ai_get https://api.deepseek.com/user/balance "Authorization: Bearer $key"$'\n'"Accept: application/json"
  [[ $AI_CODE == 200 ]] || return
  AI_ROW=$(jq -r '(.balance_infos // [] | (map(select(.currency == "USD")) + .) | first) as $b
      | select($b != null)
      | ({"USD": "$", "CNY": "¥"}[$b.currency] // "") as $s
      | [$b.currency, $b.total_balance, "-", "-", "-", "-", "Split",
         ("topped up \($s)\($b.topped_up_balance) · granted \($s)\($b.granted_balance)"
          + (if .is_available == false then " · paused" else "" end))] | @tsv' <<<"$AI_BODY" 2>/dev/null)
  [[ -n $AI_ROW ]] || AI_CODE=bad
}
ai_hint_deepseek() { ai_hint_key deepseek; }

# OpenRouter: account credits from /credits, spend windows and key cap from /key.
ai_fetch_openrouter() {
  local key key_body credits='{}'
  key=$(ai_secret openrouter)
  [[ -n $key ]] || { AI_CODE=nologin; return; }
  ai_get https://openrouter.ai/api/v1/key "Authorization: Bearer $key"
  [[ $AI_CODE == 200 ]] || return
  key_body=$AI_BODY
  ai_get https://openrouter.ai/api/v1/credits "Authorization: Bearer $key"
  [[ $AI_CODE == 200 ]] && credits=$AI_BODY   # optional: falls back to the key's own limit
  AI_CODE=200
  AI_ROW=$(jq -rn --argjson k "$key_body" --argjson c "$credits" '
      ($k.data // {}) as $d | ($c.data // {}) as $a
      | (if $a.total_credits != null then [($a.total_credits - ($a.total_usage // 0)), $a.total_credits]
         elif $d.limit_remaining != null then [$d.limit_remaining, $d.limit]
         else ["-", "-"] end) as $bal
      | ["USD", $bal[0], $bal[1],
         ($d.usage_daily // "-"), ($d.usage_weekly // "-"), ($d.usage_monthly // "-"), "Key",
         ((if $d.limit == null then "no spend cap" else "cap $\($d.limit)" end)
          + (if $d.is_free_tier then " · free tier" else "" end))] | @tsv' 2>/dev/null)
  [[ -n $AI_ROW ]] || AI_CODE=bad
}
ai_hint_openrouter() { ai_hint_key openrouter; }

# ElevenLabs: the plan's credits for this period, and when they reset. /v1/user has the same
# numbers, but also the name, email and user id, so it is not asked.
ai_fetch_elevenlabs() {
  local key; key=$(ai_secret elevenlabs)
  [[ -n $key ]] || { AI_CODE=nologin; return; }
  ai_get https://api.elevenlabs.io/v1/user/subscription "xi-api-key: $key"
  if [[ $AI_CODE == 401 || $AI_CODE == 403 ]]; then
    # a restricted key gets the same 401 as a wrong one: only the body tells them apart
    jq -e '[.detail.status?, .detail.code?] | any(. == "missing_permissions" or . == "insufficient_permissions")' \
      <<<"$AI_BODY" >/dev/null 2>&1 && AI_CODE=noscope
    if [[ $AI_CODE == noscope ]]; then
      # A restricted key may still read daily usage. Keep the UTC date with cached totals.
      local now=$EPOCHSECONDS
      ai_get "https://api.elevenlabs.io/v1/usage/character-stats?start_unix=$(((now - now % 86400) * 1000))&end_unix=$((now * 1000))&metric=credits" "xi-api-key: $key"
      case $AI_CODE in
        401|403|404|405|410) AI_CODE=noscope ;;
        200)
          AI_ROW=$(jq -r --argjson now "$now" '
            .usage.All | select(type == "array" and length > 0 and all(.[]; type == "number" and . >= 0))
            | ["usage", (add | floor), ($now | strftime("%Y-%m-%d"))] | @tsv' <<<"$AI_BODY" 2>/dev/null)
          [[ -n $AI_ROW ]] || AI_CODE=bad ;;
      esac
    fi
    return
  fi
  [[ $AI_CODE == 200 ]] || return
  # tier can be an internal name ("scale_2024_08_10"); at most one note fits beside it
  AI_ROW=$(jq -r 'select((.character_count | type) == "number" and (.character_limit | type) == "number")
      | (.current_overage.currency? // "usd" | ascii_upcase) as $cur
      | (((.current_overage.amount? // 0 | tonumber?) // 0) * 100 | round) as $over
      | ("\($over / 100 | floor).\($over % 100 + 100 | tostring | .[1:])") as $amount
      | (if $over > 0 then "overage " + (if $cur == "USD" then "$" + $amount else $amount + " " + $cur end)
         else {"past_due": "past due", "incomplete": "payment incomplete", "free_disabled": "disabled",
               "trialing": "trial"}[.status // ""] end) as $note
      | (.tier // "?" | tostring | sub("_[0-9]{4}_[0-9]{2}_[0-9]{2}$"; "") | gsub("_"; " ") | .[0:16]) as $plan
      | ["credits", (.character_limit - .character_count | floor), (.character_limit | floor), "-", "-", "-", "Plan",
         $plan + (if $note then " · " + $note else "" end),
         (.next_character_count_reset_unix | if type == "number" then floor else 0 end)] | @tsv' <<<"$AI_BODY" 2>/dev/null)
  [[ -n $AI_ROW ]] || AI_CODE=bad
}
ai_hint_elevenlabs() { ai_hint_key elevenlabs; }

# ---- cache + background refresh ----------------------------------------------

ai_ttl_r() { # id -> REPLY: seconds between calls: config <id>.refresh, else AI_REFRESH, else AI_TTL (60 at least)
  local v=${CFG[$1.refresh]:-}
  [[ $v =~ ^[0-9]+$ ]] || v=${AI_REFRESH[$1]:-$AI_TTL}   # unset or not a number: the default
  (( v < 60 )) && v=60
  printf -v REPLY '%d' "$v"
}
ai_ttl() { ai_ttl_r "$1"; printf '%s' "$REPLY"; }

# AI_DIR/<id>.status holds "code next-attempt-epoch consecutive-429s". It is shared by
# every running g3rm0n, so they all wait for the same next attempt.
ai_stale() { # id -> true when the provider may be called again
  local f=$AI_DIR/$1.status t code="" next="" ttl
  [[ -e $f ]] || return 0
  read -r code next _ <"$f" 2>/dev/null
  if [[ $next =~ ^[0-9]+$ ]] && (( next > 0 )); then (( EPOCHSECONDS >= next )); return; fi
  # a status file from before 0.1.6 holds only the code
  ai_ttl_r "$1"; ttl=$REPLY; [[ $code == 429 ]] && ttl=$(( ttl * 5 ))
  t=$(plat_mtime "$f"); t=${t:-0}
  (( EPOCHSECONDS - t >= ttl ))
}

ai_backoff() { # id consecutive-429s retry-after -> seconds to wait after a rate limit
  local ttl base wait n=$2
  ttl=$(ai_ttl "$1"); base=$(( ttl > 300 ? ttl : 300 ))
  wait=$base
  while (( n > 1 && wait < AI_BACKOFF_MAX )); do wait=$(( wait * 2 )); n=$(( n - 1 )); done
  (( wait > AI_BACKOFF_MAX )) && wait=$AI_BACKOFF_MAX
  # the server's own Retry-After wins when it asks for longer (capped at 6 hours)
  if [[ $3 =~ ^[0-9]+$ ]] && (( $3 > wait )); then wait=$(( $3 < 21600 ? $3 : 21600 )); fi
  printf '%d' "$wait"
}

ai_refresh() { # id -> AI_DIR/<id>.row (only on success) and AI_DIR/<id>.status
  local id=$1 AI_CODE="" AI_BODY="" AI_ROW="" AI_RETRY_AFTER="" lock t
  local pcode="" pnext="" pfails="" fails=0 next
  mkdir -p "$AI_DIR" && chmod 700 "$AI_DIR"
  # one refresh per provider at a time, across every running g3rm0n
  lock=$AI_DIR/$id.lock
  if ! mkdir "$lock" 2>/dev/null; then
    t=$(plat_mtime "$lock"); (( EPOCHSECONDS - ${t:-0} < 60 )) && return 0
    rm -rf "$lock"; mkdir "$lock" 2>/dev/null || return 0   # a lock left by a killed run
  fi
  if ! ai_stale "$id"; then rmdir "$lock" 2>/dev/null; return 0; fi   # someone just did it
  "ai_fetch_$id"
  [[ -r $AI_DIR/$id.status ]] && read -r pcode pnext pfails <"$AI_DIR/$id.status"
  if [[ $AI_CODE == 429 ]]; then
    [[ $pcode == 429 && $pfails =~ ^[0-9]+$ ]] && fails=$pfails
    fails=$(( fails + 1 ))
    next=$(( EPOCHSECONDS + $(ai_backoff "$id" "$fails" "$AI_RETRY_AFTER") ))
  else
    next=$(( EPOCHSECONDS + $(ai_ttl "$id") ))
  fi
  [[ $AI_CODE == 200 && -n $AI_ROW ]] && printf '%s\n' "$AI_ROW" >"$AI_DIR/$id.row"
  printf '%s %s %s\n' "$AI_CODE" "$next" "$fails" >"$AI_DIR/$id.status.$$" && mv -f "$AI_DIR/$id.status.$$" "$AI_DIR/$id.status"
  rmdir "$lock" 2>/dev/null
  return 0
}

ai_tick() { # id [sync] -> start a refresh when due; never blocks a live frame
  ai_stale "$1" || return 0
  if [[ ${2:-} == sync ]]; then ai_refresh "$1"; return; fi
  local pid=${AI_PID[$1]:-}
  [[ -n $pid ]] && kill -0 "$pid" 2>/dev/null && return 0
  ai_refresh "$1" &
  AI_PID[$1]=$!
}

# ---- panels --------------------------------------------------------------------

ai_win_label_r() { # seconds -> REPLY: "5h" / "Week" / "30d"; a non-number is already a label
  local s=$1
  [[ $s =~ ^[0-9]+$ ]] || { REPLY=$s; return; }
  if (( s == 604800 )); then REPLY=Week
  elif (( s % 86400 == 0 )); then printf -v REPLY '%dd' $(( s / 86400 ))
  else printf -v REPLY '%dh' $(( s / 3600 )); fi
}
ai_win_label() { ai_win_label_r "$1"; printf '%s' "$REPLY"; }

ai_money_r() { # currency amount -> REPLY: "$8.20" / "¥12.34" / "12.34 EUR" / "108K" (credits); "-" passes through
  [[ -z $2 || $2 == - ]] && { REPLY=-; return; }
  [[ $1 == credits ]] && { g3_count_short_r "$(( $2 > 0 ? $2 : 0 ))"; return; }   # over the limit: none left
  local n; printf -v n '%.2f' "$2" 2>/dev/null || n=$2
  case $1 in USD) REPLY="\$$n" ;; CNY) REPLY="¥$n" ;; *) REPLY="$n $1" ;; esac
}
ai_money() { ai_money_r "$@"; printf '%s' "$REPLY"; }

ai_window_row_r() { # pct window reset_epoch -> REPLY: one window row
  local note="window idle" pct=$1 label bar
  if (( $3 > 0 && $3 <= EPOCHSECONDS )); then
    # the cached window has reset since it was read: a new one starts empty (an
    # estimate, marked "~", until the next successful refresh)
    g3_ago_r $(( EPOCHSECONDS - $3 ))
    pct="~0" note="new window · reset $REPLY ago"
  elif (( $3 > 0 )); then
    g3_duration_r $(( $3 - EPOCHSECONDS ))
    note="resets in $REPLY"
  fi
  ai_win_label_r "$2"; ui_label_r "$REPLY"; label=$REPLY
  ui_bar_r "${pct#\~}" 10; bar=$REPLY
  ui_pct_r "$pct"
  REPLY="$label$bar $REPLY ${c_dim}· ${note}${c_off}"
}
ai_window_row() { ai_window_row_r "$@"; printf '%s' "$REPLY"; }

ai_title() { # id -> "AI Tokens · Claude" / "AI Credits · OpenRouter"
  if [[ ${AI_KIND[$1]} == credits ]]; then printf 'AI Credits · %s' "${AI_NAME[$1]}"
  else printf 'AI Tokens · %s' "${AI_NAME[$1]}"; fi
}
ai_icon() { if [[ ${AI_KIND[$1]} == credits ]]; then printf '◆'; else printf '✦'; fi; }

# Two readings the panels need cost a process each: when the cached numbers were
# written (stat) and how much of a prepaid balance is spent (awk does the decimals).
# Both change only when a refresh rewrote the files, so they are kept until then.
declare -gA AI_SEEN=() AI_ROW_AT=() AI_SPENT_OF=() AI_SPENT=()

ai_row_time_r() { # id status-line -> REPLY: when the cached row was written (epoch, may be empty)
  # every refresh rewrites the status file, so the same status means the same row
  if [[ ${AI_SEEN[$1]:-} != "$2" || -z ${AI_ROW_AT[$1]:-} ]]; then
    AI_ROW_AT[$1]=$(plat_mtime "$AI_DIR/$1.row")
    AI_SEEN[$1]=$2
  fi
  REPLY=${AI_ROW_AT[$1]}
}

ai_spent_r() { # id left total -> REPLY: percent spent, empty when there is no total
  local key="$2/$3"
  if [[ ${AI_SPENT_OF[$1]:-} != "$key" ]]; then
    AI_SPENT[$1]=""
    if [[ $3 != - && $2 != - ]] && awk -v t="$3" 'BEGIN { exit !(t > 0) }'; then
      AI_SPENT[$1]=$(awk -v l="$2" -v t="$3" 'BEGIN { p = (t - l) * 100 / t; if (p < 0) p = 0; printf "%d", p }')
    fi
    AI_SPENT_OF[$1]=$key
  fi
  REPLY=${AI_SPENT[$1]}
}

# Naming the place a key came from means looking for it again, so the hint is worked out
# once per refresh too, never per frame.
declare -gA AI_HINT_AT=() AI_HINT=()

ai_hint_r() { # id status-line -> REPLY: how to fix this provider's credential
  if [[ ${AI_HINT_AT[$1]:-} != "$2" ]]; then AI_HINT[$1]=$("ai_hint_$1"); AI_HINT_AT[$1]=$2; fi
  REPLY=${AI_HINT[$1]}
}

# ai_panel id -> PANEL_BODY + PANEL_SUM in the standard layout for its kind.
# Cached numbers always stay on screen. When they aren't fresh, the panel says how
# old they are and when the next attempt is ("12m ago · retry 4m"), instead of
# hiding them behind an error; a Status row appears only when there is nothing to
# show yet, or when the user has to act (login expired or missing).
ai_panel() {
  local id=$1 kind=${AI_KIND[$1]} code="" next="" rest="" what="Login" bad="expired" note="" age wait
  [[ $kind == credits ]] && { what="Key"; bad="rejected"; }
  PANEL_BODY=() PANEL_SUM=""
  [[ -r $AI_DIR/$id.status ]] && read -r code next rest <"$AI_DIR/$id.status"
  rest="$code $next $rest"
  [[ $next =~ ^[0-9]+$ ]] || next=0
  wait=$(( next > EPOCHSECONDS ? next - EPOCHSECONDS : 0 ))
  case $code in
    401|403) ai_hint_r "$id" "$rest"
             panel_row "$what" "${c_yellow}${bad}${c_off} ${c_dim}· ${REPLY}${c_off}"
             PANEL_SUM="${c_yellow}${what,,} ${bad}${c_off}" ;;
    nologin) ai_hint_r "$id" "$rest"
             panel_row "$what" "${c_dim}missing · ${REPLY}${c_off}"
             PANEL_SUM="${what,,} missing" ;;
    noscope) panel_row "$what" "${c_yellow}no access${c_off} ${c_dim}· allow ${AI_SCOPE[$id]} on the key${c_off}"
             PANEL_SUM="${c_yellow}no access${c_off}" ;;
  esac
  if [[ ! -r $AI_DIR/$id.row ]]; then
    case $code in
      000) panel_row Status "${c_dim}offline · retrying${c_off}"; PANEL_SUM="offline" ;;
      429) g3_ago_r "$wait"
           panel_row Status "${c_yellow}rate limited${c_off} ${c_dim}· retrying in $REPLY${c_off}"
           PANEL_SUM="${c_yellow}rate limited${c_off}" ;;
      401|403|nologin|noscope) ;;
      *) PANEL_BODY+=("${c_dim}fetching usage…${c_off}"); PANEL_SUM="fetching…" ;;
    esac
    return
  fi
  ai_row_time_r "$id" "$rest"; age=$(( EPOCHSECONDS - ${REPLY:-$EPOCHSECONDS} ))
  ai_ttl_r "$id"
  if [[ $code != 200 ]] || (( age > 2 * REPLY )); then
    g3_ago_r "$age"
    note="${c_dim}· $REPLY ago${c_off}"
    case $code in
      429) g3_ago_r "$wait"; note+=" ${c_dim}·${c_off} ${c_yellow}retry $REPLY${c_off}" ;;
      000) note+=" ${c_dim}· offline${c_off}" ;;
    esac
  fi
  "ai_body_$kind" "$id"
}

ai_body_tokens() { # appends to PANEL_BODY: both windows, then headroom in the short one
  local plan p1 w1 r1 p2 w2 r2 left est="" l1 l2
  IFS=$'\t' read -r plan p1 w1 r1 p2 w2 r2 <"$AI_DIR/$1.row"
  ai_window_row_r "$p1" "$w1" "$r1"; PANEL_BODY+=("$REPLY")
  ai_window_row_r "$p2" "$w2" "$r2"; PANEL_BODY+=("$REPLY")
  # a window that has reset since the last read starts over (estimate until refreshed)
  (( r1 > 0 && r1 <= EPOCHSECONDS )) && { p1=0; est="~"; }
  (( r2 > 0 && r2 <= EPOCHSECONDS )) && p2=0
  left=$(( 100 - ${p1%.*} )); (( left < 0 )) && left=0
  ai_win_label_r "$w1"; l1=$REPLY
  panel_row Left "${c_bold}${est}${left}%${c_off} of $l1 window ${note:-${c_dim}· ${plan} plan${c_off}}"
  ai_win_label_r "$w2"; l2=$REPLY; [[ $l2 == Week ]] && l2=wk
  ui_tone_r "${p1%.*}"
  [[ -n $PANEL_SUM ]] || PANEL_SUM="$l1 ${REPLY}${est}${p1%.*}%${c_off} · ${l2,,} ${p2%.*}%"
}

ai_body_credits() { # appends to PANEL_BODY: balance, spend, provider detail
  local cur left total day week month label detail reset pct bar p m_left m
  IFS=$'\t' read -r cur left total day week month label detail reset <"$AI_DIR/$1.row"
  if [[ $cur == usage ]]; then
    g3_count_r "${left%%.*}"; m_left=$REPLY
    panel_row Used "${c_bold}$m_left credits${c_off}"
    panel_row Date "$total UTC"
    if [[ -n $note ]]; then panel_row Status "${note/#${c_dim}· /${c_dim}}"; fi
    [[ -n $PANEL_SUM ]] || PANEL_SUM="$m_left used · $total UTC"
    return 0
  fi
  ai_money_r "$cur" "$left"; m_left=$REPLY
  ai_spent_r "$1" "$left" "$total"; pct=$REPLY
  if [[ -n $pct ]]; then
    ui_bar_r "$pct" 10; bar=$REPLY
    ui_pct_r "$pct"; p=$REPLY
    ai_money_r "$cur" "$total"
    panel_row Spent "$bar $p ${c_dim}·${c_off} ${c_bold}$m_left${c_off}${c_dim} left of $REPLY${c_off}"
  else
    m="prepaid balance"; [[ $cur == credits ]] && m="plan credits"
    panel_row Left "${c_bold}$m_left${c_off} ${c_dim}· ${m}${c_off}"
  fi
  if [[ $cur == credits ]]; then
    g3_count_r $(( total - left )); m="$REPLY ${c_dim}used"
    # after the reset the old numbers stay until the next reading: unused credits may
    # carry over, so the new allowance can't be guessed
    if (( ${reset:-0} > EPOCHSECONDS )); then g3_duration_r $(( reset - EPOCHSECONDS )); m+=" · resets in $REPLY"
    elif (( ${reset:-0} > 0 )); then g3_ago_r $(( EPOCHSECONDS - reset )); m+=" · reset $REPLY ago"; fi
    panel_row Usage "$m${c_off}"
  elif [[ $day == - && $week == - && $month == - ]]; then
    panel_row Usage "${c_dim}not reported by this API${c_off}"
  else
    ai_money_r "$cur" "$day"; m=$REPLY
    ai_money_r "$cur" "$week"; m+=" ${c_dim}day ·${c_off} $REPLY"
    ai_money_r "$cur" "$month"; m+=" ${c_dim}wk ·${c_off} $REPLY"
    panel_row Usage "$m ${c_dim}mo${c_off}"
  fi
  # numbers that aren't fresh say so in the last row ("Status 12m ago · retry 4m"),
  # which keeps every row inside the panel width
  if [[ -n $note ]]; then panel_row Status "${note/#${c_dim}· /${c_dim}}"
  else panel_row "$label" "${c_dim}${detail}${c_off}"; fi
  [[ -n $PANEL_SUM ]] || PANEL_SUM="$m_left left"
}
