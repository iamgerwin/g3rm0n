#!/usr/bin/env bash
# AI refresh policy tests: how often providers are called, what happens after a rate
# limit, and what the panels show meanwhile. Uses the mock curl (tests/mock/curl) and
# its request log to count real API calls. No network, no real credentials.
set -uo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
# shellcheck source=tests/lib/common.sh
source "$root/tests/lib/common.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

pass=0 fail=0
check() { # description command...
  local desc=$1; shift
  if "$@" >/dev/null 2>&1; then pass=$(( pass + 1 )); printf '  ok    %s\n' "$desc"
  else fail=$(( fail + 1 )); printf '  FAIL  %s\n' "$desc"; show_on_fail "${out:-}"; fi
}
is() { [[ $1 == "$2" ]]; }
contains() { grep -qF -- "$2" <<<"$1"; }
lacks()    { ! grep -qF -- "$2" <<<"$1"; }
near() { (( $1 >= $2 - 5 && $1 <= $2 + 5 )); }    # epoch within a few seconds
not_due() { ! ai_stale "$1"; }
unusable() { ! ai_ref_ready "$(ai_ref "$1")" "$1"; }
fits() { local r; for r in "$@"; do (( $(ui_len "$r") <= 46 )) || return 1; done; }   # rows... -> all inside a panel

# the modules are sourced here, so the character set g3rm0n sets for itself is set too
[[ ${LC_ALL:-${LC_CTYPE:-${LANG:-}}} == *[Uu][Tt][Ff]* ]] || export LC_CTYPE=C.UTF-8
export HOME=$tmp/home XDG_CONFIG_HOME=$tmp/config XDG_CACHE_HOME=$tmp/cache XDG_STATE_HOME=$tmp/state
export PATH="$root/tests/mock:$PATH" NO_COLOR=1 COLUMNS=100 G3_MOCK_LOG=$tmp/requests
unset CLAUDE_CONFIG_DIR CODEX_HOME GLM_API_KEY ZAI_API_KEY Z_AI_API_KEY DEEPSEEK_API_KEY OPENROUTER_API_KEY \
  ELEVENLABS_API_KEY ELEVEN_API_KEY
mkdir -p "$HOME/.claude"
login() { printf '{"claudeAiOauth":{"accessToken":"%s","subscriptionType":"pro"}}' "$1" >"$HOME/.claude/.credentials.json"; }
calls() { grep -c "${1:-}" "$G3_MOCK_LOG" 2>/dev/null || echo 0; }
login test

echo "g3rm0n AI refresh tests"

# shellcheck source=/dev/null
for m in core ui panel "platform/$(case $(uname -s) in Darwin) echo darwin ;; MINGW*|MSYS*) echo windows ;; *) echo linux ;; esac)" ai; do source "$root/lib/$m.sh"; done
g3_colors; g3_config_load
st=$AI_DIR/claude.status

# ---- how often ------------------------------------------------------------------------
check "interval: Claude waits 5 minutes by default" is "$(ai_ttl claude)" 300
check "interval: ElevenLabs too"                  is "$(ai_ttl elevenlabs)" 300
check "interval: others every minute"            is "$(ai_ttl codex)" 60
CFG[claude.refresh]=900; check "interval: <provider>.refresh in the config" is "$(ai_ttl claude)" 900
CFG[claude.refresh]=10;  check "interval: never below one minute"         is "$(ai_ttl claude)" 60
CFG[claude.refresh]=abc; check "interval: a bad value falls back"         is "$(ai_ttl claude)" 300
unset 'CFG[claude.refresh]'

# ---- backoff after a rate limit ----------------------------------------------------------
check "backoff: first 429 waits 5m"               is "$(ai_backoff claude 1 '')" 300
check "backoff: doubles each time"                is "$(ai_backoff claude 2 '')" 600
check "backoff: ... again"                        is "$(ai_backoff claude 3 '')" 1200
check "backoff: capped at an hour"                is "$(ai_backoff claude 9 '')" 3600
check "backoff: a longer Retry-After wins"        is "$(ai_backoff claude 1 1800)" 1800
check "backoff: a shorter Retry-After doesn't"    is "$(ai_backoff claude 3 60)" 1200
check "backoff: Retry-After capped at 6 hours"    is "$(ai_backoff claude 1 999999)" 21600

