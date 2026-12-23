# pi-permission-guard

A Pi package that adds one authorizer-chain link (`allow-benign-floor`) to
[`@gotgenes/pi-permission-system`](https://www.npmjs.com/package/@gotgenes/pi-permission-system).

On Windows the `powershell` tool's commands are parsed with the bash grammar.
PowerShell syntax (`$var = …`, `if { }`, `@{ }`, `ForEach-Object { … }`) only
parses partly, and the permission system's fail-closed floors turn every such
ask into `<unparsed-bash-subtree>`. Those asks are not real risk decisions, and
they drown out the ones that are.

This link absorbs the two parse-floor sentinels when the command text carries
no deletion or destructive command, and defers everything else back to the
human prompt:

- parse-floor asks and the catch-all rule (`<unparsed-bash-subtree>`,
  `<unparseable-bash-command>`, `*`)
  - whole command text scanned with case-insensitive deletion / destructive
    patterns (PowerShell aliases, `.NET` deletes, git destructive commands,
    SQL drop / truncate, pipe-to-shell, …)
  - executor present (`powershell`, `pwsh`, `cmd`, `bash -c`, `wsl`, `ssh`,
    `sudo`, `xargs`, `node -e`, `python -c`, …) → quoted text counts as code,
    otherwise quoted text is ignored as data
  - hit → `defer` (human approves), no hit → `allow`
- anything else (rule-based ask, path / external_directory ask, wrapper
  floors, self-protected asks) → `defer`

The catch-all rule is an `ask`, not an `allow`: bash wildcard patterns are
case-sensitive while PowerShell is not, so a parsed `ReMoVe-ItEm x` would ride
an `allow` catch-all past every pattern. With `"*": "ask"` every command
reaches the link and the case-insensitive scan decides — which is why the
destructive-command list lives only in `guard.mjs`, never as per-verb `ask`
rules in the config.

The bounded-delegation checkpoint still caps `allow` on `path` /
`external_directory` surfaces, so `.env`, `~/.ssh/*` and policy-file asks keep
reaching the human whatever this link returns.

## Dependencies

This package is a link **for** [`@gotgenes/pi-permission-system`](https://www.npmjs.com/package/@gotgenes/pi-permission-system) — it has no own npm dependencies and reads that package's service through a `globalThis` slot, so it does nothing unless the host is installed in the same Pi session:

```bash
pi install npm:@gotgenes/pi-permission-system
```

(For Magpie-managed setups: `magpie library plugin import npm:@gotgenes/pi-permission-system` / keep it in Pi's packages list.)

Then install this guard:

```bash
# One-shot scripts in this repo (host + guard + config check; safe to re-run):
./install.sh                # macOS/Linux (add --dry-run to preview, --direct to skip Magpie)
# Windows PowerShell:
# powershell -ExecutionPolicy Bypass -File .\install.ps1

# Manual route:
# direct from GitHub (Pi package manager; git: ref)
pi install git:github.com/Hwacc/pi-permission-guard

# or via Magpie Library (recommended for company/Magpie-managed machines)
magpie library plugin import Hwacc/pi-permission-guard agents=pi
# macOS/Linux
pi install "$HOME/.config/magpie/library/plugins/pi-permission-guard"
# Windows PowerShell
pi install "$env:USERPROFILE\.config\magpie\library\plugins\pi-permission-guard"
```

The install scripts additionally: install the host package if `pi list` does not show it, import/inspect the guard (Magpie Library when `magpie` is available, otherwise `pi install git:...`), copy `examples/pi-permission-system.example.json` to `~/.pi/agent/extensions/pi-permission-system/config.json` **only when missing**, and otherwise warn (never silently overwrite; `--force-config`/`-ForceConfig` backs the old file up first).

The guard registers `allow-benign-floor` only when `@gotgenes/pi-permission-system` emits `permissions:ready` for a session, and only takes effect if `config.json` names it in `authorizerChain` (next section).

## Config required

In `~/.pi/agent/extensions/pi-permission-system/config.json` (a ready-to-copy example is in `examples/pi-permission-system.example.json`):

```jsonc
{
  "authorizerChain": ["allow-benign-floor"],
  "permission": {
    "bash": {
      "*": "ask",

      // always-human wrapper gates: policy, not the delete list — an allow here
      // would let the link's scan wave a wrapped command through
      "sudo *": "ask",
      "wsl *": "ask",
      "cmd /c *": "ask",
      "powershell *": "ask",
      "pwsh *": "ask",
      "iex *": "ask",
      "Invoke-Expression *": "ask",
      "invoke-expression *": "ask",

      // hard denies survive the floor, so they stay in the policy
      "Format-Volume*": "deny",
      "format-volume*": "deny",
      "rm -rf /": "deny",
      "rm -rf ~": "deny",

      // narrow allow exceptions, each fenced by the comma ask below
      "Remove-Item Env:*": "allow",
      "remove-item env:*": "allow",
      "Remove-Item Variable:*": "allow",
      "remove-item variable:*": "allow",
      "Remove-Item Function:*": "allow",
      "remove-item function:*": "allow",
      "Remove-Item *,*": "ask",
      "remove-item *,*": "ask",
      "git restore --staged *": "allow",
      "git push --force-with-lease*": "allow"
    }
  }
}
```

The `"*": "ask"` funnel is what lets the link own the destructive list: a
parsed `rm x` and an unparsed PowerShell statement both arrive at the link as
`matchedPattern: "*"` and the same scan decides. Writing the per-verb `ask`
rules here too would be a second copy of that list that no link can absorb.

Rules decide parsed commands (an `allow` rule cannot lift a floor); the link
absorbs the floors and the funnel.

The allow exceptions need the comma ask after them: `Path` is the only
positional parameter, so a comma is the only way to slip a file in beside
`Env:\X`, and the wildcard allow would otherwise cover the whole list.

## Install (Magpie Library)

Standalone repo: `Hwacc/pi-permission-guard` (previously kept inside `Hwacc/pi-company-migration/pi-permission-guard`).

```bash
# GitHub → Library (copy lives in ~/.config/magpie/library/plugins/pi-permission-guard)
magpie library plugin import Hwacc/pi-permission-guard agents=pi

# or from a local clone
magpie library plugin import <path-to-clone> agents=pi

# after updating
magpie library plugin update pi-permission-guard

# load it in every Pi session: Magpie only delivers Pi extensions per project,
# so register the Library copy with Pi itself (adds it to ~/.pi/agent/settings.json packages)
pi install "$HOME/.config/magpie/library/plugins/pi-permission-guard"

# or give it to one Pi project only (writes packages entry in <dir>/.pi/settings.json)
magpie library project plugin on <dir> pi-permission-guard
```

Extension code is not hot-reloaded: after `magpie library plugin update`, run
`/reload` or start a new session, and restart long-running hosts (e.g. the
qqbot gateway). A session still on the old code shows benign commands reaching
the dialog with `matchedPattern: "*"`.

Hosts that load extensions from a config list should list the Library copy there
instead of hardcoding it in their source. For example, headless `pi-qqbot`
sessions load whatever is listed in the deployment config's `extensions` array
(`~/.pi/qqbot/pi-qqbot.json`), which is where the Library copy path belongs.

## Test

```bash
node --test tests/guard.test.mjs
```
