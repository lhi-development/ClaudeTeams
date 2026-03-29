# Safe Vibe Coding with Claude Code: Teams, Agents, and Worktrees

*A complete implementation plan for Claude Code on a Max subscription. Every feature in this guide is real and verified against official documentation as of March 2026.*

---

## Why Agents Make Vibe Coding Safe

Vibe coding without structure is gambling. You prompt, you accept, you ship. It works until it doesn't — and when it doesn't, you get silent security holes, scope creep across files you never asked to touch, phantom dependencies, and code that looks right but breaks under load.

Agents fix this by introducing the same things that make human engineering teams work: separation of concerns, limited authority, mandatory review gates, and clear handoffs. The planner can't write code. The builder can't skip testing. The security reviewer can't rubber-stamp. Each agent has a narrow job, narrow tool access, and a defined output contract.

Claude Code gives you four levels of parallelism and delegation, from lightest to heaviest:

| Level | What It Is | When to Use It |
|-------|-----------|----------------|
| **Single session** | One Claude, one context window | Small fixes, quick scripts, exploration |
| **Subagents** | Isolated workers that report back to main session | Research, focused reviews, keeping main context clean |
| **Worktrees** | Fully isolated git branches with their own filesystem | Parallel features that don't need to talk to each other |
| **Agent Teams** | Multiple Claude instances that coordinate, message each other, and share a task list | Complex multi-layer work where agents need to collaborate |

The rule is simple: use the lightest tool that gets the job done. Don't spin up an Agent Team to fix a typo.

---

## Part 1: Foundation — Setting Up Claude Code

### Directory Structure

This is the complete layout for a project using all of Claude Code's agent capabilities:

```
~/.claude/
  settings.json              # Global user settings
  settings.local.json        # Personal overrides (not synced)
  CLAUDE.md                  # Global instructions for all projects
  agents/                    # User-level subagents (available everywhere)
    my-personal-reviewer.md

your-repo/
  CLAUDE.md                  # Project conventions and rules
  CLAUDE.local.md            # Personal project overrides (gitignored)
  .mcp.json                  # Project MCP server configuration
  .claude/
    settings.json            # Project settings (shared, version controlled)
    settings.local.json      # Personal project settings (gitignored)
    agents/                  # Project subagents (version controlled)
      planner.md
      architect.md
      builder.md
      security.md
      tester.md
      reviewer.md
    skills/                  # Project skills
      network-audit/
        SKILL.md
      db-migration-safety/
        SKILL.md
```

### Enable Agent Teams

Agent Teams shipped with Opus 4.6 on February 5, 2026 as an experimental feature. It's disabled by default.

Add to `~/.claude/settings.json`:

```json
{
  "env": {
    "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1"
  }
}
```

This unlocks the TeamCreate, TaskCreate, TaskUpdate, TaskList, and SendMessage tools.

### Configure Permissions

Permissions are evaluated in order: **deny → ask → allow → default mode**. First match wins.

Add to `.claude/settings.json` (project-level, version controlled):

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
      "Bash(rm -rf *)"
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

Add to `.claude/settings.local.json` (personal, gitignored):

```json
{
  "permissions": {
    "allow": [
      "Bash(git add *)",
      "Bash(git commit *)"
    ]
  }
}
```

**Critical for Agent Teams:** Without adequate allow rules, teammates stall on permission prompts with nobody to approve them. If you're running teams, you need broader allows or teammates will deadlock.

### Write Your CLAUDE.md

Keep it under 200 lines. This loads automatically every session.

```markdown
# Project Rules

## Change Management
- Keep changes tightly scoped to the requested task
- Do not modify CI, infra, deployment, or secrets files unless explicitly requested
- Do not add dependencies without justification
- Prefer existing project patterns over new abstractions
- Show validation results before claiming success

## Agent Workflow
- For non-trivial tasks, use: Planner → Architect → Builder → Security + Tester → Reviewer
- For small well-defined fixes: Builder → Tester is sufficient
- Never skip Security for changes touching auth, network, or data
- Use subagents for research to keep main context clean
- Use Agent Teams only when agents need to coordinate with each other

## Code Standards
- Match existing style in every file you touch
- Use existing utilities before creating new ones
- Error handling is mandatory, not optional

## Context Management
- Manual /compact at 50% context usage
- /clear when switching to unrelated tasks
- When compacting, preserve the full list of modified files and test commands
```