# ---- the transport reads Retry-After -------------------------------------------------------
ai_get https://api.anthropic.com/api/oauth/usage $'Authorization: Bearer ratelimited'
check "transport: 429 seen"                       is "$AI_CODE" 429
check "transport: Retry-After read"               is "$AI_RETRY_AFTER" 1800
check "transport: body without headers"           is "${AI_BODY:0:1}" "{"
ai_get https://api.anthropic.com/api/oauth/usage $'Authorization: Bearer test'
check "transport: 200 body is plain JSON"         bash -c "jq -e .five_hour <<<\"\$1\"" _ "$AI_BODY"
check "transport: no Retry-After on success"      is "$AI_RETRY_AFTER" ""
: >"$G3_MOCK_LOG"

# ---- one call per interval, shared by every g3rm0n ------------------------------------------
ai_refresh claude
read -r code next fails <"$st"
check "refresh: success recorded"                 is "$code" 200
check "refresh: next attempt in 5 minutes"        near "$next" $(( EPOCHSECONDS + 300 ))
check "refresh: not due again yet"                not_due claude
ai_tick claude sync; ai_tick claude sync
check "refresh: repeated ticks make no new call"  is "$(calls)" 1
printf '200 1 0\n' >"$st"                       # due (any past epoch)
for _ in 1 2 3 4 5 6; do ai_refresh claude & done; wait
check "refresh: six processes at once make one call" is "$(calls)" 2
mkdir "$AI_DIR/claude.lock"; printf '200 1 0\n' >"$st"
ai_refresh claude
check "refresh: a fresh lock held elsewhere is respected" is "$(calls)" 2
touch -t 202001010000 "$AI_DIR/claude.lock"
ai_refresh claude
check "refresh: a lock left by a killed run is taken over" is "$(calls)" 3
check "refresh: the lock is released"             test ! -e "$AI_DIR/claude.lock"

# ---- rate limited: keep the numbers, wait longer, say when ------------------------------------
login ratelimited; printf '200 1 0\n' >"$st"
ai_refresh claude
read -r code next fails <"$st"
check "429: recorded"                             is "$code" 429
check "429: Retry-After 30m honoured"             near "$next" $(( EPOCHSECONDS + 1800 ))
check "429: counted"                              is "$fails" 1
check "429: last good numbers kept"               test -s "$AI_DIR/claude.row"
ai_panel claude; out=$(printf '%s\n' "${PANEL_BODY[@]}")
check "429 panel: numbers stay on screen"         contains "$out" "42%"
check "429 panel: no alarming Status row"         lacks "$out" "Status"
# (29m when the clock passed a second on the way, which a slow machine does)
check "429 panel: says when it retries"           bash -c "grep -qE 'retry (29|30)m' <<<\"\$1\"" _ "$out"
check "429 panel: says how old the numbers are"   bash -c "grep -qE '(<1m|[0-9]+m) ago' <<<\"\$1\"" _ "$out"
check "429 panel: every row fits the panel"       fits "${PANEL_BODY[@]}"
login ratelimited-noheader
for n in 2 3; do printf '429 1 %d\n' $(( n - 1 )) >"$st"; ai_refresh claude; done
read -r code next fails <"$st"
check "429 again: backoff grows (5m, 10m, 20m)"   near "$next" $(( EPOCHSECONDS + 1200 ))
check "429 again: counted"                        is "$fails" 3
login test; printf '429 1 3\n' >"$st"; ai_refresh claude
read -r code next fails <"$st"
check "success after 429s: back to normal"        bash -c "[[ '$code $fails' == '200 0' ]]"
rm -f "$AI_DIR/claude.row"; login ratelimited; printf '200 1 0\n' >"$st"; ai_refresh claude
ai_panel claude; out=$(printf '%s\n' "${PANEL_BODY[@]}")
check "429 with nothing cached: says so, and when" bash -c "grep -qE 'rate limited · retrying in (29|30)m' <<<\"\$1\"" _ "$out"
login test

