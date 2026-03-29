#!/bin/bash
# Deploy ClaudeTeams agent framework to a new project
# Usage: ./setup-project.sh /path/to/your/project

set -e

TARGET="$1"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ -z "$TARGET" ]; then
  echo "Usage: $0 /path/to/project"
  exit 1
fi

if [ ! -d "$TARGET" ]; then
  echo "Directory $TARGET does not exist. Create it first."
  exit 1
fi

echo "Deploying ClaudeTeams framework to: $TARGET"

# Create directory structure
mkdir -p "$TARGET/.claude/agents" "$TARGET/.claude/skills"

# Copy agent definitions (these are generic — customize after copying)
for agent in orchestrator planner architect builder security tester reviewer; do
  if [ -f "$TARGET/.claude/agents/${agent}.md" ]; then
    echo "  SKIP: .claude/agents/${agent}.md (already exists)"
  else
    # Use NMS agents as the template since they're the most complete
    if [ -f "/home/bhardy/nextlink/vibecode/NMS/.claude/agents/${agent}.md" ]; then
      cp "/home/bhardy/nextlink/vibecode/NMS/.claude/agents/${agent}.md" "$TARGET/.claude/agents/"
      echo "  CREATED: .claude/agents/${agent}.md"
    fi
  fi
done

# Copy settings.json if it doesn't exist
if [ ! -f "$TARGET/.claude/settings.json" ]; then
  cp "/home/bhardy/nextlink/vibecode/NMS/.claude/settings.json" "$TARGET/.claude/settings.json"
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
- Non-trivial tasks: Planner > Architect > Builder > Security + Tester > Reviewer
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
.claude/pipeline-log.md
.claude/handoff.md
GITIGNORE
  echo "  CREATED: .gitignore"
else
  if ! grep -q "CLAUDE.local.md" "$TARGET/.gitignore" 2>/dev/null; then
    cat >> "$TARGET/.gitignore" << 'GITIGNORE'

# Claude local (personal, not shared)
CLAUDE.local.md
.claude/settings.local.json
.claude/pipeline-log.md
.claude/handoff.md
GITIGNORE
    echo "  UPDATED: .gitignore (added Claude entries)"
  else
    echo "  SKIP: .gitignore (Claude entries already present)"
  fi
fi

echo ""
echo "Done. Next steps:"
echo "  1. Edit CLAUDE.md with your project's tech stack and validation commands"
echo "  2. Edit .claude/agents/builder.md to list your tech stack"
echo "  3. Edit .claude/agents/security.md for project-specific security concerns"
echo "  4. Run: cd $TARGET && claude --agent orchestrator"