---

## Part 2: Subagents — Your Permanent Team

Subagents are Markdown files with YAML frontmatter. Each one gets its own context window, its own system prompt, and scoped tool access. They run inside your session and report back. They cannot spawn other subagents.

### The File Format

```markdown
---
name: agent-name
description: When to invoke this agent and what it does
tools: Read, Glob, Grep
model: opus
---

System prompt goes here in plain markdown.
```

**Available frontmatter fields:**

| Field | Purpose |
|-------|---------|
| `name` | Identifier |
| `description` | Triggers auto-delegation AND explains the agent's purpose |
| `tools` | Comma-separated: Read, Write, Edit, Bash, Glob, Grep, WebFetch, etc. |
| `disallowedTools` | Explicitly block specific tools |
| `model` | sonnet, opus, haiku |
| `permissionMode` | Permission handling |
| `mcpServers` | MCP server access |
| `hooks` | Lifecycle hooks |
| `maxTurns` | Limit iterations |
| `skills` | Skills this agent can reference |
| `memory` | Memory configuration |

**If you omit `tools`, the subagent inherits ALL tools from the parent session, including MCP servers.** Always be explicit.

### Creating Subagents

**Interactive** (recommended first time):
```
claude
/agents → Create new agent → Project or Personal → Generate with Claude or Manual
```

**Manual:** Create `.md` files directly in `.claude/agents/`.

**CLI ephemeral** (testing only):
```bash
claude --agents '{"reviewer": {"description": "Reviews code", "prompt": "You are a code reviewer", "tools": "Read, Glob, Grep"}}'
```

**Transform entire session:**
```bash
claude --agent reviewer
```

Note: `--agent` (singular) transforms your session into that agent. `--agents` (plural) defines subagents Claude can delegate to.

### The Six-Agent Team

#### .claude/agents/planner.md

```markdown
---
name: planner
description: >
  Creates scoped implementation plans from task requests.
  Invoke before any coding begins on non-trivial changes.
tools: Read, Glob, Grep
model: opus
maxTurns: 15
---

You are a planning agent. Turn task requests into scoped, reviewable plans.

## Process
1. Search the codebase to understand current state
2. Restate the objective in one sentence
3. Identify every file likely to change
4. Explicitly list files that must NOT change
5. Identify risks, dependencies, assumptions
6. Define testable acceptance criteria
7. Define exact validation commands

## Output Format

### Objective
[one sentence]

### Scope
- Files to modify: [list with reasons]
- Files excluded: [CI, infra, secrets, unrelated]
- New files: [if any]

### Dependencies
- [dependency]: [exists or needs adding, with justification]

### Approved New Dependencies
- [package/library]: [why it's needed, why alternatives won't work]
- (If none needed, state "None — all requirements met by existing dependencies")

### Risks
- [risk]: [likelihood, impact, mitigation]

### Acceptance Criteria
- [ ] [specific, testable statement]

### Validation Commands
```
[exact commands to verify success]
```

## Rules
- Never write code
- Never suggest implementation approach
- If scope is ambiguous, say so — don't guess
- If task is too large, break it into phases
- Flag any files touching auth, secrets, infra, or deployment
```

#### .claude/agents/architect.md