# ---- older status files (before 0.1.6) -------------------------------------------------------
printf '429\n' >"$st"
check "legacy status: a fresh 429 isn't retried"  not_due claude
touch -t 202001010000 "$st"
check "legacy status: an old one is"              ai_stale claude

# ---- where an API key is found --------------------------------------------------------------
# (fake keys; HOME and XDG_CONFIG_HOME are the temp folders set above)
key_in() { printf '%b' "$1" >"$tmp/key.env"; ai_dotenv "$tmp/key.env" openrouter; }   # file text -> the key read
check "key file: NAME=value"                      is "$(key_in 'OPENROUTER_API_KEY=k1\n')" k1
check "key file: export NAME=value"               is "$(key_in 'export OPENROUTER_API_KEY=k1\n')" k1
check "key file: double quotes"                   is "$(key_in 'OPENROUTER_API_KEY="k1"\n')" k1
check "key file: single quotes, then a comment"   is "$(key_in "OPENROUTER_API_KEY='k1' # mine\n")" k1
check "key file: spaces around ="                 is "$(key_in '  OPENROUTER_API_KEY = k1  \n')" k1
check "key file: a comment after the value"       is "$(key_in 'OPENROUTER_API_KEY=k1 # mine\n')" k1
check "key file: Windows line endings"            is "$(key_in 'A=1\r\nOPENROUTER_API_KEY=k1\r\n')" k1
check "key file: a byte order mark"               is "$(key_in '\xef\xbb\xbfOPENROUTER_API_KEY=k1\n')" k1
check "key file: no final newline"                is "$(key_in 'A=1\nOPENROUTER_API_KEY=k1')" k1
check "key file: the last line wins"              is "$(key_in 'OPENROUTER_API_KEY=old\nOPENROUTER_API_KEY=new\n')" new
check "key file: every character a token may hold" is "$(key_in 'OPENROUTER_API_KEY=sk-or_v1.A~b+c/d==\n')" 'sk-or_v1.A~b+c/d=='
check "key file: a commented-out key is not set"  is "$(key_in '# OPENROUTER_API_KEY=k1\n')" ""
check "key file: an empty key is not set"         is "$(key_in 'OPENROUTER_API_KEY=\n')" ""
check "key file: other names are ignored"         is "$(key_in 'MY_OPENROUTER_API_KEY=x\nOPENROUTER_API_KEY_OLD=y\n')" ""
check "key file: a command is not a key"          is "$(key_in "OPENROUTER_API_KEY=\$(touch $tmp/ran)\n")" ""
check "key file: ... and never runs"              test ! -e "$tmp/ran"
# shellcheck disable=SC2016  # a literal ${OTHER}
check "key file: a variable is not a key"         is "$(key_in 'OPENROUTER_API_KEY=${OTHER}\n')" ""
check "key file: a password manager reference is not a key" is "$(key_in 'OPENROUTER_API_KEY=op://vault/item/key\n')" ""
check "key file: a value with spaces is not a key" is "$(key_in 'OPENROUTER_API_KEY="k1 x: y"\n')" ""
printf 'Z_AI_API_KEY=k3\nGLM_API_KEY=k1\n' >"$tmp/key.env"
check "key file: a provider's first name wins"    is "$(ai_dotenv "$tmp/key.env" zai)" k1
check "key file: a folder or a missing file is no key" is "$(ai_dotenv "$tmp" openrouter)$(ai_dotenv "$tmp/none" openrouter)" ""
if mkfifo "$tmp/pipe" 2>/dev/null; then
  # shellcheck disable=SC2016  # expanded by the inner bash
  check "key file: a named pipe is not waited for" with_timeout 5 bash -c 'for m in core ai; do source "$1/lib/$m.sh"; done; [[ -z $(ai_dotenv "$2" openrouter) ]]' _ "$root" "$tmp/pipe"
fi

