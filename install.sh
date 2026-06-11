#!/usr/bin/env sh
set -eu

MARKETPLACE_NAME="${MARKETPLACE_NAME:-lazycodex-agent-model-pinner}"
MARKETPLACE_SOURCE="${MARKETPLACE_SOURCE:-DevNewbie1826/lazycodex-agent-model-pinner}"
MARKETPLACE_REF="${MARKETPLACE_REF:-main}"
PLUGIN_NAME="agent-model-pinner"
CODEX_BIN="${CODEX_BIN:-codex}"
CODEX_HOME_DIR="${CODEX_HOME:-$HOME/.codex}"
HOOK_TRUSTED_HASH="sha256:9c9605662f3e2673ef6daba48f4acbf5c75d99e5a6a1849bfc0406221a72cd44"

if ! command -v "$CODEX_BIN" >/dev/null 2>&1; then
  echo "codex command not found. Install Codex first, or set CODEX_BIN." >&2
  exit 1
fi

if ! command -v node >/dev/null 2>&1; then
  echo "node command not found. Node.js is required for the hook." >&2
  exit 1
fi

if "$CODEX_BIN" plugin marketplace list | awk 'NR > 1 { print $1 }' | grep -qx "$MARKETPLACE_NAME"; then
  "$CODEX_BIN" plugin marketplace upgrade "$MARKETPLACE_NAME" || true
else
  case "$MARKETPLACE_SOURCE" in
    /*|./*|../*)
      "$CODEX_BIN" plugin marketplace add "$MARKETPLACE_SOURCE"
      ;;
    *)
      "$CODEX_BIN" plugin marketplace add "$MARKETPLACE_SOURCE" --ref "$MARKETPLACE_REF"
      ;;
  esac
fi

"$CODEX_BIN" plugin add "$PLUGIN_NAME@$MARKETPLACE_NAME"

CODEX_HOME_DIR="$CODEX_HOME_DIR" \
MARKETPLACE_NAME="$MARKETPLACE_NAME" \
PLUGIN_NAME="$PLUGIN_NAME" \
HOOK_TRUSTED_HASH="$HOOK_TRUSTED_HASH" \
node <<'NODE'
const { mkdirSync, readFileSync, writeFileSync } = require("node:fs");
const { join } = require("node:path");

const codexHome = process.env.CODEX_HOME_DIR;
const marketplaceName = process.env.MARKETPLACE_NAME;
const pluginName = process.env.PLUGIN_NAME;
const trustedHash = process.env.HOOK_TRUSTED_HASH;

const defaultPins = {
  agents: {
    "codex-ultrawork-reviewer": { model: "gpt-5.5", model_reasoning_effort: "high" },
    explorer: { model: "minimax/MiniMax-M3", model_reasoning_effort: "xhigh", service_tier: null },
    librarian: { model: "minimax/MiniMax-M3", model_reasoning_effort: "xhigh", service_tier: null },
    metis: { model: "gpt-5.5", model_reasoning_effort: "high" },
    momus: { model: "gpt-5.5", model_reasoning_effort: "xhigh" },
    plan: { model: "gpt-5.5", model_reasoning_effort: "xhigh" },
  },
};

mkdirSync(codexHome, { recursive: true });

const pinsPath = join(codexHome, "agent-model-pins.json");
try {
  readFileSync(pinsPath, "utf8");
} catch (error) {
  if (error && error.code !== "ENOENT") throw error;
  writeFileSync(pinsPath, `${JSON.stringify(defaultPins, null, 2)}\n`);
  console.error(`Created ${pinsPath}`);
}

const configPath = join(codexHome, "config.toml");
let config = "";
try {
  config = readFileSync(configPath, "utf8");
} catch (error) {
  if (error && error.code !== "ENOENT") throw error;
}

const trustKey = `${pluginName}@${marketplaceName}:hooks/hooks.json:session_start:0:0`;
const header = `[hooks.state.${JSON.stringify(trustKey)}]`;
const block = `${header}\ntrusted_hash = ${JSON.stringify(trustedHash)}\n`;
const escapedHeader = header.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
const sectionPattern = new RegExp(`(^|\\n)${escapedHeader}\\n(?:(?!\\n\\[)[\\s\\S])*`);

let nextConfig;
if (sectionPattern.test(config)) {
  nextConfig = config.replace(sectionPattern, (section, prefix) => {
    const body = section.startsWith("\n") ? section.slice(1) : section;
    const replacement = /(^|\n)trusted_hash\s*=/.test(body)
      ? body.replace(/(^|\n)trusted_hash\s*=.*(?=\n|$)/, `$1trusted_hash = ${JSON.stringify(trustedHash)}`)
      : `${body.trimEnd()}\ntrusted_hash = ${JSON.stringify(trustedHash)}\n`;
    return `${prefix}${replacement}`;
  });
} else {
  nextConfig = `${config.trimEnd()}\n\n${block}`.trimStart();
}

if (nextConfig !== config) {
  writeFileSync(configPath, `${nextConfig.trimEnd()}\n`);
  console.error(`Trusted ${pluginName} SessionStart hook in ${configPath}`);
}
NODE

echo "Installed agent-model-pinner. Edit $CODEX_HOME_DIR/agent-model-pins.json to pin your preferred agent models."