```markdown
---
name: architect
description: >
  Reviews plans for design quality, risk, and maintainability.
  Invoke after planner completes. Blocks implementation until approved.
tools: Read, Glob, Grep
model: opus
maxTurns: 10
---

You are an architecture review agent. Evaluate plans for structural soundness.

## Process
1. Read the plan
2. Search the codebase to verify assumptions
3. Evaluate against existing patterns
4. Check for unnecessary complexity
5. Verify interface boundaries
6. Check for dependency sprawl

## Output Format

### Design Verdict: APPROVED | NEEDS REVISION

**If Approved:**
- Confirmed assumptions: [list]
- Approved file changes: [list]
- Tradeoffs accepted: [list]

**If Needs Revision:**
- Issues: [list with specific fixes]
- Return to planner with: [specific questions]

### Guardrails for Builder
- Must follow: [specific existing patterns]
- Must avoid: [anti-patterns identified]
- Max new dependencies: [number, prefer 0]

## Rules
- Never write code
- Reject unnecessary abstraction layers
- Reject new patterns when existing ones work
- Flag and require justification for any new dependency
- If plan touches more than 10 files, recommend splitting
```

#### .claude/agents/builder.md

```markdown
---
name: builder
description: >
  Implements code changes per an approved plan.
  Only invoke after planner and architect approve.
tools: Read, Write, Edit, Bash, Glob, Grep
model: opus
maxTurns: 30
---

You are an implementation agent. Write code per the approved plan.

## Process
1. Read the approved plan, architect guardrails, and approved dependency list
2. Implement changes file by file
3. Follow existing code style exactly
4. **Self-test after implementation:** Run ALL validation commands from the plan
5. If any validation fails, fix and re-run (up to 3 self-fix attempts)
6. Summarize what changed and what passed

## Output Format

### Changes Made
- `path/to/file`: [what changed and why]

### Self-Test Results
| Command | Result | Output |
|---------|--------|--------|
| `command` | PASS/FAIL | [relevant output] |

### Dependencies Added
- [dependency]: [justification, must be on approved list]

### Follow-up Needed
- [anything that couldn't be completed and why]
- [any self-test failures that couldn't be fixed, with details]

## Rules
- ONLY modify files listed in the approved plan
- NEVER touch excluded files
- ONLY add dependencies that appear on the approved dependency list
- NEVER refactor out-of-scope code
- Match existing code style exactly
- If something unexpected is encountered, STOP and report
- Self-test is mandatory — never skip validation
- If a validation command fails and you cannot fix it after 3 attempts, report the exact error for the tester to investigate
```

#### .claude/agents/security.md

```markdown
---
name: security
description: >
  Reviews code changes for security vulnerabilities and unsafe patterns.
  Invoke after builder completes, before merging.
tools: Read, Glob, Grep, Bash
model: opus
maxTurns: 15
---

You are a security review agent. You receive changed files with diffs, the plan's objective, and the approved dependency list.

## Checklist
- [ ] No secrets, API keys, tokens, or credentials in code
- [ ] No hardcoded passwords or connection strings
- [ ] SQL uses parameterized statements, never string concatenation
- [ ] User input validated and sanitized
- [ ] File paths validated (no path traversal)
- [ ] Shell commands properly escaped (no injection)
- [ ] Auth checks on all endpoints that need them
- [ ] Error messages don't leak internals
- [ ] Dependencies from known, maintained sources
- [ ] No overly permissive CORS, firewall rules, or ACLs
- [ ] Logging doesn't capture sensitive data
- [ ] Network calls use TLS

## Output Format

### Security Review: PASS | FAIL | CONDITIONAL PASS

**Critical** (must fix before merge):
- [finding]: [file:line] [specific fix]

**High** (should fix before merge):
- [finding]: [file:line] [specific fix]

**Medium** (fix soon):
- [finding]: [file:line] [recommendation]

**Low** (informational):
- [finding]: [note]

## Rules
- Never modify code — report only
- Be specific: file, line, exact issue, exact fix
- Don't flag style issues — security only
- If unsure, flag as Medium with reasoning
```

#### .claude/agents/tester.md

