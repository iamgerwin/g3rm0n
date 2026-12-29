# g3rm0n

**A live terminal dashboard for your Linux, Mac or Windows PC and your AI usage.**

Type `g3rm0n` to see CPU, memory, disk, power, processes and network at a glance.
Next to them are your AI subscription limits (Claude, Codex, Z.ai) and the API credits
you have left (DeepSeek, OpenRouter, ElevenLabs). It's pure bash, has no daemon, and
only ever reads.

[![ci](https://github.com/iamgerwin/g3rm0n/actions/workflows/ci.yml/badge.svg)](https://github.com/iamgerwin/g3rm0n/actions/workflows/ci.yml)
[![release](https://img.shields.io/github/v/release/iamgerwin/g3rm0n)](https://github.com/iamgerwin/g3rm0n/releases)
[![license](https://img.shields.io/github/license/iamgerwin/g3rm0n)](LICENSE)

## Get started in 30 seconds

No account, no setup and no admin password. Copy one line, paste it, and you're done.

**On a Mac**

1. Open **Terminal**: press <kbd>⌘</kbd> <kbd>Space</kbd>, type `Terminal`, press <kbd>Return</kbd>.
2. Paste this line and press <kbd>Return</kbd>:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/iamgerwin/g3rm0n/main/install.sh | bash
   ```

   If the installer asks for bash 5, run `brew install bash` with
   [Homebrew](https://brew.sh), then repeat step 2. If Homebrew says
   `no bottle available`, see [Mac installation](#mac-installation).
3. Type `g3rm0n` and press <kbd>Return</kbd>.

**On Linux** (Ubuntu, Debian, Fedora, Arch, …)

1. Open a terminal (<kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>T</kbd> on Ubuntu).
2. Paste this line and press <kbd>Enter</kbd>:

   ```bash
   curl -fsSL https://raw.githubusercontent.com/iamgerwin/g3rm0n/main/install.sh | bash
   ```
3. Type `g3rm0n` and press <kbd>Enter</kbd>.

**On Windows 10 or 11**

1. Open **PowerShell**: press <kbd>Win</kbd>, type `PowerShell`, press <kbd>Enter</kbd>.
2. Paste this line and press <kbd>Enter</kbd>:

   ```powershell
   irm https://raw.githubusercontent.com/iamgerwin/g3rm0n/main/install.ps1 | iex
   ```

   It asks before installing Git for Windows, which g3rm0n runs in, if you don't have it.
3. Open a new terminal, type `g3rm0n` and press <kbd>Enter</kbd>.

That's all. Click any panel's title (or press its number) to fold it away, and press
<kbd>q</kbd> to quit. If you use Claude Code, Codex or Z.ai, your usage limits appear
by themselves. If `g3rm0n` isn't found, open a new terminal window and try again.

## What you'll see

<!-- sample:full -->
```
g3rm0n  ● 96 Healthy  workstation · Ubuntu 24.04.1 LTS · Oct 08 | 12:34PM UTC

▾ ◉ CPU ──────────────────────────────────── 1  ▾ ◫ Memory ───────────────────────────────── 2
Usage  ████░░░░░░░░░░░░   24%                   Used   ███████░░░░░░░░░   44% 13.8G/31.1G
Cores  ▂▁▃▁▅▂▁▁▂▇▁▂▁▁▃▁                         Swap   ░░░░░░░░░░░░░░░░    0% 0B/8.0G
Load   1.12 · 0.98 · 0.87 · 16 threads          Free   17.2G available
Model  AMD Ryzen 7 7840U w/ Radeon 780M         Cache  9.5G buffers & page cache

▾ ▤ Disk ─────────────────────────────────── 3  ▾ ◪ Power ────────────────────────────────── 4
/      ███████░░░   68% 312.4G/467.2G ext4      Batt   ████████░░   81% · discharging
I/O    read 1.1M/s · write 340.0K/s             GPU    ██░░░░░░░░   18%
                                                Temp   54°C CPU
                                                Uptime 3d 6h

▾ ≡ Processes ────────────────────────────── 5  ▾ ⇅ Network ──────────────────────────────── 6
Tasks  412 total · 2 running                    Down   ▁▁▂▄█▃▁▁▁▂▁▁▁▁▁▁ 2.3M/s
1      firefox          █░░░░  18.2%    1.8G    Up     ▃▃▃▅█▃▃▃▃▃▃▃▃▃▃▃ 96.0K/s
2      code             █░░░░   7.5%  812.4M    Link   wlp1s0 · 192.168.1.24
3      node             █░░░░   3.1%  240.7M    VPN    tailscale0 · 100.101.1.7

▾ ✦ AI Tokens · Claude ───────────────────── 7  ▾ ✦ AI Tokens · Codex ────────────────────── 7
5h     ████░░░░░░   42% · resets in 2h 14m      5h     █░░░░░░░░░   12% · resets in 3h 51m
Week   ██░░░░░░░░   17% · resets in 3d 4h       Week   █░░░░░░░░░    3% · resets in 5d 18h
Left   58% of 5h window · max 5x plan           Left   88% of 5h window · plus plan

▾ ✦ AI Tokens · Z.ai ─────────────────────── 7
5h     ██████░░░░   64% · resets in 58m
Tools  █░░░░░░░░░   10% · resets in 9d 23h
Left   36% of 5h window · lite plan

▾ ◆ AI Credits · DeepSeek ────────────────── 8  ▾ ◆ AI Credits · OpenRouter ──────────────── 8
Left   ¥110.00 · prepaid balance                Spent  ███████░░░   67% · $8.20 left of $25.00
Usage  not reported by this API                 Usage  $0.42 day · $3.10 wk · $12.50 mo
Split  topped up ¥100.00 · granted ¥10.00       Key    no spend cap

▾ ◆ AI Credits · ElevenLabs ──────────────── 8
Spent  █░░░░░░░░░   10% · 108K left of 121K
Usage  12,101 used · resets in 12d 4h
Plan   creator

g3rm0n v0.2.3 · every 2s · 1-8 or click a title to fold · -/+ all · r refresh · q quit
```
<!-- /sample -->


## Features

- **Glanceable system panels.** CPU with a per-core activity strip, memory and swap,
  disk space and I/O rates, battery and GPU (NVIDIA or AMD), the hottest temperature
  sensor, the busiest processes, and network throughput with VPN detection.
- **A health score** in the header that flags CPU, memory, swap, heat or disk pressure,
  next to the date and time, in a header you can rearrange.
- **AI Tokens:** how much of each subscription's 5-hour and weekly window you've used,
  and when each one resets.
- **AI Credits:** how much of your balance or plan credits is left, what you've used, and
  when plan credits reset.
- **Your choice of panels.** `g3rm0n setup` picks sections, providers and the refresh rate.
- **Fold what you don't need.** Click a panel's title, or press its section's digit,
  to fold it into a one-line summary. g3rm0n remembers your folds.
- **Safe with credentials.** Keys are referenced where they already live on your
  machine. They're never copied, stored or shown.
- **Smooth.** It redraws flicker-free on the alternate screen, AI calls run in the
  background, and it adapts to the window width (two columns or one).
- **Script-friendly.** `g3rm0n --once` prints one snapshot, and color is dropped
  automatically when output is piped.

## Platforms

g3rm0n has the same panels, keys, folding, setup and AI usage on every platform it
supports. Each platform reads the machine with its own stock tools, through a backend
that every release tests against the same suite.

| Platform | Backend | Reads the machine with |
|----------|---------|------------------------|
| Linux (Ubuntu 20.04+, Debian 11+, Fedora, Arch, …) | `linux` | `/proc`, `/sys`, `df`, `ps`, `ip` |
| macOS 12 Monterey or newer (Apple silicon and Intel) | `darwin` | `sysctl`, `vm_stat`, `iostat`, `netstat`, `ioreg`, `pmset`, `df`, `ps`, `route` |
| Windows 10 and 11 | `windows` | Windows PowerShell 5.1 (WMI and .NET), which every Windows 10 and 11 has |

**On Windows**, g3rm0n runs in the bash that [Git for Windows](https://git-scm.com/download/win)
ships, and reads the real Windows machine, not a Linux layer. Once installed, you
start it by typing `g3rm0n` in Command Prompt, PowerShell, Windows Terminal or Git Bash.

Where an operating system keeps a reading for administrators only, or doesn't have
it, g3rm0n shows the closest reading any user can get, instead of asking for `sudo`:

| Reading | Linux | macOS | Windows |
|---------|-------|-------|---------|
| `Cores` row | activity of each core | core layout, e.g. `8 performance · 4 efficiency` | activity of each core |
| `Load` row | load average | load average | the same 1, 5 and 15 minute averages, of busy threads plus the processor queue, counted while g3rm0n runs (Windows keeps no load average) |
| `Tasks` row | running processes | running processes | processes that used the CPU in the last second |
| `Temp` row | the hottest CPU sensor (`coretemp`, `k10temp`, …), else the hottest sensor | the hottest CPU sensor on Apple silicon (IOKit, as iStat Menus reads it); `no sensors exposed` on Intel Macs | the hottest ACPI thermal zone; `no sensors exposed` where the firmware reports none (many desktops, every virtual machine) |
| `GPU` row | NVIDIA or AMD usage, memory, temperature | Apple GPU usage | usage of the busiest graphics adapter, as Task Manager counts it |
| `Used` memory | total minus available | app memory + wired + compressed, as Activity Monitor counts it | total minus available; `Swap` is the page file |
| Disk rows | `/`, and `~` for your home partition when it's separate | `/`, and `~` for the data volume, where your files live (also what the folded Disk title and the health score watch) | the system drive (`C:`), and the drive your profile is on when it's another one |
| Claude login | `~/.claude/.credentials.json` | the macOS Keychain, where Claude Code keeps it | `.claude\.credentials.json` in your profile folder |

## Requirements

- **Linux:** bash 5 or newer, GNU coreutils and procps (`ps`), which come with every
  mainstream distribution.
- **macOS:** bash 5 or newer (available from [Homebrew](https://brew.sh)); macOS itself
  ships bash 3.2. You don't need to change your login shell: g3rm0n finds bash 5 on its
  own, and zsh, fish and the others keep working as they are.
- **Windows 10 or 11:** [Git for Windows](https://git-scm.com/download/win)
  (`winget install Git.Git`), whose bash 5 runs g3rm0n. Windows PowerShell 5.1, which
  reads the machine, is part of Windows. No administrator rights are needed.
- **Optional:** `curl` and `jq` for the AI panels (on macOS: `brew install jq` if
  `jq` is missing; on Windows, Git for Windows has `curl`, and `winget install jqlang.jq`
  adds `jq`); on Linux, `ip` (iproute2) for interface details and `nvidia-smi`
  for NVIDIA GPU stats.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/iamgerwin/g3rm0n/main/install.sh | bash
```

The same command works on Linux and macOS. It installs the latest release into
`~/.local/share/g3rm0n`, links `~/.local/bin/g3rm0n`, and adds bash, zsh and fish
completions. On fish, it also puts `~/.local/bin` on your `PATH`; for other shells
(zsh is the macOS default) it prints the exact line to add if `~/.local/bin` is
missing. No root is needed. Pipe the installer into `bash`, not `sh`.

Only what g3rm0n needs to run is installed: the program, its modules, the backend
for your operating system, the completions and the license (about 100 KB, against about 430 KB for the whole repository). Tests,
docs and development tools stay in the repository.

#### Mac installation

The installer checks for bash 5 on `PATH` and in both standard Homebrew locations.
If it's missing, run `brew install bash`, then rerun the [installer](#install).

If Homebrew says **`bash: no bottle available!`**, it couldn't find a prebuilt
package for your Mac. Run `brew update` and retry `brew install bash`. On a
macOS prerelease, a package may still be unavailable. With Xcode Command Line
Tools installed, you can try `brew install --build-from-source bash`. Source
builds can fail on prereleases too. Once bash 5 is available, rerun the installer.

`jq` is optional. If `jq --version` works, keep your copy. If it's missing,
you can install it later with `brew install jq` to enable the AI panels.

#### Windows installation

**On Windows 10 or 11**, in PowerShell:

```powershell
irm https://raw.githubusercontent.com/iamgerwin/g3rm0n/main/install.ps1 | iex
```

or in Command Prompt:

```bat
powershell -NoProfile -Command "irm https://raw.githubusercontent.com/iamgerwin/g3rm0n/main/install.ps1 | iex"
```

It installs the latest release into `%LOCALAPPDATA%\g3rm0n` for your user only (no
administrator rights) and adds its `bin` folder to your own PATH, so `g3rm0n` works
in Command Prompt, PowerShell, Windows Terminal and Git Bash. Open a new terminal
after the first install.

Only the Windows files are installed: the program, its modules, the Windows backend,
two small launchers and the license. The Linux and macOS backends and the shell
completions are left out, as the Windows backend is on Linux and macOS.

g3rm0n needs [Git for Windows](https://git-scm.com/download/win), whose bash runs it,
and `jq` for the AI panels. When one is missing, the installer tells you and asks
before installing it with `winget`. It never installs anything unasked.

| Windows installer option | What it does | In `install.sh` |
|--------------------------|--------------|-----------------|
| `-Version 0.2.3` | Install that release | `--version` |
| `-From DIR` | Install from an unpacked release or a clone, offline | `--from` |
| `-Uninstall` | Remove g3rm0n; your config is kept | `--uninstall` |
| `-Yes` | Install what is missing with `winget`, without asking | |
| `-NoDeps` | Install nothing but g3rm0n; say what is missing instead | |
| `-NoPath` | Leave your PATH as it is | |
| `-GitRoot DIR` | Where Git for Windows is, when the installer doesn't find it | |

Options need the installer as a file: download `install.ps1` and `install.cmd` (or
clone the repository) and run `install.cmd -Version 0.2.3`. Piped into `iex`, set
them in the environment first: `$env:G3_INSTALL_VERSION = '0.2.3'`, and likewise
`G3_INSTALL_YES=1`, `G3_INSTALL_NO_DEPS=1`, `G3_INSTALL_NO_PATH=1`, `G3_INSTALL_GIT_ROOT`.

Other ways:

```bash
# a specific version
curl -fsSL https://raw.githubusercontent.com/iamgerwin/g3rm0n/main/install.sh | bash -s -- --version 0.2.3

# offline, from an unpacked release (or a clone), copying only the run-time files
./install.sh --from ~/Downloads/g3rm0n

# from a clone (links the checkout, handy for development)
git clone https://github.com/iamgerwin/g3rm0n && cd g3rm0n && ./install.sh
```

To update, run the install command again.

### Shells

g3rm0n is a bash 5 program, so it runs the same whichever shell you start it from:
bash, zsh, fish, dash, ksh, mksh, tcsh, nushell and others. Even `sh g3rm0n` hands
itself over to bash. Hints that tell you what to type, such as how to export an API
key, are written in the syntax of the shell you started it from.

| Shell | Completions | Exporting an API key |
|-------|-------------|----------------------|
| bash | installed automatically (needs the `bash-completion` package) | `export OPENROUTER_API_KEY=sk-or-...` |
| zsh | installed to `~/.local/share/zsh/site-functions`; add `fpath+=(~/.local/share/zsh/site-functions)` to `~/.zshrc` before `compinit` | `export OPENROUTER_API_KEY=sk-or-...` |
| fish | installed automatically | `set -gx OPENROUTER_API_KEY sk-or-...` |
| tcsh / csh | none | `setenv OPENROUTER_API_KEY sk-or-...` |
| nushell | none | `$env.OPENROUTER_API_KEY = "sk-or-..."` |
| Command Prompt, PowerShell | none | `setx OPENROUTER_API_KEY sk-or-...`, then open a new terminal |

## Usage

```
g3rm0n                    live dashboard (digits or clicks fold panels, q quits)
g3rm0n --once             print one snapshot and exit
g3rm0n -i 5               refresh every 5 seconds
g3rm0n -s cpu,memory      show only some sections for this run
g3rm0n --no-ai            system panels only, no network calls at all
g3rm0n setup              choose what the dashboard shows
g3rm0n sensors            list the temperature sensors it can read, and which one Temp shows
g3rm0n version            print the version
g3rm0n help               all options
```

| Option | What it does |
|--------|--------------|
| `-1`, `--once` | Print one snapshot and exit. This is automatic when output isn't a terminal |
| `-i N`, `--interval N` | Seconds between refreshes (whole number, 1 or more). Overrides the config for this run |
| `-s LIST`, `--sections LIST` | Comma-separated sections for this run, e.g. `cpu,memory,ai-tokens` |
| `-f LIST`, `--fold LIST` | Start with these folded: section names (`memory,ai-tokens`), panel ids (`ai-codex`), `all` or `none` |
| `--no-mouse` | Don't capture the mouse, so the terminal's own text selection works as usual |
| `--no-ai` | Hide the AI panels and make no network calls |
| `--no-color` | Plain output without color (`NO_COLOR` works too) |

Sections: `cpu` `memory` `disk` `power` `processes` `network` `ai-tokens` `ai-credits`.

## Folding and keys

Every panel folds, like an accordion, into a single title line that keeps the number
you most need:

<!-- sample:folded -->
```
g3rm0n  ● 96 Healthy  workstation · Ubuntu 24.04.1 LTS · Oct 08 | 12:34PM UTC

▾ ◉ CPU ──────────────────────────────────── 1  ▸ ◫ Memory · 44% · 13.8G/31.1G ───────────── 2
Usage  ████░░░░░░░░░░░░   24%
Cores  ▂▁▃▁▅▂▁▁▂▇▁▂▁▁▃▁
Load   1.12 · 0.98 · 0.87 · 16 threads
Model  AMD Ryzen 7 7840U w/ Radeon 780M

▾ ▤ Disk ─────────────────────────────────── 3  ▸ ◪ Power · batt 81% · 54°C ──────────────── 4
/      ███████░░░   68% 312.4G/467.2G ext4
I/O    read 1.1M/s · write 340.0K/s

▸ ≡ Processes · 412 tasks · firefox 18% ──── 5  ▸ ⇅ Network · ↓ 2.3M/s · ↑ 96.0K/s ───────── 6

▾ ✦ AI Tokens · Claude ───────────────────── 7  ▾ ✦ AI Tokens · Codex ────────────────────── 7
5h     ████░░░░░░   42% · resets in 2h 14m      5h     █░░░░░░░░░   12% · resets in 3h 51m
Week   ██░░░░░░░░   17% · resets in 3d 4h       Week   █░░░░░░░░░    3% · resets in 5d 18h
Left   58% of 5h window · max 5x plan           Left   88% of 5h window · plus plan

▾ ✦ AI Tokens · Z.ai ─────────────────────── 7
5h     ██████░░░░   64% · resets in 58m
Tools  █░░░░░░░░░   10% · resets in 9d 23h
Left   36% of 5h window · lite plan

▸ ◆ AI Credits · DeepSeek · ¥110.00 left ─── 8  ▸ ◆ AI Credits · OpenRouter · $8.20 left ─── 8

▸ ◆ AI Credits · ElevenLabs · 108K left ──── 8
```
<!-- /sample -->

`▾` marks an open panel and `▸` a folded one. The digit at the end of each title is
that section's shortcut.

| Key | What it does |
|-----|--------------|
| `1-8` | Fold or unfold a section: `1` CPU, `2` Memory, `3` Disk, `4` Power, `5` Processes, `6` Network, `7` AI Tokens, `8` AI Credits |
| `click` | Fold or unfold one panel. Click its title; this works per AI provider too |
| `- / +` | Fold everything / unfold everything |
| `r, space` | Refresh now |
| `q` | Quit (Ctrl-C works too) |

Folds are remembered between runs in `~/.local/state/g3rm0n/folded`. `--fold` sets
the starting folds for one run, and `--fold none` clears them. One-shot output
(`--once`, or when piped) ignores saved folds, so scripts always get the full
picture, unless you pass `--fold`.

**Mouse clicks** use the standard xterm mouse protocol (SGR, mode 1006), so they
work in the terminals people use on Linux, macOS and Windows: Windows Terminal (WSL
or SSH), iTerm2, Terminal.app, GNOME Terminal, Konsole, kitty, Alacritty, WezTerm,
VS Code's terminal and xterm. Inside **tmux**, turn on `set -g mouse on`. When
g3rm0n has the mouse, hold **Shift** (on macOS, **Option** in iTerm2 and Terminal.app)
while dragging to select text, or start it with `--no-mouse`, or set `mouse = off`.
Keyboard shortcuts work everywhere.

### The header

```
g3rm0n  ● 96 Healthy  workstation · Ubuntu 24.04.1 LTS · Oct 08 | 12:35PM UTC
```

The top line shows the health score, the machine, the OS, and the date and time in
your time zone (with its usual abbreviation, such as `PST` or `CET`). It's made of
parts you can rearrange or trim with `header` in the config, for example
`header = logo health time date`, or bring the kernel version back with
`header = logo health host os kernel date time`. In a narrow window, the OS, host and
date give way first; the health score and time always stay.

## Setup

```bash
g3rm0n setup
```

Setup walks you through three steps. Use arrow keys (or `j`/`k`) to move, space to
toggle, `a` to select all or none, and enter to save:

1. **Sections:** which panels to show.
2. **AI providers:** setup marks each one as *found* or *not found* on this machine
   and pre-selects the ones it found.
3. **Refresh interval** in seconds.

| Command | What it does |
|---------|--------------|
| `g3rm0n setup --defaults` | Writes a config with every section and every detected provider, without prompting |
| `g3rm0n setup --show` | Prints the current config and where each credential was found |
| `g3rm0n setup --reset` | Deletes the config (back to built-in defaults) |

Without a config, g3rm0n shows every section and every provider it can find.

## AI providers

| Panel | Provider | Shows | Credential g3rm0n references |
|-------|----------|-------|------------------------------|
| ✦ AI Tokens | Claude | 5-hour and weekly limit, plan | Claude Code login: `~/.claude/.credentials.json` (or `$CLAUDE_CONFIG_DIR`); on macOS, the `Claude Code-credentials` Keychain item |
| ✦ AI Tokens | Codex | 5-hour and weekly limit, plan | Codex CLI login: `~/.codex/auth.json` (or `$CODEX_HOME`) |
| ✦ AI Tokens | Z.ai | 5-hour limit, plus the weekly limit or the monthly tool quota | `GLM_API_KEY`, `ZAI_API_KEY` or `Z_AI_API_KEY` |
| ◆ AI Credits | DeepSeek | Balance and topped-up/granted split | `DEEPSEEK_API_KEY` |
| ◆ AI Credits | OpenRouter | Credits left, spend per day/week/month, key cap | `OPENROUTER_API_KEY` |
| ◆ AI Credits | ElevenLabs | Plan credits left and used, when they reset, plan | `ELEVENLABS_API_KEY` or `ELEVEN_API_KEY` |

A panel appears only when its credential exists. For Claude and Codex, sign in with
their own CLI. For the others, g3rm0n looks for an API key.

Claude and Codex usage comes from the same endpoints their official CLIs use for
their own usage screens. Those endpoints aren't publicly documented and may change.
If a provider changes its format, that one panel shows an error and the rest of the
dashboard keeps working.

### Where g3rm0n looks for an API key

It uses the first key it finds, in this order. `<provider>` is the name in lowercase
letters, such as `openrouter`, `elevenlabs` or `zai`:

| # | Place | Notes |
|---|-------|-------|
| 1 | An exported variable | The name in the table above, e.g. `OPENROUTER_API_KEY` |
| 2 | `~/.config/<provider>/.env` | Or under `$XDG_CONFIG_HOME`, when you set it |
| 3 | `~/.<provider>.env` | |
| 4 | `~/.<provider>/.env` | |
| 5 | `~/.env` | One file for several keys |

A **variable** must be exported in the shell that starts g3rm0n (see [Shells](#shells)
for the syntax). A plain `VAR=...` in bash or zsh, or `set -g` without `-x` in fish,
stays inside that shell and g3rm0n can't see it.

A **file** holds the same name, one `NAME=value` per line. Quotes, comments and a
leading `export` are fine. Keep it private with `chmod 600`:

```bash
OPENROUTER_API_KEY=sk-or-...
```

g3rm0n reads the file and never runs it, so `$(command)`, `${OTHER}` and `op://…`
references don't work there. It never looks in the folder you start it from. A key you
change in a file is used from the next refresh; a key you add for the first time shows
up when you restart g3rm0n.

**Is your key somewhere else?** Name the place in the [config](#configuration), and
g3rm0n uses only that one:

```ini
openrouter.credentials = dotenv:~/work/keys.env
```

`g3rm0n setup --show` tells you which place each key was found in, never the key.

### ElevenLabs

For plan balances and resets, g3rm0n needs **User: Read**
(`user_read`). The safest choice is a separate key for g3rm0n with only that permission,
because it can't generate audio or spend credits. Create it under
[API Keys](https://elevenlabs.io/app/developers/api-keys) and save it in
`~/.elevenlabs.env`:

```bash
ELEVENLABS_API_KEY=your-key
```

- If the key lacks User: Read but can read [usage statistics](https://elevenlabs.io/docs/api-reference/legacy/usage/get),
  the panel shows credits used since midnight UTC and the date. This fallback depends
  on a deprecated endpoint. If the endpoint is gone or access is denied there too, the panel shows the permission hint.
- The panel shows the credits ElevenLabs reports for your plan in the current period.
  Their API doesn't say whether Pay As You Go top-ups are included, so check your
  Subscription page if you use them.
- A credit limit set on a single key isn't reported, so that key can stop working while
  the plan still has credits left.
- New usage can take a few minutes to appear.
- Accounts in an EU, India or Singapore data region aren't supported yet. They use
  their own servers and keys, so the panel says `Key rejected`.

## Privacy & security

- **Nothing is stored.** The config holds references such as `auto`, `env:GLM_API_KEY`,
  `file:~/.codex/auth.json` or `keychain:Claude Code-credentials`, never key values.
- **Key files are read, never run.** g3rm0n looks for a provider's key by name in
  [a short list of files](#where-g3rm0n-looks-for-an-api-key), and ignores everything
  else in them.
- **The macOS Keychain is asked, not copied.** Finding Claude Code's login reads the
  item's name only. Its token is read when the Claude panel refreshes, sent only to
  Anthropic, and never written anywhere. macOS may ask once whether `security` may
  use it; choose **Always Allow** to avoid being asked at every refresh.
- **Keys go to their own provider only.** Each credential is read when it's needed and
  sent only to that provider's API, over HTTPS.
- **Keys don't show up in `ps`.** Auth headers are passed to curl on stdin, not as
  command-line arguments.
- **Only the numbers are cached.** `~/.cache/g3rm0n/ai` (mode 700) holds usage figures
  and status codes, never responses or tokens.
- **Calls are gentle.** Claude and ElevenLabs are asked at most every 5 minutes and the
  others every minute (set `<provider>.refresh` to change it). After a rate limit,
  g3rm0n follows the server's `Retry-After`, or waits 5, 10, 20 and up to 60 minutes.
  Only one g3rm0n at a time calls a provider, and every open window shares the result.
- **Only layout is remembered.** `~/.local/state/g3rm0n/folded` lists which panels
  are folded. Nothing else is written outside the cache. (On macOS, the cache also
  holds a short-lived CPU measurement while g3rm0n runs, removed when it exits.)
- **No telemetry**, no update checks, no background service.
- **`--no-ai`** guarantees zero network traffic.

## Configuration

`g3rm0n setup` writes `~/.config/g3rm0n/config`. It's plain `key = value` text that
you can edit by hand. g3rm0n parses it and never executes it, and `setup` keeps any
keys it doesn't manage (such as `mouse`) exactly as you wrote them.

```ini
sections = cpu memory disk power processes network ai-tokens ai-credits
interval = 2
providers = claude codex zai openrouter elevenlabs
claude.credentials = file:~/.claude/.credentials.json
codex.credentials = file:~/.codex/auth.json
zai.credentials = auto
openrouter.credentials = auto
elevenlabs.credentials = dotenv:~/work/voice.env
```

| Key | Meaning |
|-----|---------|
| `sections` | Panels to show (space-separated) |
| `interval` | Seconds between refreshes (whole number, 1 or more) |
| `providers` | AI providers to show: `auto` (every one detected), a list, or `none`. `setup` writes a list, so add new providers to it or run `setup` again |
| `<provider>.credentials` | Where that provider's credential lives (see below). Default `auto` |
| `mouse` | `on` (default) lets you click titles to fold; `off` leaves the mouse to the terminal |
| `header` | The header's parts, in order: any of `logo` `health` `host` `os` `kernel` `date` `time` (default `logo health host os date time`) |
| `<provider>.refresh` | Seconds between calls to that provider, e.g. `claude.refresh = 600` (default 300 for Claude and ElevenLabs, 60 for the others; never below 60) |

| `<provider>.credentials` | Meaning |
|--------------------------|---------|
| `auto` | Look in [the usual places](#where-g3rm0n-looks-for-an-api-key) every time, so a key can move |
| `env:<VARIABLE>` | An API key in this exported variable |
| `dotenv:<path>` | An API key in this `NAME=value` file |
| `file:<path>` | The JSON login file of a CLI (Claude, Codex) |
| `keychain:<service>` | An API key or a CLI's login in the macOS Keychain |

When you name a place, g3rm0n never falls back to another one, so it can't show a
different account without telling you. `setup` writes `auto` for API keys and keeps a
place you named, as long as a key is found there. Configs written by g3rm0n 0.2.1 or
older name the variable; change it to `auto` to let the key move.

| Environment variable | Effect |
|----------------------|--------|
| `NO_COLOR` | Disables color |
| `XDG_CONFIG_HOME`, `XDG_CACHE_HOME`, `XDG_STATE_HOME` | Move the config, cache and fold-state folders |
| `G3RM0N_INSTALL_DIR`, `G3RM0N_BIN_DIR` | Change where `install.sh` puts files |

## Troubleshooting

| You see | What to do |
|---------|------------|
| `Login expired · run claude to sign in again` | Open that CLI once so it refreshes its own login |
| macOS asks whether `security` may use "Claude Code-credentials" | That's g3rm0n reading Claude Code's login for the Claude panel. Choose **Always Allow**, or **Deny** to hide the panel |
| Only one column, or the bottom cut off, in a big window | Fixed in 0.1.5: g3rm0n now asks the terminal for its size instead of `tput`, whose macOS version always reported 80×24 |
| `Key rejected · check DEEPSEEK_API_KEY` | The key is wrong or revoked. Replace it in the place that is named: a variable or a file. If it says `see g3rm0n setup --show`, that command names it |
| `Key no access · allow User: Read on the key` | The ElevenLabs key works but lacks that permission. Edit the key and allow it ([ElevenLabs](#elevenlabs)) |
| `12m ago · retry 4m` | The provider rate-limited g3rm0n. The numbers shown are the last good reading, and g3rm0n waits as long as the provider asks before trying again. To ask even less often, raise `claude.refresh` |
| `rate limited · retrying in 30m` | Rate limited before g3rm0n had any numbers. It waits by itself; nothing to do |
| `~0%` and `new window` | That window reset while g3rm0n was waiting, so it starts over. It's an estimate until the next reading |
| `Temp  no sensors exposed` | No readable sensor. Run `g3rm0n sensors` to see what the system returned |
| No AI panels at all | Install `curl` and `jq`, then run `g3rm0n setup --show` |
| A provider is missing | Run `g3rm0n setup --show` to see whether its credential was found. If it was, add the provider to `providers` in the config, or run `g3rm0n setup` again |
| Key is set but shows *not found* | It isn't exported. Use `export` (bash/zsh), `set -gx` (fish), `setenv` (tcsh), or on Windows `setx` and a new terminal. Or keep it in [a file](#where-g3rm0n-looks-for-an-api-key) |
| *not found · the config names …* | The config names a place that has no key. Put the key there, or set `<provider>.credentials = auto` |
| `g3rm0n` is not recognized (Windows) | Open a new terminal: the PATH change reaches new windows only. Still missing? Run the installer again |
| `Git for Windows was not found` when starting g3rm0n | Git for Windows was moved or removed. Run the installer again; it finds it, or offers to install it |
| `g3rm0n: command not found` | `~/.local/bin` isn't on your `PATH`; the installer printed the line to add for your shell |
| `g3rm0n needs bash 5 or newer` (macOS) | `brew install bash`. g3rm0n finds it in `/opt/homebrew/bin` or `/usr/local/bin` by itself |
| `Temp  no sensors exposed` on a Mac | Expected on Intel Macs and virtual machines. On Apple silicon, run `g3rm0n sensors`: its last line says what macOS returned |
| `Temp  no sensors exposed` on Windows | Expected on virtual machines and on PCs whose firmware reports no thermal zone to Windows. `g3rm0n sensors` says how many Windows reported |
| The first frame takes a second or two on Windows | Windows PowerShell is starting. It starts once and then keeps running until you quit g3rm0n |
| Boxes or misaligned bars | Use a UTF-8 locale and a font with box-drawing glyphs |
| Can't select text with the mouse | Hold Shift (Option on macOS) while dragging, or use `--no-mouse` / `mouse = off` |
| Clicking a title does nothing | Your terminal isn't sending mouse events (in tmux: `set -g mouse on`). Use the digit keys instead |

## Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/iamgerwin/g3rm0n/main/install.sh | bash -s -- --uninstall
```

On Windows, download [`install.ps1`](install.ps1) and [`install.cmd`](install.cmd)
into one folder and run:

```bat
install.cmd -Uninstall
```

It removes `%LOCALAPPDATA%\g3rm0n` and takes its `bin` folder off your PATH. Git for
Windows and `jq` stay, whoever installed them.

This keeps your config in `~/.config/g3rm0n` and your folds in
`~/.local/state/g3rm0n`; delete those folders too for a clean slate. (On Windows, `~`
is your profile folder, `%USERPROFILE%`.)

## Contributing

Contributions are welcome. Please read the rules in [`rules/`](rules/README.md) first.
They cover scope, code style, security, UI conventions, how to add a provider,
testing, releases and documentation. They apply equally to people and to coding
agents ([AGENTS.md](AGENTS.md)). [ARCHITECTURE.md](ARCHITECTURE.md) explains how the
code fits together. See also [CONTRIBUTING.md](CONTRIBUTING.md).

Docs are kept in step with the code by a deterministic drift check, `tests/docs.sh`.
It runs from a git pre-commit hook (`git config core.hooksPath .githooks`), from the
coding-agent stop hook and in CI. Every code change ships with a
[CHANGELOG](CHANGELOG.md) entry.

## License

[MIT](LICENSE) © John Gerwin De las Alas ([@iamgerwin](https://github.com/iamgerwin))
