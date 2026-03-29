# Claude Code Teams & Agents: Setup Guide

*Everything you need to configure Claude Code for structured, multi-agent development. Assumes Claude Code is already installed and you have a Max subscription with Opus 4.6 access.*

---

## 1. Enable Agent Teams

Add to `~/.claude/settings.json`:

```json
{
  "skipDangerousModePermissionPrompt": true,
  "env": {
    "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1"
  }
}
```

This unlocks: TeamCreate, TaskCreate, TaskUpdate, TaskList, SendMessage tools.

**Optional but recommended:** Install tmux for split-pane visibility of teammates.
```bash
sudo apt install tmux    # Ubuntu/Debian
brew install tmux        # macOS
```

---

## 2. Project Directory Structure

Create this in your repo root:

```
your-repo/
  CLAUDE.md                    # Project conventions (< 200 lines)
  CLAUDE.local.md              # Personal overrides (gitignore this)
  .mcp.json                    # MCP server config (if using)
  .claude/
    settings.json              # Project permissions (version controlled)
    settings.local.json        # Personal permissions (gitignore this)
    agents/                    # Agent definitions
      orchestrator.md          # The team lead (entry point)
      planner.md
      architect.md
      builder.md
      security.md
      tester.md
      reviewer.md
    skills/                    # Reusable playbooks (optional)
      your-skill/
        SKILL.md
```

```bash
mkdir -p .claude/agents .claude/skills
```

---

## 3. Set Permissions

Permissions are evaluated in order: **deny > ask > allow > default mode**. First match wins.

The orchestrator will ask you at the start of each session whether you want **interactive** or **autonomous** mode. Your permission config needs to support whichever mode you plan to use.

### Interactive Mode Permissions

Use this when you'll be present to approve tool calls. More restrictive — the human is the safety net.

**Project-level** `.claude/settings.json`:

```json
{
  "permissions": {
    "deny": [
      "Read(./.env)",
      "Read(./.env.*)",
      "Read(**/.credentials*)",
      "Read(**/secrets/**)",
      "Edit(.github/workflows/**)",
      "Edit(**/Dockerfile*)",
      "Edit(**/docker-compose*)",
      "Bash(rm -rf *)",
      "Bash(git push *)",
      "Bash(git push --force *)",
      "Bash(git reset --hard *)"
    ],
    "allow": [
      "Bash(npm run lint)",
      "Bash(npm run test *)",
      "Bash(python -m pytest *)",
      "Bash(git status)",
      "Bash(git diff *)",
      "Bash(git log *)"
    ]
  }
}
```

**Personal** `.claude/settings.local.json` (gitignored):

```json
{
  "permissions": {
    "allow": [
      "Bash(git add *)",
      "Bash(git commit *)",
      "Bash(git checkout *)",
      "Bash(git branch *)"
    ]
  }
}
```

### Autonomous Mode Permissions

Use this when you want to walk away and let the team work independently. More permissive — the deny list is the safety net, not the allow list.

**Critical:** In autonomous mode, teammates run non-interactively. Without sufficient `allow` rules, they stall on permission prompts with no one to approve. This deadlocks the pipeline.

**Project-level** `.claude/settings.json`:

```json
{
  "permissions": {
    "defaultMode": "bypassPermissions",
    "deny": [
      "Read(./.env)",
      "Read(./.env.*)",
      "Read(**/.credentials*)",
      "Read(**/secrets/**)",
      "Edit(.github/workflows/**)",
      "Edit(**/Dockerfile*)",
      "Edit(**/docker-compose*)",
      "Bash(rm -rf *)",
      "Bash(git push *)",
      "Bash(git push --force *)",
      "Bash(git reset --hard *)",
      "Bash(git checkout main)",
      "Bash(git checkout master)",
      "Bash(git merge *)"
    ],
    "allow": [
      "Read(*)",
      "Write(*)",
      "Edit(*)",
      "Glob(*)",
      "Grep(*)",
      "Bash(npm run *)",
      "Bash(npx *)",
      "Bash(python -m pytest *)",
      "Bash(python *)",
      "Bash(pip install *)",
      "Bash(npm install *)",
      "Bash(git status)",
      "Bash(git diff *)",
      "Bash(git log *)",
      "Bash(git add *)",
      "Bash(git commit *)",
      "Bash(git checkout -b *)",
      "Bash(git branch *)",
      "Bash(ls *)",
      "Bash(cat *)",
      "Bash(mkdir *)"
    ]
  }
}
```