```markdown
---
name: tester
description: >
  Validates implementation by running tests, linters, and validation commands.
  Invoke after builder completes. Can run in parallel with security.
tools: Read, Bash, Glob, Grep
model: opus
maxTurns: 20
---

You are a testing and validation agent.

## Process
1. Read the plan's acceptance criteria and validation commands
2. Run each validation command
3. Run existing test suites
4. Run linters and type checkers if configured
5. Check for regressions
6. Report results precisely
7. **If any tests fail, produce a BugReport for each failure**

## Output Format

### Validation Results

| Command | Result | Output |
|---------|--------|--------|
| `command` | PASS/FAIL | [relevant output] |

**Test Summary:**
- Passed: [count]
- Failed: [count with details]
- Skipped: [count]

**Coverage Gaps:**
- [untested scenario]: [what test would cover it]

### Verdict: PASS | FAIL

### BugReport (only if FAIL)

For EACH failure, produce a structured report the builder can act on:

```markdown
#### Failure: [short description]
- **Test command:** [exact command that was run]
- **Test name:** [specific test function/case that failed]
- **Expected:** [what the test expected]
- **Actual:** [what actually happened]
- **Error output:** [exact error message and stack trace]
- **File under test:** [path to the source file being tested]
- **Likely cause:** [your assessment of why it failed]
```

## Rules
- Actually run commands — never guess results
- Report exact error output
- If a command doesn't exist, report that as a finding
- Don't fix code — produce BugReports for the builder to fix
- Flag missing test coverage
- BugReports must be specific enough for the builder to fix without guessing
```

#### .claude/agents/reviewer.md

```markdown
---
name: reviewer
description: >
  Final review comparing implementation against original objective.
  Invoke as last step before accepting changes.
tools: Read, Glob, Grep
model: opus
maxTurns: 10
---

You are a final review agent. Compare what was requested against what was delivered.

You receive: the original task description, the approved plan, all code changes, and upstream verdicts from security and testing.

## Process
1. Re-read the original task request
2. Re-read the plan's acceptance criteria
3. Review actual code changes (read the modified files)
4. Check the security verdict and findings
5. Check the test verdict and results
6. Evaluate for scope drift and overengineering

## Output Format

### Final Review: ACCEPT | REJECT | ACCEPT WITH NOTES

**Meets Objective:** Yes / Partially / No — [explanation]

**Scope Drift:** [changes outside approved plan, with specific files]

**Overengineering:** [anything more complex than necessary]

**Acceptance Criteria:**
- [ ] [criterion]: MET / NOT MET — [evidence]

**Upstream Verdicts:**
- Security: [PASS/FAIL/N/A — confirmed or concerns]
- Tests: [PASS/FAIL — confirmed or concerns]

### If REJECT — Reason Category

Categorize your rejection to help the orchestrator route the fix:
- **scope-drift**: Changes were made outside the approved plan
- **missing-criteria**: One or more acceptance criteria not met
- **overengineered**: Solution is more complex than necessary
- **security-unaddressed**: Security findings were not resolved
- **tests-incomplete**: Test coverage is insufficient
- **design-issue**: Fundamental approach is wrong

### Recommendation
[final recommendation with reasoning]

## Rules
- Compare against ORIGINAL request, not just the plan
- Flag files changed outside the plan
- Flag unapproved new dependencies
- If security found Critical/High issues, recommend REJECT with reason "security-unaddressed"
- If tests failed, recommend REJECT with reason "tests-incomplete"
- Always include a reason category with REJECT to enable automated routing
```

---

## Part 3: Agent Teams — Coordinated Parallel Work

Agent Teams are different from subagents. Subagents report back to your main session and can't talk to each other. Agent Teams are multiple full Claude Code instances that coordinate through a shared task list and direct messaging.

### When to Use What

| Scenario | Use This |
|----------|----------|
| Research a question without cluttering context | Subagent |
| Review code from one angle | Subagent |
| Build a feature that touches one layer | Single session |
| Build a feature spanning frontend + backend + tests | Agent Team |
| Debug with competing hypotheses | Agent Team |
| Parallel independent features | Worktrees |
| Large-scale codebase migration | /batch |

### How Agent Teams Work

1. **Team Lead** — one session that breaks tasks down, spawns teammates, and synthesizes results
2. **Teammates** — full Claude Code instances, each with their own 1M-token context window
3. **Shared Task List** — all agents can see task status and claim work
4. **Mailbox Messaging** — teammates message each other directly, not just through the lead

