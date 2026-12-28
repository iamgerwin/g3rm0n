# 1. Product scope

g3rm0n is a **read-only monitoring dashboard** for a Linux, macOS or Windows machine and for
the AI services its owner uses. That is the whole product.

## In scope

- Showing live system state: CPU, memory, disk, power and thermals, processes, network.
- Showing AI usage: subscription limits (**AI Tokens**) and API credits left, from a
  prepaid balance or a plan's allowance (**AI Credits**).
- Choosing what is shown (`g3rm0n setup`, the config file, command-line flags).
- Installing, updating and uninstalling g3rm0n itself for the current user. The
  Windows installer may also install what g3rm0n needs to run there (Git for Windows,
  `jq`), with winget and only after asking; the dashboard itself never installs anything.

## Out of scope — do not add

- Anything that **changes the machine**: cleaning caches, deleting files, killing
  processes, installing or removing packages, tuning settings, running `sudo`.
- Anything that **changes an account**: buying credits, rotating keys, refreshing
  OAuth tokens, signing in or out of another tool.
- Background services, daemons, cron jobs or telemetry of any kind.
- Support for another operating system by faking Linux interfaces or bundling
  compatibility layers. A port is a new platform backend that reads that system's
  real counters with its stock tools ([architecture](../ARCHITECTURE.md#platforms)),
  and it gets its own discussion first. Windows was decided this way: g3rm0n runs in
  the bash of Git for Windows (a shell to run in, as Homebrew's bash is on macOS) and
  every reading comes from Windows itself; a WSL-only port was rejected because it
  would show the Linux virtual machine instead of the PC.
- Platform-only features. Every feature works on every supported platform; where an
  OS keeps a reading for root, show the closest unprivileged reading and document it.

If a feature request needs any of the above, the answer is no, or a separate tool.

## Guiding principles

- **Glanceable.** Every row answers one question at a glance. If a value needs a
  paragraph to explain, it doesn't belong on the dashboard.
- **Honest.** Show "not reported", "stale" or "offline" instead of a misleading zero.
- **Light.** One refresh must stay cheap: no heavy commands in the frame loop, and
  network calls never block a frame.
- **Few dependencies.** bash 5 and coreutils for the system panels; `curl` and `jq`
  only for the AI panels, which hide themselves when those are missing.