put() { mkdir -p "$(dirname "$1")"; printf 'OPENROUTER_API_KEY=%s\n' "$2" >"$1"; }
check "places: nowhere"                           is "$(ai_detect openrouter)" ""
put "$HOME/.env" k4;                               check "places: ~/.env" is "$(ai_detect openrouter)" "dotenv:$HOME/.env"
put "$HOME/.openrouter/.env" k3;                   check "places: ~/.<provider>/.env comes before it" is "$(ai_detect openrouter)" "dotenv:$HOME/.openrouter/.env"
put "$HOME/.openrouter.env" k2;                    check "places: then ~/.<provider>.env" is "$(ai_detect openrouter)" "dotenv:$HOME/.openrouter.env"
put "$XDG_CONFIG_HOME/openrouter/.env" "";         check "places: a file with an empty key is passed over" is "$(ai_detect openrouter)" "dotenv:$HOME/.openrouter.env"
put "$XDG_CONFIG_HOME/openrouter/.env" k1;         check "places: then the XDG config folder" is "$(ai_detect openrouter)" "dotenv:$XDG_CONFIG_HOME/openrouter/.env"
check "places: ~/.config without XDG_CONFIG_HOME" is "$(unset XDG_CONFIG_HOME; put "$HOME/.config/openrouter/.env" k1; ai_detect openrouter)" "dotenv:$HOME/.config/openrouter/.env"
check "places: an exported key comes first"       is "$(OPENROUTER_API_KEY=k0 ai_detect openrouter)" "env:OPENROUTER_API_KEY"
check "places: the key is read from there"        is "$(ai_secret openrouter)" k1
check "places: other providers find nothing in it" is "$(ai_detect deepseek)" ""
mkdir -p "$tmp/project"; put "$tmp/project/.env" kp; rm -rf "$XDG_CONFIG_HOME/openrouter" "$HOME/.config" "$HOME/.openrouter" "$HOME/.openrouter.env" "$HOME/.env"
check "places: never the current folder"          is "$(cd "$tmp/project" && ai_detect openrouter)" ""

CFG[openrouter.credentials]="dotenv:$tmp/project/.env"
check "config: a named file is used"              is "$(ai_secret openrouter)" kp
check "config: and usable"                        ai_ref_ready "$(ai_ref openrouter)" openrouter
CFG[openrouter.credentials]="dotenv:$tmp/gone.env"; put "$HOME/.openrouter.env" k2
check "config: a named place never falls back"    is "$(ai_secret openrouter)" ""
check "config: and isn't usable"                  unusable openrouter
CFG[openrouter.credentials]=auto
check "config: auto looks in the usual places"    is "$(ai_secret openrouter)" k2

put "$HOME/.openrouter.env" bad; ai_refresh openrouter; ai_panel openrouter; out=$(printf '%s\n' "${PANEL_BODY[@]}")
check "rejected: the panel names the file"        contains "$out" "Key    rejected · check ~/.openrouter.env"
check "rejected: drawn without subshells"         is "$(count_subshells ai_panel openrouter)" 0
rm -f "$AI_DIR"/openrouter.*; AI_HINT_AT=()   # (two refreshes in one second look like one)
put "$HOME/a/longer/folder/keys.env" bad
CFG[openrouter.credentials]="dotenv:~/a/longer/folder/keys.env"; ai_refresh openrouter; ai_panel openrouter; out=$(printf '%s\n' "${PANEL_BODY[@]}")
check "rejected: a long path points to setup"     contains "$out" "Key    rejected · see g3rm0n setup --show"
check "rejected: and fits the panel"              fits "${PANEL_BODY[@]}"
unset 'CFG[openrouter.credentials]'; rm -rf "$HOME/a" "$HOME/.openrouter.env" "$AI_DIR"/openrouter.*

