# LazyCodex Agent Model Pinner

Codex plugin that restores pinned `~/.codex/agents/*.toml` model assignments after LazyCodex updates or reinstalls.

LazyCodex currently rewrites bundled agent TOML files during install/update. This plugin runs a `SessionStart` hook and restores the root `model`, `model_reasoning_effort`, and `service_tier` fields from `~/.codex/agent-model-pins.json`. Set `model_reasoning_effort` or `service_tier` to `null` to remove the matching root line.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/DevNewbie1826/lazycodex-agent-model-pinner/main/install.sh | sh
```

Manual install:

```sh
codex plugin marketplace add DevNewbie1826/lazycodex-agent-model-pinner --ref main
codex plugin add agent-model-pinner@lazycodex-agent-model-pinner
```

The automatic installer also creates `~/.codex/agent-model-pins.json` if it does not already exist and registers the hook trusted hash in `~/.codex/config.toml`.

## Configure

Edit:

```text
~/.codex/agent-model-pins.json
```

Example:

```json
{
  "agents": {
    "codex-ultrawork-reviewer": {
      "model": "gpt-5.5",
      "model_reasoning_effort": "high"
    },
    "explorer": {
      "model": "gpt-5.4-mini",
      "model_reasoning_effort": "low",
      "service_tier": "fast"
    },
    "librarian": {
      "model": "gpt-5.4-mini",
      "model_reasoning_effort": "low",
      "service_tier": "fast"
    },
    "metis": {
      "model": "gpt-5.5",
      "model_reasoning_effort": "high"
    },
    "momus": {
      "model": "gpt-5.5",
      "model_reasoning_effort": "xhigh"
    },
    "plan": {
      "model": "gpt-5.5",
      "model_reasoning_effort": "xhigh"
    }
  }
}
```

Only agents listed in the pins file are changed. Missing agent TOML files are reported and skipped.

## Verify

```sh
node "$(find ~/.codex/plugins/cache/lazycodex-agent-model-pinner/agent-model-pinner -path '*/scripts/pin-agent-models.mjs' | sort | tail -1)" --check
```

No output and exit code `0` means the installed agent TOMLs already match the pins file.
