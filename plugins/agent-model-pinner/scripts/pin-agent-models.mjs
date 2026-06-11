#!/usr/bin/env node

import { mkdir, readFile, writeFile } from "node:fs/promises";
import { homedir } from "node:os";
import { dirname, join } from "node:path";

const ROOT_STOP_PATTERN = /^\s*(?:\[|developer_instructions\s*=)/;

async function main() {
  const args = new Set(process.argv.slice(2));
  const dryRun = args.has("--dry-run") || args.has("--check");
  const checkOnly = args.has("--check");
  const codexHome = process.env.CODEX_HOME?.trim() || join(homedir(), ".codex");
  const pinsPath = process.env.CODEX_AGENT_MODEL_PINS?.trim() || join(codexHome, "agent-model-pins.json");
  const pins = await readPins(pinsPath);
  const changes = [];

  for (const [agentName, pin] of Object.entries(pins.agents)) {
    const agentPath = join(codexHome, "agents", `${agentName}.toml`);
    const before = await readText(agentPath);
    if (before === null) {
      changes.push({ agentName, agentPath, status: "missing" });
      continue;
    }
    const after = applyPin(before, pin);
    if (after === before) continue;
    changes.push({ agentName, agentPath, status: "changed" });
    if (!dryRun) {
      await mkdir(dirname(agentPath), { recursive: true });
      await writeFile(agentPath, after.endsWith("\n") ? after : `${after}\n`);
    }
  }

  if (changes.length > 0) {
    const summary = changes.map((change) => `${change.agentName}:${change.status}`).join(", ");
    process.stderr.write(`Agent Model Pinner: ${dryRun ? "would restore" : "restored"} ${summary}\n`);
  }
  if (checkOnly && changes.some((change) => change.status === "changed")) process.exitCode = 1;
}

async function readPins(path) {
  const raw = await readFile(path, "utf8");
  const parsed = JSON.parse(raw);
  if (!isRecord(parsed) || !isRecord(parsed.agents)) {
    throw new TypeError(`${path} must contain an object with an agents object`);
  }
  const agents = {};
  for (const [agentName, value] of Object.entries(parsed.agents)) {
    if (!isRecord(value) || typeof value.model !== "string" || value.model.trim() === "") {
      throw new TypeError(`${path}: agents.${agentName}.model must be a non-empty string`);
    }
    agents[agentName] = {
      model: value.model,
      model_reasoning_effort:
        value.model_reasoning_effort === null
          ? null
          : typeof value.model_reasoning_effort === "string" && value.model_reasoning_effort.trim() !== ""
            ? value.model_reasoning_effort
            : undefined,
      service_tier:
        value.service_tier === null
          ? null
          : typeof value.service_tier === "string" && value.service_tier.trim() !== ""
            ? value.service_tier
            : undefined,
    };
  }
  return { agents };
}

function applyPin(content, pin) {
  let next = upsertRootScalar(content, "model", pin.model);
  if (pin.model_reasoning_effort === null) {
    next = removeRootScalar(next, "model_reasoning_effort");
  } else if (pin.model_reasoning_effort !== undefined) {
    next = upsertRootScalar(next, "model_reasoning_effort", pin.model_reasoning_effort);
  }
  if (pin.service_tier === null) {
    next = removeRootScalar(next, "service_tier");
  } else if (pin.service_tier !== undefined) {
    next = upsertRootScalar(next, "service_tier", pin.service_tier);
  }
  return next;
}

function upsertRootScalar(content, key, value) {
  const lines = content.split("\n");
  const replacement = `${key} = ${JSON.stringify(value)}`;
  let insertAt = lines.length;

  for (let index = 0; index < lines.length; index += 1) {
    const line = lines[index];
    if (ROOT_STOP_PATTERN.test(line)) {
      insertAt = index;
      break;
    }
    if (new RegExp(`^\\s*${escapeRegExp(key)}\\s*=`).test(line)) {
      if (line === replacement) return content;
      const copy = [...lines];
      copy[index] = replacement;
      return copy.join("\n");
    }
  }

  const copy = [...lines];
  copy.splice(insertAt, 0, replacement);
  return copy.join("\n");
}

function removeRootScalar(content, key) {
  const lines = content.split("\n");
  const output = [];
  let removed = false;

  for (const line of lines) {
    if (!removed && ROOT_STOP_PATTERN.test(line)) {
      output.push(line);
      removed = true;
      continue;
    }
    if (!removed && new RegExp(`^\\s*${escapeRegExp(key)}\\s*=`).test(line)) {
      removed = true;
      continue;
    }
    output.push(line);
  }

  return output.join("\n");
}

async function readText(path) {
  try {
    return await readFile(path, "utf8");
  } catch (error) {
    if (error instanceof Error && "code" in error && error.code === "ENOENT") return null;
    throw error;
  }
}

function isRecord(value) {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function escapeRegExp(value) {
  return value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

main().catch((error) => {
  const message = error instanceof Error ? error.message : String(error);
  process.stderr.write(`Agent Model Pinner: ${message}\n`);
  process.exitCode = 1;
});