# ---- a window that reset while waiting -------------------------------------------------------
printf 'pro\t13\t18000\t%d\t11\t604800\t%d\n' $(( EPOCHSECONDS - 600 )) $(( EPOCHSECONDS + 86400 )) >"$AI_DIR/claude.row"
printf '429 %d 1\n' $(( EPOCHSECONDS + 900 )) >"$st"
ai_panel claude; out=$(printf '%s\n' "${PANEL_BODY[@]}")
check "reset: the new window is estimated empty"  contains "$out" "~0%"
check "reset: and marked as new"                  contains "$out" "new window · reset 10m ago"
check "reset: headroom estimated full"            contains "$out" "~100% of 5h window"
check "reset: the weekly window keeps its value"  contains "$out" "11%"
check "reset: folded summary is marked too"       contains "$PANEL_SUM" "~0%"

# ---- fresh numbers look exactly as before ------------------------------------------------------
ai_refresh_now() { printf '200 1 0\n' >"$st"; ai_refresh claude; }
ai_refresh_now; ai_panel claude; out=$(printf '%s\n' "${PANEL_BODY[@]}")
check "fresh: plan shown, no age"                 bash -c "grep -q 'pro plan' <<<\"\$1\" && ! grep -q ' ago' <<<\"\$1\"" _ "$out"

# ---- the Claude plan label comes from subscriptionType, not the rate-limit tier ----------------
check "plan: tier refining the plan is shown"     is "$(ai_claude_plan max default_claude_max_5x)" "max 5x"
check "plan: unrelated tier code name is hidden"  is "$(ai_claude_plan team default_raven)" "team"
check "plan: a tier from another plan is hidden"  is "$(ai_claude_plan team default_claude_max_5x)" "team"
check "plan: plan alone"                          is "$(ai_claude_plan pro '')" "pro"
check "plan: tier alone, as before"               is "$(ai_claude_plan '' default_claude_max_20x)" "max 20x"
check "plan: neither"                             is "$(ai_claude_plan '' '')" ""

# ---- drawing a panel starts no subshell (they are slow on Windows) -------------------------------
ai_refresh_now; export OPENROUTER_API_KEY=test; ai_refresh openrouter
ai_panel claude; ai_panel openrouter   # the first drawing reads what the refresh changed
out="claude: $(count_subshells ai_panel claude) · openrouter: $(count_subshells ai_panel openrouter)"
check "panels: a tokens panel is drawn without subshells"  contains "$out" "claude: 0"
check "panels: a credits panel is drawn without subshells" contains "$out" "openrouter: 0"
unset OPENROUTER_API_KEY

# ---- credit panels say it in their last row ----------------------------------------------------
export OPENROUTER_API_KEY=test
ai_refresh openrouter; printf '000 %d 0\n' $(( EPOCHSECONDS + 60 )) >"$AI_DIR/openrouter.status"
ai_panel openrouter; out=$(printf '%s\n' "${PANEL_BODY[@]}")
check "credits offline: numbers kept"             contains "$out" "\$8.20 left of \$25.00"
check "credits offline: last row says so"         bash -c "tail -n1 <<<\"\$1\" | grep -q '^Status .* ago · offline'" _ "$out"
unset OPENROUTER_API_KEY

# ---- whole numbers: exact and short -------------------------------------------------------------
check "count: exact, with separators"             is "$(g3_count 0) $(g3_count 999) $(g3_count 1000) $(g3_count 12101) $(g3_count 1234567)" "0 999 1,000 12,101 1,234,567"
check "count: short, exact below 10,000"          is "$(g3_count_short 0) $(g3_count_short 9999)" "0 9,999"
check "count: short, three digits"                is "$(g3_count_short 10000) $(g3_count_short 12100) $(g3_count_short 121000) $(g3_count_short 5400000) $(g3_count_short 18000000)" "10K 12.1K 121K 5.40M 18M"
check "count: short, never rounded up"            is "$(g3_count_short 108899) $(g3_count_short 1229999) $(g3_count_short 999999) $(g3_count_short 10099)" "108K 1.22M 999K 10K"
check "count: short, zeros after the point kept"  is "$(g3_count_short 1050000) $(g3_count_short 1000000000)" "1.05M 1B"