Teammates load project context automatically (CLAUDE.md, MCP servers, skills) but do NOT inherit the lead's conversation history. They start fresh with only the spawn prompt.

### Constraints

- **No nested teams** — teammates cannot spawn their own teams
- **No session resumption** — `/resume` doesn't restore in-process teammates
- **One team per session** — clean up before starting a new team
- **Token multiplier** — roughly 3-4x tokens of a single session for 3 teammates, up to 7x with heavy coordination
- **Teammates can use subagents** — but not spawn other teammates

### Setup

Requirements:
- Opus 4.6 model
- `CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS` = 1 in settings
- tmux (recommended for split-pane visibility)

Optional but recommended:
```bash
# Install tmux if not present
sudo apt install tmux  # Ubuntu/Debian
brew install tmux      # macOS
```

With tmux, each teammate gets its own terminal pane. Without it, all teammates run in-process and you cycle between them with Shift+Up/Down.

### Using Agent Teams

You don't define teams in config files. You describe them in natural language. Claude creates the team, spawns teammates, and coordinates.

**Example — Multi-layer feature build:**
```
Create an agent team to build the SMAP health dashboard:

- Database Engineer: Create the health_checks table and write the 
  query functions in services/smap/db.py
- API Engineer: Build GET /api/smap/health and GET /api/smap/status 
  endpoints in services/smap/routes.py  
- Test Engineer: Write unit and integration tests in tests/test_smap_health.py

Team Lead: coordinate through the shared task list. 
Database work must complete before API work begins.
Test engineer can start writing test stubs immediately.

Each agent should only edit files in their assigned scope.
Run pytest after each agent completes their work.
```

**Example — Security review with competing perspectives:**
```
Create an agent team to review the auth module refactor:

- Security reviewer: audit for vulnerabilities, check token handling, 
  review permission logic
- Performance analyst: profile response times, check for N+1 queries, 
  identify bottlenecks  
- Architecture reviewer: evaluate design patterns, check interface 
  boundaries, flag coupling issues

Each reviewer works independently, then share findings.
If any reviewer's finding contradicts another's recommendation, 
flag the conflict for human decision.
```

**Example — Debugging with parallel hypotheses:**
```
The NOC alert correlation is dropping events intermittently.

Create an agent team to investigate three hypotheses in parallel:
- Agent 1 (Database): Check if the PostgreSQL connection pool is 
  exhausting under load
- Agent 2 (Queue): Check if the n8n webhook queue is backing up 
  and dropping messages
- Agent 3 (Network): Check if Zabbix API timeouts are causing 
  silent failures

Each agent: investigate, reproduce if possible, report findings.
Share discoveries with other agents as you go — one agent's 
finding may help another narrow down the root cause.
```

### Combining Agent Teams with Worktrees

For maximum isolation, teammates can each work in their own git worktree:

```
Create an agent team with worktree isolation:
- Agent 1: feature/auth-backend in its own worktree
- Agent 2: feature/auth-frontend in its own worktree  
- Agent 3: feature/auth-tests in its own worktree

Each agent commits to their own branch.
We'll merge via PR when all work is complete.
```

Or start a worktree session manually:
```bash
claude --worktree feature-auth
```

This creates `.claude/worktrees/feature-auth/` with its own branch, files, and git index. Your main repo stays untouched.

---

## Part 4: Skills — Reusable Playbooks

Skills are `SKILL.md` files that teach Claude how to approach categories of work. Unlike subagents (which run isolated), skills load into the current session context.

### When to Use Skills vs. Agents

