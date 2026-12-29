# Changelog

All notable changes to g3rm0n are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [0.2.3] - 2026-12-30

### Fixed

- ElevenLabs keys without User: Read can now show credits used since midnight UTC and the
  date when usage statistics are accessible. Daily totals use whole credits with
  thousands separators. If the endpoint is retired, the permission hint returns.

### Changed

- For contributors: pull requests and pushes to `main` run the macOS tests on macOS 15
  (Intel) instead of macOS 26. GitHub often had no free Apple silicon runner, so those
  tests were cancelled before they started. Release checks still use Apple silicon.

## [0.2.2] - 2026-12-29

### Added

- **ElevenLabs in AI Credits.** The panel shows the plan credits left and used, when they
  reset, and your plan: `10% · 108K left of 121K`, `12,101 used · resets in 12d 4h`. It
  needs an API key with the **User: Read** permission (`ELEVENLABS_API_KEY` or
  `ELEVEN_API_KEY`), and asks every 5 minutes. A key without that permission says
  `no access` instead of `rejected`. If you have run `g3rm0n setup` before, run it again
  or add `elevenlabs` to `providers`.
- **API keys are found in files too.** If a key isn't exported, g3rm0n looks for it in
  `~/.config/<provider>/.env`, `~/.<provider>.env` (such as `~/.elevenlabs.env`),
  `~/.<provider>/.env` and `~/.env`, in that order. This works for every provider that
  uses an API key. The files are read, never run, and `g3rm0n setup --show` names the
  one in use.
- `<provider>.credentials` in the config accepts `auto` (look in the usual places every
  time) and `dotenv:<path>` (a `NAME=value` file of your choice).

### Changed

- `g3rm0n setup` writes `auto` for API keys, so a key can move without its panel
  disappearing. An existing config keeps working as it is.
- If `providers` is `auto` or you have no config, a key in one of the files above now
  adds that provider's panel, and the calls that come with it.
- `Key rejected` names the place the key came from, e.g. `check ~/.openrouter.env`.

### Fixed

- `g3rm0n setup --show` said *not found* for a working credential location set by hand,
  and `g3rm0n setup` overwrote it. Setup now shows it, and keeps it while it works.
- `keychain:<service>` works for a plain API key, not only for a CLI's JSON login.

## [0.2.1] - 2026-12-25

### Changed

- Pull requests and pushes to `main` now run tests on Ubuntu 24.04, macOS 26
  and Windows Server 2025. Published releases still get all six installer checks.

### Fixed

- The Mac quick start now reuses installed bash and jq versions. If bash 5 is
  missing, the installer explains how to proceed when Homebrew has no bottle.
- For contributors: `tests/platform.sh` no longer fails on a machine where
  `CLAUDE_CONFIG_DIR` (or `CODEX_HOME`, or an API key) is set. It now clears them
  like the other suites, so its checks read only their own temp folder.
- For contributors: `tests/docs.sh` (and with it the pre-commit hook) no longer reports
  drift for the keys in your own `~/.config/g3rm0n/config`; it checks the built-in
  config keys only.
- For contributors: a check in `tests/ai.sh` no longer fails now and then on a slow
  machine. It expected "retry 30m" to the minute, and read "retry 29m" when a second
  had passed between two steps.
- For contributors: the release check's Windows jobs no longer fail after a good
  install. The step showed the first lines of `g3rm0n --once` by cutting its output
  short, which ends g3rm0n with an error code.

## [0.2.0] - 2026-12-01

### Added

- **Windows 10 and 11.** g3rm0n now has a Windows backend with the same six system
  panels, health score and AI usage as on Linux and macOS. It runs in the bash that
  Git for Windows ships and reads the real machine through Windows PowerShell (no
  administrator rights, nothing installed or changed): activity of each core, memory
  and page file, drives, disk and network rates, battery, GPU usage, thermal zones,
  the busiest processes, your connection and VPN. Windows keeps no load average, so
  the `Load` row shows the same 1, 5 and 15 minute averages of busy threads plus the
  processor queue.
- **A Windows installer**, for PowerShell and Command Prompt:
  `irm https://raw.githubusercontent.com/iamgerwin/g3rm0n/main/install.ps1 | iex`.
  It installs for the current user, without administrator rights, and puts `g3rm0n`
  on your PATH, so it runs from Command Prompt, PowerShell, Windows Terminal and Git
  Bash. Like `install.sh`, it copies only what g3rm0n needs to run, and only the
  Windows backend. When Git for Windows (whose bash runs g3rm0n) or `jq` (for the AI
  panels) is missing, it asks before installing it with winget; `-NoDeps` only tells
  you what is missing, `-Yes` installs without asking. `-Version`, `-From` and
  `-Uninstall` work as `--version`, `--from` and `--uninstall` do in `install.sh`.