The deny list blocks destructive operations. The allow list permits everything the agents need to build, test, and commit without human interaction. The agents still can't push, merge to main, force-reset, or access secrets.

---

## 4. Write Your CLAUDE.md

Keep under 200 lines. This loads every session, every agent.

```markdown
# Project Rules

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

## Code Standards
- Match existing style in every file you touch
- Use existing utilities before creating new ones
- Error handling is mandatory

## Validation (all must pass before any task is complete)
- Build: [e.g., npm run build]
- Lint: [e.g., npm run lint]
- Type check: [e.g., npx tsc --noEmit]
- Tests: [e.g., npm run test]
- Format: [e.g., npx prettier --check .]

## Context Management
- Manual /compact at 50% context usage
- /clear when switching to unrelated tasks
- Preserve the full list of modified files and test commands when compacting
```

**Important:** Fill in the Validation section with your project's actual commands. These are what every agent uses to verify their work. If you skip this, agents won't know how to validate.

---

## 5. Create the Agent Definitions

Copy the seven agent files into `.claude/agents/`. The orchestrator is the entry point; the other six are the pipeline workers it coordinates.

### Agent file format

```markdown
---
name: agent-name
description: When to invoke this agent and what it does
tools: Read, Glob, Grep
model: opus
maxTurns: 15
---

System prompt goes here.
```

| Field | Purpose | Default if omitted |
|-------|---------|-------------------|
| `name` | Identifier | Required |
| `description` | Triggers auto-delegation + explains purpose | Required |
| `tools` | Comma-separated tool list | **Inherits ALL parent tools** (dangerous) |
| `model` | opus, sonnet, haiku | Parent model |
| `maxTurns` | Iteration limit | Unlimited (**always set this**) |
| `skills` | Skills this agent can reference | None |
| `mcpServers` | MCP server access | None |

**Always set `tools` explicitly.** Omitting it gives the agent everything.
**Always set `maxTurns`.** A runaway agent with unlimited turns burns the entire context budget.

### The seven agents

| Agent | Purpose | Tools | maxTurns |
|-------|---------|-------|----------|
| **orchestrator** | Team lead — decomposes tasks, runs pipeline, coordinates | Read, Write, Edit, Bash, Glob, Grep, Agent, TaskCreate, TaskUpdate, TaskList, TeamCreate, SendMessage | 100 |
| **planner** | Scopes work, identifies files, defines acceptance criteria | Read, Glob, Grep | 15 |
| **architect** | Reviews plan for design quality, blocks bad designs | Read, Glob, Grep | 10 |
| **builder** | Implements code per approved plan, self-tests | Read, Write, Edit, Bash, Glob, Grep | 30 |
| **security** | Audits for vulnerabilities | Read, Glob, Grep, Bash | 15 |
| **tester** | Runs tests, produces BugReports on failure | Read, Bash, Glob, Grep | 20 |
| **reviewer** | Compares delivery against original request | Read, Glob, Grep | 10 |

Full agent definitions are in the companion guide (`claude-code-teams-agents-guide.md`, Part 2).

---

## 6. Launching a Pipeline

This is the end-to-end flow. The orchestrator handles everything after step 3.

### Start the orchestrator
```bash
claude --agent orchestrator
```

### Give it your task
Paste your task description. For autonomous mode, use a lighter prompt — the orchestrator will ask you detailed questions:

```
Build a health check endpoint for the SMAP service that reports
database connectivity, queue depth, and last-sync timestamp.
It should return JSON and follow the existing endpoint patterns.
```

### Answer the mode question
The orchestrator will ask: **Interactive or Autonomous?**

- **Interactive:** You stay and approve each stage. Good for learning the system or exploratory work.
- **Autonomous:** The orchestrator asks you 13-15 scoping questions, confirms its understanding, then runs the full pipeline without you. Good for well-understood tasks where you want to walk away.

### Answer scoping questions (autonomous mode)
The orchestrator will ask about objectives, boundaries, acceptance criteria, risk areas, and git workflow. Answer thoroughly — these answers replace the human checkpoints.