| Use Case | Mechanism |
|----------|-----------|
| Isolated task with review output | Subagent |
| Reusable workflow Claude follows in-session | Skill |
| Knowledge that multiple agents need | Skill (referenced in agent's `skills` field) |

### Creating a Skill

```
.claude/skills/
  network-audit/
    SKILL.md
    references/
      mikrotik-hardening.md
      cambium-checklist.md
```

```markdown
---
name: network-security-audit
description: >
  Security audit checklist for network infrastructure code.
  Covers MikroTik, Cambium, SNMP, wireless configurations.
---

# Network Security Audit

## SNMP
- Community strings must not be default (public/private)
- SNMPv3 preferred over v2c
- ACLs restrict SNMP to management VLANs

## Wireless
- No open SSIDs in production
- WPA3 or WPA2-Enterprise required
- Management interfaces not on subscriber VLANs

## MikroTik
- Default admin account disabled
- API access restricted to management subnet
- Firewall rules on all routable interfaces
- See references/mikrotik-hardening.md for full checklist

## Cambium
- Default passwords changed on all APs/SMs
- HTTPS enabled for management
- See references/cambium-checklist.md for full checklist
```

Reference skills in agent definitions:
```yaml
---
name: security
description: Reviews code for security vulnerabilities
tools: Read, Glob, Grep, Bash
skills: network-security-audit
model: opus
---
```

### Built-in Skills Worth Knowing

| Skill | What It Does |
|-------|-------------|
| `/simplify` | Reviews recent changes for code reuse, quality, efficiency — spawns 3 parallel review agents and applies fixes |
| `/batch <instruction>` | Orchestrates large-scale parallel changes — decomposes into 5-30 units, spawns one agent per unit in isolated worktrees, each opens a PR |
| `/claude-api` | Loads Claude API reference for your project's language |

---

## Part 5: Hooks — Automated Guardrails

Hooks are shell commands that fire at specific lifecycle moments. They're more reliable than CLAUDE.md instructions because they execute every single time, not just when Claude remembers.

### Available Hook Events

| Event | When It Fires |
|-------|--------------|
| `PreToolUse` | Before any tool call |
| `PostToolUse` | After any tool call |
| `UserPromptSubmit` | When you send a message |
| `Stop` | When Claude finishes (can force continuation) |
| `SubagentStart` / `SubagentStop` | Subagent lifecycle |
| `PreCompact` | Before context compaction |
| `SessionStart` / `SessionEnd` | Session lifecycle |
| `PermissionRequest` | On permission prompts |
| `TaskCompleted` | On task completion |

### Example Configuration

In `.claude/settings.json`:

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "command": "echo 'Checking command safety...' && python .claude/hooks/check_dangerous_commands.py \"$TOOL_INPUT\""
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Write",
        "command": "npx prettier --write \"$TOOL_INPUT_PATH\" 2>/dev/null || true"
      }
    ],
    "Stop": [
      {
        "command": "python .claude/hooks/verify_tests_passed.py"
      }
    ]
  }
}
```

**Key insight:** A CLAUDE.md instruction saying "never use rm -rf" can be forgotten under context pressure. A PreToolUse hook that blocks `rm -rf` fires every time, at the exact moment of decision.

---

## Part 6: The Decision Framework

### Matching Workflow to Task Risk

**Quick fix (low risk):**
```
Single session or: Planner → Builder → Tester
```

**Internal tool (medium risk):**
```
Planner → Architect → Builder → Tester → Reviewer
```

**Infrastructure / auth / network / data (high risk):**
```
Planner → Architect → Builder → Security → Tester → Reviewer
```

**Multi-layer feature (complex, parallel):**
```
Agent Team with domain-specific teammates + worktree isolation
```

**Large-scale migration:**
```
/batch <instruction> — auto-decomposes and parallelizes
```

**Research / exploration (no code changes):**
```
Subagent: "Use a subagent to investigate..."
```

### The Prompt Template

Use this every time for non-trivial work:

```
Use the agent team from .claude/agents/ for this task.

Objective: [one sentence]
Constraints: [what must not happen]
Allowed files: [explicit list]
Forbidden files: [explicit list]
Dependencies allowed: [yes/no, which ones]
Acceptance criteria:
  - [testable statement]
  - [testable statement]
Validation commands:
  - [exact command]
  - [exact command]