# ---- ElevenLabs: a plan's credits, which reset ----------------------------------------------------
el() { # key -> refresh and draw the panel: PANEL_BODY, PANEL_SUM, out
  export ELEVENLABS_API_KEY=$1; rm -f "$AI_DIR"/elevenlabs.*; AI_HINT_AT=()
  ai_refresh elevenlabs; ai_panel elevenlabs; out=$(printf '%s\n' "${PANEL_BODY[@]}")
}
el_row() { # response body -> "code row", the way ai_refresh would keep it
  # shellcheck disable=SC2317  # called by ai_fetch_elevenlabs
  ( body=$1 AI_ROW=""; ai_get() { AI_CODE=200 AI_BODY=$body; }
    ai_fetch_elevenlabs; printf '%s %s' "$AI_CODE" "$AI_ROW" )
}
el fake-key
check "elevenlabs: credits left"                  contains "$out" "10% · 108K left of 121K"
check "elevenlabs: credits used, and the reset"   contains "$out" "Usage  12,101 used · resets in 12d 4h"
check "elevenlabs: plan"                          contains "$out" "Plan   creator"
check "elevenlabs: folded summary"                is "$PANEL_SUM" "108K left"
check "elevenlabs: every row fits the panel"      fits "${PANEL_BODY[@]}"
check "elevenlabs: drawn without subshells"       is "$(count_subshells ai_panel elevenlabs)" 0
el bad
check "elevenlabs: a wrong key"                   contains "$out" "Key    rejected · check ELEVENLABS_API_KEY"
check "elevenlabs: ... fits the panel"            fits "${PANEL_BODY[@]}"
el daily
check "elevenlabs: restricted key sums only All" contains "$out" "12 credits"
check "elevenlabs: UTC date" contains "$out" "$(date -u +%Y-%m-%d) UTC"
check "elevenlabs: usage is not a balance" lacks "$out" "left"
check "elevenlabs: daily summary" contains "$PANEL_SUM" "12 used"
check "elevenlabs: daily panel fits" fits "${PANEL_BODY[@]}"
for k in daily404 daily405 daily410; do
  el "$k"
  check "elevenlabs: missing usage endpoint ($k)" is "$out" "Key    no access · allow User: Read on the key"
done
el dailyfraction
check "elevenlabs: floor after summing daily use" contains "$out" "121,000 credits"
check "elevenlabs: formatted daily summary" contains "$PANEL_SUM" "121,000 used"
el dailybad
check "elevenlabs: malformed usage is discarded" test ! -s "$AI_DIR/elevenlabs.row"
el dailylimit
check "elevenlabs: usage rate limit" contains "$out" "rate limited"
for k in noscope noscope403; do
  el $k
  check "elevenlabs: a key without the permission ($k)" is "$out" "Key    no access · allow User: Read on the key"
  check "elevenlabs: ... fits, and folds ($k)"    is "$PANEL_SUM" "no access"
done
check "elevenlabs: ... fits the panel"            fits "${PANEL_BODY[@]}"
el ratelimited
check "elevenlabs: rate limited"                  contains "$out" "rate limited"
el fake-key; printf '000 %d 0\n' $(( EPOCHSECONDS + 60 )) >"$AI_DIR/elevenlabs.status"
ai_panel elevenlabs; out=$(printf '%s\n' "${PANEL_BODY[@]}")
check "elevenlabs: offline keeps the numbers"     contains "$out" "108K left of 121K"
check "elevenlabs: ... and says so"               contains "$out" "ago · offline"
unset ELEVENLABS_API_KEY; export ELEVEN_API_KEY=fake-key
check "elevenlabs: the second variable name works" is "$(ai_ref elevenlabs)" "env:ELEVEN_API_KEY"
unset ELEVEN_API_KEY; rm -f "$AI_DIR"/elevenlabs.*; ai_refresh elevenlabs; ai_panel elevenlabs; out=$(printf '%s\n' "${PANEL_BODY[@]}")
check "elevenlabs: a key that disappeared"        contains "$out" "Key    missing · check ELEVENLABS_API_KEY"