- Hints about API keys are phrased for Command Prompt and PowerShell when g3rm0n is
  started from them: `setx NAME …`, then a new terminal.
- For contributors: `tests/install-windows.sh` covers the Windows installer (its shape
  on any machine; a real install, the launchers, update, PATH and a download on
  Windows in CI), the release check installs on Windows too, and
  `scripts/bump-version.sh` keeps the installer's `-Version` examples current.
- For contributors: the Windows backend is tested on every machine against recorded
  snapshots (`tests/mock/windows/`), and CI runs it natively on Windows 2022 and 2025.

### Changed

- **Much lighter frames.** Drawing one frame started about 180 subshells with every
  panel on; it now starts 3. The screen is drawn exactly as before, with far less
  work on every platform, and on Windows, where a subshell is slow, a frame no longer
  takes over a second. The AI panels also stopped running `stat` and `awk` for every
  frame: they read them again only after a refresh.
- For contributors: formatters come in pairs (`name_r` returns in `REPLY`, `name`
  prints), `panel_row label text` adds a row, and the tests count the subshells of a
  frame (`rules/02-code-style.md`).
- For contributors: CI and the release check run on macOS 15 and 26. GitHub retired
  the macOS 14 runners, so those jobs were cancelled on every run.

## [0.1.8] - 2026-12-01

### Fixed

- **The Claude panel shows your real plan.** It's now read from the login's
  subscription type (`pro`, `max`, `team`, ...) instead of its rate-limit tier, an
  internal value that can hold code names unrelated to your plan (a Team seat showed
  as "raven plan"). The tier is still used when it refines the plan, so Max stays
  "max 5x" or "max 20x".

## [0.1.7] - 2026-10-18

### Changed

- **A clearer header.** It now shows the date and time in your time zone, instead of
  the kernel version:
  `g3rm0n  ● 96 Healthy  workstation · Ubuntu 24.04.1 LTS · Oct 08 | 12:34PM PST`.
  The time updates with every refresh. In a narrow window the OS, host and date give
  way first; the health score and time always stay.
- The README starts with a 30-second, copy-and-paste quick start for Mac and Linux.
  Its sample screens are now generated from g3rm0n's own drawing code, so they always
  match what you'll see.

### Added

- The header is built from parts (`logo`, `health`, `host`, `os`, `kernel`, `date`,
  `time`) that `header` in the config can reorder or trim, e.g.
  `header = logo health time date`. The kernel version is one `header` entry away.
- For contributors:
  - `learnings/dump.md`, a living record of past mistakes and the rules they led to.
    It's imported by `CLAUDE.md`, required reading in `AGENTS.md`, and checked for
    format by `tests/docs.sh`.
  - `scripts/readme-sample.sh` draws the README screens. `tests/docs.sh` fails when
    they drift, and `scripts/bump-version.sh` refreshes them.
  - `lib/header.sh` holds the header components.

## [0.1.6] - 2026-10-18

### Fixed

- **Claude: far fewer "rate limited" states.** Claude's usage endpoint limits frequent
  callers, and g3rm0n asked it every minute, once per open window. Now:
  - Claude is asked every 5 minutes; its 5-hour and weekly numbers move slowly.
    Change this with `claude.refresh` in the config (any provider; never below 60
    seconds).
  - After a rate limit, g3rm0n follows the server's `Retry-After`, or else waits 5,
    then 10, 20 and up to 60 minutes, and returns to normal after a success.
  - Only one g3rm0n at a time calls a provider, and all open windows share its
    result.
- **Rate limited or offline no longer hides your numbers.** The last good reading
  stays on screen with how old it is and when the next try is (`12m ago · retry 4m`),
  instead of a `Status rate limited` row and `stale`. If a window resets while
  g3rm0n waits, the new window is shown as an estimate (`~0%`, `new window`) until
  the next reading.
- **macOS: CPU temperature on Apple silicon.** The Power panel showed `no sensors
  exposed` on M-series Macs. g3rm0n now reads the IOKit temperature sensors, the same
  unprivileged source iStat Menus uses, through JavaScript for Automation. No install
  and no root are needed. Intel Macs still show `no sensors exposed`, because their
  sensors sit in the SMC.

### Added

