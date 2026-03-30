#!/bin/bash
# Deploy ClaudeTeams agent framework to a new project
# Usage: ./setup-project.sh /path/to/your/project

set -e

TARGET="$1"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
WARNINGS=0

if [ -z "$TARGET" ]; then
  echo "Usage: $0 /path/to/project"
  exit 1
fi

if [ ! -d "$TARGET" ]; then
  echo "Directory $TARGET does not exist. Create it first."
  exit 1
fi

echo "Deploying ClaudeTeams framework to: $TARGET"
echo ""

# --- Pre-flight checks ---

echo "Pre-flight checks:"

# Check global settings for Agent Teams env var
GLOBAL_SETTINGS="$HOME/.claude/settings.json"
if [ -f "$GLOBAL_SETTINGS" ]; then
  if grep -q "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS" "$GLOBAL_SETTINGS"; then
    echo "  OK: Agent Teams enabled in $GLOBAL_SETTINGS"
  else
    echo "  WARNING: CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS not found in $GLOBAL_SETTINGS"
    echo "           Add to env block: \"CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS\": \"1\""
    WARNINGS=$((WARNINGS + 1))
  fi
else
  echo "  WARNING: $GLOBAL_SETTINGS does not exist"
  echo "           Create it with: {\"env\":{\"CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS\":\"1\"},\"skipDangerousModePermissionPrompt\":true}"
  WARNINGS=$((WARNINGS + 1))
fi

# Check for skipDangerousModePermissionPrompt
if [ -f "$GLOBAL_SETTINGS" ]; then
  if grep -q "skipDangerousModePermissionPrompt" "$GLOBAL_SETTINGS"; then
    echo "  OK: skipDangerousModePermissionPrompt set in $GLOBAL_SETTINGS"
  else
    echo "  WARNING: skipDangerousModePermissionPrompt not found in $GLOBAL_SETTINGS"
    echo "           Without this, sessions may stall on a safety dialog"
    WARNINGS=$((WARNINGS + 1))
  fi
fi

echo ""

# --- Create directory structure ---

echo "Deploying files:"

mkdir -p "$TARGET/.claude/agents" "$TARGET/.pipeline"

# Copy agent definitions from this repo (the canonical source)
for agent in orchestrator planner architect builder security tester critic reviewer; do
  if [ -f "$TARGET/.claude/agents/${agent}.md" ]; then
    echo "  SKIP: .claude/agents/${agent}.md (already exists)"
  else
    if [ -f "$SCRIPT_DIR/.claude/agents/${agent}.md" ]; then
      cp "$SCRIPT_DIR/.claude/agents/${agent}.md" "$TARGET/.claude/agents/"
      echo "  CREATED: .claude/agents/${agent}.md"
    else
      echo "  WARNING: .claude/agents/${agent}.md not found in ClaudeTeams repo"
      WARNINGS=$((WARNINGS + 1))
    fi
  fi
done

# Copy settings.json if it doesn't exist
if [ ! -f "$TARGET/.claude/settings.json" ]; then
  cp "$SCRIPT_DIR/.claude/settings.json" "$TARGET/.claude/settings.json"
  echo "  CREATED: .claude/settings.json"
else
  echo "  SKIP: .claude/settings.json (already exists)"
fi

# Create CLAUDE.md template if it doesn't exist
if [ ! -f "$TARGET/CLAUDE.md" ]; then
  cat > "$TARGET/CLAUDE.md" << 'CLAUDEMD'
# Project Rules

## Project
[PROJECT NAME] — [one-line description]
- [tech stack summary]

## Change Management
- Keep changes tightly scoped to the requested task
- Do not modify CI, infra, deployment, or secrets files unless explicitly requested
- Do not add dependencies without justification
- Prefer existing project patterns over new abstractions
- Show validation results before claiming success

## Agent Workflow
- Non-trivial tasks: Planner > Architect > Builder > Security + Tester + Critic > Reviewer
- Small well-defined fixes: Builder > Tester is sufficient
- Never skip Security for changes touching auth, network, or data
- Use subagents for research to keep main context clean
- Launch pipeline with: `claude --agent orchestrator`

## Code Standards
- Match existing style in every file you touch
- Use existing utilities before creating new ones
- Error handling is mandatory

## Validation (all must pass before any task is complete)
- Build: [YOUR BUILD COMMAND]
- Tests: [YOUR TEST COMMAND]
- Lint: [YOUR LINT COMMAND]
- Type check: [YOUR TYPECHECK COMMAND, if applicable]

## Context Management
- Manual /compact at 50% context usage
- /clear when switching to unrelated tasks
- Preserve the full list of modified files and test commands when compacting
CLAUDEMD
  echo "  CREATED: CLAUDE.md (TEMPLATE — edit this with your project details)"
else
  echo "  SKIP: CLAUDE.md (already exists)"
fi

# Create .gitignore additions if needed
if [ ! -f "$TARGET/.gitignore" ]; then
  cat > "$TARGET/.gitignore" << 'GITIGNORE'
# Claude local (personal, not shared)
CLAUDE.local.md
.claude/settings.local.json
.pipeline/
GITIGNORE
  echo "  CREATED: .gitignore"
else
  if ! grep -q "CLAUDE.local.md" "$TARGET/.gitignore" 2>/dev/null; then
    cat >> "$TARGET/.gitignore" << 'GITIGNORE'

# Claude local (personal, not shared)
CLAUDE.local.md
.claude/settings.local.json
.pipeline/
GITIGNORE
    echo "  UPDATED: .gitignore (added Claude entries)"
  else
    echo "  SKIP: .gitignore (Claude entries already present)"
  fi
fi

# --- Post-deploy validation ---

echo ""
echo "Validating deployment:"

AGENTS_OK=true
for agent in orchestrator planner architect builder security tester critic reviewer; do
  if [ ! -f "$TARGET/.claude/agents/${agent}.md" ]; then
    echo "  MISSING: .claude/agents/${agent}.md"
    AGENTS_OK=false
    WARNINGS=$((WARNINGS + 1))
  fi
done
if [ "$AGENTS_OK" = true ]; then
  echo "  OK: All 8 agent definitions present"
fi

if [ -f "$TARGET/.claude/settings.json" ]; then
  if grep -q "bypassPermissions" "$TARGET/.claude/settings.json"; then
    echo "  OK: bypassPermissions configured"
  else
    echo "  WARNING: bypassPermissions not found in .claude/settings.json"
    WARNINGS=$((WARNINGS + 1))
  fi
fi

if [ -d "$TARGET/.pipeline" ]; then
  echo "  OK: .pipeline/ directory exists"
fi

echo ""
if [ "$WARNINGS" -gt 0 ]; then
  echo "Done with $WARNINGS warning(s). Fix warnings before running autonomous mode."
else
  echo "Done. Ready for autonomous operation."
fi
echo ""
echo "Next steps:"
echo "  1. Edit CLAUDE.md with your project's tech stack and validation commands"
echo "  2. Review .claude/settings.json — adjust deny/allow rules for your project"
echo "  3. Run: cd $TARGET && claude --agent orchestrator"