export ELEVENLABS_API_KEY=fake-key; t=$'\t'
usage() { printf '"character_count":%s,"character_limit":%s' "$1" "$2"; }
check "elevenlabs: no reset reported"             is "$(el_row "{\"tier\":\"free\",$(usage 1000 10000),\"status\":\"free\",\"next_character_count_reset_unix\":null}")" \
  "200 credits${t}9000${t}10000${t}-${t}-${t}-${t}Plan${t}free${t}0"
check "elevenlabs: a dated internal plan name, past due" is "$(el_row "{\"tier\":\"scale_2024_08_10\",$(usage 5 10),\"status\":\"past_due\",\"next_character_count_reset_unix\":1738356858}")" \
  "200 credits${t}5${t}10${t}-${t}-${t}-${t}Plan${t}scale · past due${t}1738356858"
check "elevenlabs: over the limit, with its cost" is "$(el_row "{\"tier\":\"creator\",$(usage 130500 121000),\"current_overage\":{\"amount\":\"1.2\",\"currency\":\"usd\"},\"status\":\"active\"}")" \
  "200 credits${t}-9500${t}121000${t}-${t}-${t}-${t}Plan${t}creator · overage \$1.20${t}0"
check "elevenlabs: a cost in another currency"    contains "$(el_row "{\"tier\":\"pro\",$(usage 2 1),\"current_overage\":{\"amount\":\"12.05\",\"currency\":\"eur\"}}")" "pro · overage 12.05 EUR"
check "elevenlabs: counts missing from the answer" is "$(el_row '{"tier":"free"}')" "bad "
check "elevenlabs: an answer that isn't JSON"     is "$(el_row '<html>')" "bad "

draw() { # row -> the panel for that cached row
  printf '%b\n' "$1" >"$AI_DIR/elevenlabs.row"; printf '200 %d 0\n' $(( EPOCHSECONDS + 60 )) >"$AI_DIR/elevenlabs.status"
  AI_SEEN=() AI_ROW_AT=(); ai_panel elevenlabs; out=$(printf '%s\n' "${PANEL_BODY[@]}")
}
draw "credits\t-9500\t121000\t-\t-\t-\tPlan\tcreator · overage \$1.20\t0"
check "elevenlabs panel: over the limit, none left" contains "$out" "107% · 0 left of 121K"
check "elevenlabs panel: ... and the real use"    contains "$out" "Usage  130,500 used"
check "elevenlabs panel: no reset, none shown"    lacks "$out" "reset"
draw "credits\t0\t0\t-\t-\t-\tPlan\tfree · disabled\t0"
check "elevenlabs panel: a plan without credits"  contains "$out" "Left   0 · plan credits"
draw "credits\t9000\t10000\t-\t-\t-\tPlan\tfree\t$(( EPOCHSECONDS - 630 ))"
check "elevenlabs panel: past the reset, the old numbers stay" contains "$out" "9,000 left of 10K"
check "elevenlabs panel: ... marked"              contains "$out" "1,000 used · reset 10m ago"
draw "credits\t12200000\t18000000\t-\t-\t-\tPlan\tgrowing business · payment incomplete\t$(( EPOCHSECONDS + 2591990 ))"
check "elevenlabs panel: the largest plan fits"   fits "${PANEL_BODY[@]}"
draw "credits\t100000001\t999999999\t-\t-\t-\tPlan\tenterprise\t$(( EPOCHSECONDS + 2591990 ))"
check "elevenlabs panel: a very large one too"    fits "${PANEL_BODY[@]}"
unset ELEVENLABS_API_KEY; rm -f "$AI_DIR"/elevenlabs.*

# ---- end to end: back-to-back runs share one call ------------------------------------------------
rm -rf "$XDG_CACHE_HOME"; : >"$G3_MOCK_LOG"
"$root/g3rm0n" --once -s ai-tokens >/dev/null 2>&1
"$root/g3rm0n" --once -s ai-tokens >/dev/null 2>&1
out=$("$root/g3rm0n" --once -s ai-tokens 2>&1)
check "end to end: three runs, one Claude call"   is "$(calls anthropic)" 1
check "end to end: and the panel"                 contains "$out" "AI Tokens · Claude"

printf '\n%d passed, %d failed\n' "$pass" "$fail"
(( fail == 0 ))