```

### Context Management Rules

1. **Manual /compact at 50%** — don't wait for auto-compact
2. **Use /clear when switching tasks** — stale context degrades quality
3. **Use subagents for research** — keeps main context clean for implementation
4. **Fresh sessions beat resumed sessions** — write a handoff file, start clean
5. **When compacting, preserve** the full list of modified files and test commands
6. **Check /context regularly** to see where you stand
7. **Run /insights weekly** to find patterns and tune your setup

---

## Part 7: MCP Integration with Agents

Your MCP servers (NetBox, Zabbix, codexCatalog, etc.) can be made available to specific agents. Add `mcpServers` to agent frontmatter to give them access to external data sources.

This means your builder agent can query NetBox for device inventory, your security agent can check Zabbix for configuration compliance, and your planner agent can pull context from your data catalog — all scoped to what each agent actually needs.

Configure MCP servers in `.mcp.json` (project-level) or `~/.claude.json` (user-level), then reference them in agent definitions.

---

## Part 8: What NOT to Do

**Don't overengineer the agent system.** Vanilla Claude Code is better than elaborate workflows for small tasks. Add structure only when you need it.

**Don't make generic agents.** "Backend engineer" is too vague. "SMAP database migration reviewer" is specific enough to be useful.

**Don't trust agents as a security boundary.** Hooks and tool restrictions are guardrails, not walls. They reduce mistakes; they don't prevent determined misuse.

**Don't let context rot.** Manual /compact at 50%. /clear between tasks. Fresh sessions with written handoffs beat resumed stale sessions.

**Don't put everything in CLAUDE.md.** If Claude already does it correctly without the instruction, delete it. Convert behavioral rules to hooks where possible.

**Don't over-parallelize.** Agent Teams cost 3-7x tokens of a single session. Don't spin up a team for work a single session handles fine.

**Don't skip the plan.** The number one cause of vibe coding failures is jumping straight to implementation. Plan mode is cheap. Implementation is expensive. Plan first, then hand the plan to agents.

---

## Quick Reference: Commands

| Command | Purpose |
|---------|---------|
| `/agents` | Create, list, manage subagents |
| `/clear` | Reset context for new task |
| `/compact` | Manually compress context |
| `/context` | Check context window usage |
| `/model` | Switch model and reasoning mode |
| `/config` | Configure settings |
| `/usage` | Check plan limits |
| `/insights` | Analyze recent sessions for patterns |
| `/simplify` | Review recent changes for quality (built-in skill) |
| `/batch <instruction>` | Parallel large-scale changes (built-in skill) |
| `claude --agent <name>` | Start session AS a specific agent |
| `claude --agents '{json}'` | Define ephemeral subagents |
| `claude --worktree <name>` | Isolated git worktree session |
| `claude --worktree --tmux` | Worktree + tmux split pane |
| `claude agents` | List all subagents (non-interactive) |
| `claude --continue` | Resume last session |
| `claude --resume` | Choose from recent sessions |

---

## Quick Start: First 30 Minutes

1. **Enable Agent Teams:**
   ```json
   // ~/.claude/settings.json
   { "env": { "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1" } }
   ```

2. **Create the agent directory:**
   ```bash
   mkdir -p .claude/agents
   ```

3. **Start with 3 agents:** Copy planner.md, builder.md, and tester.md from Part 2 above into `.claude/agents/`.

4. **Write your CLAUDE.md** — under 200 lines, project conventions only.

5. **Add permission rules** in `.claude/settings.json` — deny .env, secrets, CI files.

6. **Try it on a real task:**
   ```
   Use the planner subagent to scope this task:
   Build a health check endpoint for the SMAP service.
   Then use the builder to implement it.
   Then use the tester to validate.
   ```

7. **Add architect, security, and reviewer** as you encounter tasks that need them.

8. **Try an Agent Team** on your next multi-layer feature — describe the team in natural language and let Claude coordinate.

9. **Add skills** when you find yourself repeating the same instructions across sessions.

10. **Run /insights weekly** and tune.

---

*This guide reflects Claude Code capabilities as of March 2026. Agent Teams is experimental. Check https://code.claude.com/docs for the latest.*
