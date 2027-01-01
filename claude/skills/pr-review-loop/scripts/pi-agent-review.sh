#!/usr/bin/env bash
# Run a pi agent definition as a read-only PR reviewer (non-interactive).
#
# Why this exists: `subagent` spawns `pi` with this process's environment intact,
# so from a PI WEB session the child inherits PI_WEB_SESSION=1 and aborts with
# SessiondStateOwnershipConflictError. Falling back to a hand-written
# `pi --model ...` command is how an outdated unmarked DeepSeek model got used.
# This wrapper strips the PI WEB/session env and reads model/tools from the agent
# definition frontmatter, so callers never pass a model ID by hand.
#
# Usage: pi-agent-review.sh <agent-name> <prompt-file>
set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "usage: $0 <agent-name> <prompt-file>" >&2
  exit 2
fi

agent="$1"
prompt_file="$2"

if [[ ! "$agent" =~ ^[A-Za-z0-9_-]+$ ]]; then
  echo "invalid agent name: $agent" >&2
  exit 2
fi
if [ ! -f "$prompt_file" ]; then
  echo "prompt file not found: $prompt_file" >&2
  exit 2
fi

agent_dir="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
agent_file="$agent_dir/agents/$agent.md"
if [ ! -f "$agent_file" ]; then
  echo "agent definition not found: $agent_file" >&2
  exit 2
fi

# Extract the YAML frontmatter (between the leading --- lines).
frontmatter=$(awk 'NR == 1 { if ($0 == "---") { in_fm = 1; next } else exit 2 }
  in_fm && $0 == "---" { closed = 1; exit }
  in_fm { print }
  END { if (!in_fm || !closed) exit 2 }' "$agent_file") || {
  echo "unterminated or missing frontmatter: $agent_file" >&2
  exit 2
}

model=$(printf '%s\n' "$frontmatter" | sed -n 's/^model:[[:space:]]*//p' | head -n 1 | sed -E 's/[[:space:]]+#.*$//; s/[[:space:]]*$//')
model=${model#\"}; model=${model%\"}; model=${model#\'}; model=${model%\'}

tools=$(printf '%s\n' "$frontmatter" | sed -n 's/^tools:[[:space:]]*//p' | head -n 1 | sed -E 's/[[:space:]]+#.*$//; s/[[:space:]]*$//')
if [ -z "$tools" ]; then
  tools="read, grep, find, ls"
fi
# Accept both "read, bash" and "[read, bash]" YAML forms.
tools=$(printf '%s' "$tools" | tr -d "[]\"'" | sed 's/[[:space:]]*,[[:space:]]*/,/g; s/^[[:space:]]*//; s/[[:space:]]*$//')

if [ -z "$model" ]; then
  echo "agent definition has no model: $agent_file" >&2
  exit 2
fi
case "$model" in
  openrouter/deepseek/deepseek-v4.1-flash|openrouter/deepseek/deepseek-v4.1-flash:*)
    echo "refusing outdated unmarked DeepSeek V4.1 Flash model: $model (use the -1214 build)" >&2
    exit 2
    ;;
esac

body_file=$(mktemp)
trap 'rm -f "$body_file"' EXIT
awk 'NR == 1 { in_fm = ($0 == "---"); next }
  in_fm && $0 == "---" { body = 1; next }
  body { print }' "$agent_file" > "$body_file"
if ! grep -q '[^[:space:]]' "$body_file"; then
  echo "empty system prompt: $agent_file" >&2
  exit 2
fi

# Drop the PI WEB/host session wiring so the nested pi runs standalone instead
# of trying to attach to (or start) the live session daemon.
for name in $(compgen -e); do
  case "$name" in
    PI_WEB_*|PI_SESSION_FILE|PI_SESSION_ID|PI_MODEL|PI_PROVIDER|PI_REASONING_LEVEL)
      unset "$name"
      ;;
  esac
done

prompt=$(cat "$prompt_file")
pi \
  --no-session \
  --no-extensions \
  --no-skills \
  --no-context-files \
  --no-approve \
  --tools "$tools" \
  --model "$model" \
  --append-system-prompt "$body_file" \
  -p -- "$prompt"
