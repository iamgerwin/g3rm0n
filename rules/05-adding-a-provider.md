# 5. Adding an AI provider

A provider takes a few small edits in `lib/ai.sh` and one line in `lib/core.sh`.

## 1. Decide the kind

| Kind | Use when | Panel |
|------|----------|-------|
| `tokens` | The plan has usage windows, reported as a percentage (5-hour, weekly, monthly) | AI Tokens ✦ |
| `credits` | There is an amount that runs down: credit you bought, or a plan's credits, even when they reset | AI Credits ◆ |

## 2. Register it

- `lib/core.sh`: append the id to `G3_PROVIDERS` and update the matching `G3_SECTION_NOTE`.
- `lib/ai.sh`: add the id to `AI_NAME` (display name) and `AI_KIND`.
- Say where the credential lives:
  - a login file another CLI keeps → add a case to `ai_default_file`;
  - an API key → add `AI_ENV[<id>]="PRIMARY_VAR ALT_VAR"`. It is then found in the
    environment and in the `NAME=value` files of `AI_DOTENV` (`~/.<id>.env` and so on);
  - a CLI that keeps its login in the OS credential store on some platform (as
    Claude Code does on macOS) → add `AI_KEYCHAIN[<id>]="<service name>"` as well.

## 3. Write `ai_fetch_<id>`

It must:

1. Read the secret with `ai_secret <id> [jq-path]` (the path is for a CLI's JSON login;
   leave it out for an API key). If it's empty, set `AI_CODE=nologin` and return.
2. Call `ai_get <url> "<header lines>"` exactly once per endpoint you need. Read-only
   endpoints only (see [Security & privacy](03-security-privacy.md)).
3. Leave `AI_CODE` at the HTTP status. If the API reports errors inside a 200 body,
   copy the real code into `AI_CODE`. If a valid key can lack a permission, set
   `AI_CODE=noscope` for that answer and name the permission in `AI_SCOPE`, so the panel
   doesn't call a good key rejected.
4. On success, set `AI_ROW` to one tab-separated line in the shape for its kind:

```
tokens:   plan  pct1  window1  reset1_epoch  pct2  window2  reset2_epoch
credits:  currency  left  total  spent_day  spent_week  spent_month  label  detail  [reset_epoch]
```

`currency` is a code (`USD`), or `credits` for whole credits instead of money. Then `left`
may be negative (over the limit), the Usage row shows `total - left`, and `reset_epoch`
says when the allowance starts again (`0` when the API doesn't say).

`window` is in seconds (`18000` = 5h, `604800` = Week) or a short literal label.
Use `-` for any value the API doesn't report. Use `0` as a reset epoch only when no
window has started.

## 4. Write `ai_hint_<id>`

Print a few words telling the user how to fix a missing or rejected credential, such
as `run codex login`. For an API key, call `ai_hint_key <id>`: it names the variable or
the file in use (`check DEEPSEEK_API_KEY`, `check ~/.deepseek.env`).

## 5. Nothing to wire up

`dash_register` registers every detected provider as a panel (`ai-<id>`) in its
kind's section. Folding, clicking, `--fold ai-<id>` and the section shortcut work for
it automatically, and the folded title shows the summary that `ai_panel` builds
for its kind.

## 6. Test it

- Add a canned response to `tests/mock/curl`, with placeholders for every identifier.
- Extend `tests/smoke.sh` to render the panel from the mock.
- Check the panel at 100 columns (paired) and 60 columns (stacked).
- Check the `401`, `nologin`, `429` and offline states.
- Update the README's provider table and `CHANGELOG.md`; `tests/docs.sh` fails until
  the provider and its credential variables are in the README.