- `g3rm0n sensors` lists every temperature sensor g3rm0n can read, and which one the
  Temp row shows. On macOS it also says what the system returned, which explains an
  empty list.
- `<provider>.refresh` in the config sets how often that provider is asked, in seconds.

### Changed

- The Temp row prefers the CPU: it shows the hottest CPU sensor, labelled `CPU`, when
  the machine names one (Apple silicon clusters and dies; `coretemp`, `k10temp`,
  `x86_pkg_temp` and similar on Linux). Otherwise it shows the hottest sensor, as
  before, labelled `hottest sensor`.
- For contributors:
  - New suite `tests/ai.sh` covers refresh intervals, backoff, `Retry-After`, the
    shared lock, the panel while rate limited, and window resets.
  - The macOS fixtures cover the IOKit sensors, and `plat_sensors` joins the
    platform contract.

## [0.1.5] - 2026-10-18

### Fixed

- **macOS: two columns and the full height again.** The dashboard measured the
  window with `tput`, which on macOS can't see the terminal from where g3rm0n asked
  and always answered 80×24. So Macs always got one column, the short footer, and
  frames cut at 24 rows. g3rm0n now asks the terminal itself, the same way on every
  platform.
- **macOS: the Claude panel appears.** Claude Code keeps its login in the macOS
  Keychain, so g3rm0n never found it. It now finds the `Claude Code-credentials` item
  (reading only its name), and reads the token only when the panel refreshes.
  `g3rm0n setup` shows `found · macOS Keychain`.
- Folded titles whose summary was too long showed no summary at all. Common on Macs
  (`612 tasks · WindowServer 12%`). Now only the last parts are dropped
  (`612 tasks`).
- Numbers no longer depend on the locale. With a comma-decimal locale (German, French,
  Dutch, …) money showed `$8.2 left of $25,00` and timing could break; g3rm0n now
  formats numbers with `.` everywhere and keeps your character set.
- The folded Disk title on macOS said `/` but showed the data volume; it now says `~`.

### Added

- Credential references can point at the macOS Keychain: `keychain:<service>`.
- Tests:
  - `tests/ui.sh`: the live layout under a stand-in for macOS's `tput` (two columns,
    full height, never overflowing) and summary trimming.
  - `tests/platform.sh`: Keychain logins, the same layout and summaries from both
    backends, and comma-decimal locales.

### Fixed

- The installer no longer fails with `curl: (56) … 403` on networks that share one
  public IP (offices, schools, CI machines). It finds the latest release through
  GitHub's `releases/latest` redirect instead of the rate-limited API, which is
  kept as a fallback.

## [0.1.4] - 2026-10-18

### Fixed

- Clicking anywhere other than a panel title (a panel's rows, the gap between
  columns, empty space) quit the dashboard. Such clicks are now ignored; only a
  title click folds, and only `q` or Ctrl-C quits.
- Updating g3rm0n while it was running (reinstalling, or a `git pull` in a linked
  checkout) could print `syntax error near unexpected token` when it exited,
  because bash went on reading the changed file. g3rm0n now exits without reading
  any further.
- The macOS installer's "Using bash …" line no longer runs the version into the path.

## [0.1.3] - 2026-10-18

### Added

- **macOS support** (macOS 12 or newer, Apple silicon and Intel), with the same
  panels, keys, folding, setup and AI usage as on Linux. A new platform backend reads
  the Mac with its stock tools (`sysctl`, `vm_stat`, `iostat`, `netstat`, `ioreg`,
  `pmset`, `df`, `ps`, `route`) and never needs `sudo`. Memory follows Activity Monitor,
  and the disk panel shows the data volume where your files live. The Apple GPU is shown.
  Where macOS keeps a reading for root, g3rm0n shows the closest one any user can
  get: the core layout instead of per-core load, and no temperature.
- **The installer works on macOS.** The same one-line `curl … | bash` runs with
  macOS's own bash 3.2, finds Homebrew's bash 5 (or says `brew install bash`), and
  gives macOS-style `PATH` hints (`~/.zshrc`, `~/.bash_profile`).
- g3rm0n finds a bash 5 by itself when it's started by an older bash (macOS's
  `/bin/bash`) or by bash in POSIX mode (`sh g3rm0n` where `sh` is bash).
- `install.sh --from DIR` installs offline from an unpacked release or a checkout.
- README: a **Platforms** section that lists what each platform reads and where
  readings differ.

### Changed

- **Only run-time files are installed**: the program, its modules, the backend for
  your operating system, the completions and the license, about 100 KB instead of
  the whole repository. Reinstalling removes files left by older installs, and
  release tarballs no longer carry tests, rules, CI or contributor docs.