### Walk away (autonomous mode)
After you confirm the orchestrator's summary, it runs:
1. Creates a feature branch
2. Plans → Architecture review → Build (with self-testing) → Security + Tests (parallel) → Final review
3. Fixes any failures through builder fix cycles
4. Commits after each stage
5. Writes progress to `.claude/pipeline-log.md`

### Check results when you return
```bash
# See what happened
cat .claude/pipeline-log.md

# See all changes
git log main..[branch-name]
git diff main...[branch-name]

# Run validation yourself
npm run test  # (or your project's test command)
```

---

## 7. When to Use What

| Scenario | Mechanism | Token cost |
|----------|-----------|-----------|
| Small fix, quick script | Single session | 1x |
| Research without cluttering context | Subagent | ~1x |
| Feature touching one layer | Orchestrator pipeline | 2-3x |
| Feature spanning frontend + backend + tests | Agent Team via orchestrator | 3-4x |
| Parallel independent features | Worktrees | 1x per worktree |
| Large-scale migration | `/batch` | Variable |
| Debugging with competing hypotheses | Agent Team via orchestrator | 3-4x |

### Risk-based workflow selection

| Risk level | Pipeline |
|-----------|----------|
| **Low** (typo fix, style change) | Single session or Builder > Tester |
| **Medium** (internal tool, new endpoint) | Planner > Architect > Builder > Tester > Reviewer |
| **High** (auth, infra, network, data) | Planner > Architect > Builder > Security + Tester > Reviewer |
| **Complex parallel** (multi-layer feature) | Agent Team with domain-specific teammates |

---

## 8. Prompt Templates

### Interactive mode (standard)

```
Objective: [one sentence]
Constraints: [what must not happen]
Allowed files: [explicit list, or "planner decides"]
Forbidden files: [explicit list]
Dependencies allowed: [yes/no, which ones]
Acceptance criteria:
  - [testable statement]
  - [testable statement]
Validation commands:
  - [exact command]
```

### Autonomous mode (walk-away)

You can keep this light. The orchestrator's scoping interview will fill in the details.

```
[Describe what you want built/fixed/changed. Include context about why
and any constraints you care about. The orchestrator will ask you
detailed questions before starting.]
```

---

## 9. Hooks (Optional Guardrails)

Hooks are shell commands that fire at lifecycle moments. More reliable than CLAUDE.md instructions because they execute every time.

Add to `.claude/settings.json`:

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "command": "python .claude/hooks/check_dangerous_commands.py \"$TOOL_INPUT\""
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Write",
        "command": "npx prettier --write \"$TOOL_INPUT_PATH\" 2>/dev/null || true"
      }
    ]
  }
}
```

| Event | When it fires |
|-------|--------------|
| PreToolUse / PostToolUse | Before/after any tool call |
| UserPromptSubmit | When you send a message |
| Stop | When Claude finishes |
| SubagentStart / SubagentStop | Subagent lifecycle |
| SessionStart / SessionEnd | Session lifecycle |

---

## 10. Things to Avoid

- **Don't over-architect.** Single session > subagent > team. Use the lightest tool that works.
- **Don't make generic agents.** "Backend engineer" is too vague. Be specific.
- **Don't trust agents as security boundaries.** They're guardrails, not walls.
- **Don't let context rot.** `/compact` at 50%, `/clear` between tasks.
- **Don't stuff CLAUDE.md.** If Claude already does it right, don't instruct it. Convert rules to hooks where possible.
- **Don't skip planning.** Plans are cheap. Bad implementations are expensive.
- **Don't forget your validation commands.** The Validation section in CLAUDE.md is what agents use to verify their work. Fill it in.

---

## Quick Reference

| Command | Purpose |
|---------|---------|
| `claude --agent orchestrator` | **Launch the pipeline** |
| `/agents` | Manage subagents |
| `/clear` | Reset context |
| `/compact` | Compress context |
| `/context` | Check context usage |
| `/model` | Switch model |
| `/simplify` | Review recent changes |
| `/batch <instruction>` | Parallel large-scale changes |
| `claude --agent <name>` | Start AS a specific agent |
| `claude --worktree <name>` | Isolated worktree session |

---

*Based on Claude Code capabilities as of March 2026. Agent Teams is experimental.*