- Everything OS-specific moved into platform backends (`lib/platform/linux.sh`,
  `lib/platform/darwin.sh`) behind one documented contract. g3rm0n refuses to start
  with an incomplete backend. Linux output is unchanged.
- Claude reset times are parsed in `jq` instead of with GNU `date`, so they behave
  the same everywhere.
- The header shows the short host name (`mac-mini`, not `mac-mini.local`) and
  shortens very long ones, so the OS and kernel always stay visible.
- For contributors: every test suite now runs on Ubuntu 22.04 and 24.04 and on macOS
  14 and 15, through shared portable helpers (`tests/lib/common.sh`). Two new suites
  join them. `tests/platform.sh` checks every backend against the contract and runs
  the macOS backend on recorded macOS output on any machine. `tests/install.sh` checks
  the installed file set, release tarballs and the installer under bash 3.2.
  `scripts/bump-version.sh` works with BSD sed, and a `release-check` workflow
  installs every published release with the one-line installer on Linux and macOS.

### Fixed

- `curl … | sh` is now refused with the "run this installer with bash" hint on
  systems where `sh` is bash (macOS, Fedora), instead of running in POSIX mode.
- `zsh g3rm0n` finds bash correctly (zsh doesn't split an unquoted `$PATH`).
- fish: completing a comma-separated `--sections` or `--fold` list works on macOS too
  (fish's own list helper needs GNU sed).

## [0.1.2] - 2026-10-18

### Added

- **Folding panels.** Every panel folds, like an accordion, into a single title line
  that keeps its key numbers, e.g. `▸ ◫ Memory · 44% · 13.9G/31.2G`. Open panels show
  `▾`, folded ones `▸`.
- **Click to fold.** Click a panel's title to fold or unfold it, per AI provider too.
  This uses the standard xterm mouse protocol, so it works in the usual terminals on
  Linux, macOS and Windows (Windows Terminal, iTerm2, Terminal.app, GNOME Terminal,
  Konsole, kitty, Alacritty, WezTerm, VS Code, and tmux with `mouse on`).
- **Keyboard shortcuts.** `1`–`8` fold or unfold a section (the digit is shown on
  each title), `-` folds everything, `+` unfolds everything, `r` or space refreshes,
  and `q` quits. `g3rm0n help` lists them.
- Folds are remembered between runs (`~/.local/state/g3rm0n/folded`).
- `-f`, `--fold LIST`: start with sections or panels folded (`all` and `none` work
  too). With `--once`, it gives a compact snapshot.
- `--no-mouse` and the config key `mouse = off` leave the mouse to the terminal, for
  its own text selection.
- `ARCHITECTURE.md`: the module map, the design patterns and the live loop.

### Changed

- The live dashboard redraws immediately after a key press, click or window resize,
  without re-sampling the machine, so rates stay accurate. Frames render about
  twice as fast.
- Panels are built through a registry (`lib/panel.sh`), with input, key bindings and
  fold state in their own modules (`lib/input.sh`, `lib/keymap.sh`, `lib/fold.sh`).
- `g3rm0n setup` keeps config keys it doesn't manage (such as `mouse`) instead of
  dropping them.
- One-shot output (`--once`, or piped) is unchanged and ignores saved folds unless
  `--fold` is given.
- For contributors: a new suite, `tests/ui.sh`, unit-tests input decoding, the keymap,
  fold state, titles and hit-testing, and drives the live dashboard with real keys
  and mouse clicks in a pseudo-terminal. The docs check also covers key bindings,
  config keys and `ARCHITECTURE.md`.

## [0.1.1] - 2026-10-18

### Added

- **zsh completions** (`completions/_g3rm0n`). `install.sh` installs them to
  `~/.local/share/zsh/site-functions` and prints the `fpath` line to add.
- **Hints in your shell's syntax.** When g3rm0n or its installer tells you what to type
  (exporting an API key, adding `~/.local/bin` to `PATH`), it now uses the syntax of
  the shell you started it from: bash, zsh, fish, ksh, tcsh/csh, nushell, xonsh or elvish.
- `g3rm0n setup --show` explains that API keys must be exported to be seen.
- README: a **Shells** section (completions and key-export syntax per shell), a full
  options table, and troubleshooting rows for unexported keys and a missing `PATH` entry.
- For contributors:
  - **Documentation drift check** (`tests/docs.sh`). It fails when the README,
    completions, rules or changelog disagree with the code, and when product code
    changes arrive without a `CHANGELOG.md` entry. It runs from a git pre-commit
    hook (`.githooks/pre-commit`), a coding-agent stop hook (`.claude/settings.json`)
    and CI.
  - `scripts/bump-version.sh` bumps the version and cuts the changelog section in one step.
  - Cross-shell test suite (`tests/shells.sh`). It runs the dashboard, interactive
    setup, installer and completions from bash, zsh, fish, dash, ksh, mksh, tcsh and
    busybox sh.
  - New rule: [documentation](rules/08-documentation.md). There is also a project
    `CLAUDE.md`, and `AGENTS.md` is expanded.

### Fixed

- `sh g3rm0n` (and dash, ksh, mksh, zsh or busybox sh) now hands over to bash instead
  of failing with syntax errors.
- `curl … | sh` now stops with "run this installer with bash" instead of a misleading
  "Linux only" error.
- `install.sh --help` works when the installer is piped.
- A piped install run from inside a folder that looks like a g3rm0n checkout no longer
  links that folder instead of downloading the release.
- Completing a comma-separated `--sections` list in bash and fish keeps the items
  already typed (`cpu,me` → `cpu,memory`).
- The setup checklist accepts arrow keys from terminals in application cursor mode.
- Setup shortens home-folder paths to `~` correctly even when `$HOME` contains
  special characters.
- The README now documents `--interval`, `--sections` and `--no-color`.

### Changed

- `install.sh --uninstall` also removes the zsh completion.
- The installer's checkout detection was rewritten so older ShellCheck releases lint
  it cleanly.

## [0.1.0] - 2026-10-18

First release.

### Added

- Live dashboard (`g3rm0n`) with flicker-free redraws on the alternate screen; `q`
  quits and any other key refreshes.
- System panels: CPU (usage, per-core strip, load, model), Memory (used, swap,
  available, cache), Disk (space on `/` and `$HOME`, read/write rates), Power (battery,
  NVIDIA/AMD GPU, hottest sensor, uptime), Processes (task count, top three by CPU),
  Network (throughput sparklines, interface, VPN).
- Health score in the header (Healthy / Busy / Strained / Critical).
- **AI Tokens** panels for subscription limits: Claude, Codex, Z.ai (5-hour and
  weekly windows, time to reset, headroom, plan).
- **AI Credits** panels for prepaid APIs: DeepSeek (balance, topped-up/granted split)
  and OpenRouter (credits left, spend per day/week/month, key cap).
- `g3rm0n setup`: an interactive picker for sections, AI providers and refresh
  interval, plus `--defaults`, `--show` and `--reset`. It references credentials
  (`file:` / `env:`) and never stores them.
- One-shot mode (`--once`, automatic when piped), `--interval`, `--sections`,
  `--no-ai`, `--no-color` and `NO_COLOR` support.
- User-level installer with fish PATH setup, bash and fish completions, and uninstall.
- Contribution rules in `rules/`, smoke tests with a mock `curl`, and CI on Ubuntu 22.04 and 24.04.

[Unreleased]: https://github.com/iamgerwin/g3rm0n/compare/v0.2.3...HEAD
[0.2.3]: https://github.com/iamgerwin/g3rm0n/compare/v0.2.2...v0.2.3
[0.2.2]: https://github.com/iamgerwin/g3rm0n/compare/v0.2.1...v0.2.2
[0.2.1]: https://github.com/iamgerwin/g3rm0n/compare/v0.2.0...v0.2.1
[0.2.0]: https://github.com/iamgerwin/g3rm0n/compare/v0.1.8...v0.2.0
[0.1.8]: https://github.com/iamgerwin/g3rm0n/compare/v0.1.7...v0.1.8
[0.1.7]: https://github.com/iamgerwin/g3rm0n/compare/v0.1.6...v0.1.7
[0.1.6]: https://github.com/iamgerwin/g3rm0n/compare/v0.1.5...v0.1.6
[0.1.5]: https://github.com/iamgerwin/g3rm0n/compare/v0.1.4...v0.1.5
[0.1.4]: https://github.com/iamgerwin/g3rm0n/compare/v0.1.3...v0.1.4
[0.1.3]: https://github.com/iamgerwin/g3rm0n/compare/v0.1.2...v0.1.3
[0.1.2]: https://github.com/iamgerwin/g3rm0n/compare/v0.1.1...v0.1.2
[0.1.1]: https://github.com/iamgerwin/g3rm0n/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/iamgerwin/g3rm0n/releases/tag/v0.1.0
