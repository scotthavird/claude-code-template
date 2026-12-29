# Claude Code Template

An opinionated, comprehensive [Claude Code](https://code.claude.com/) starter
template — installable as a plugin, forkable as a base repo, runnable in a
devcontainer.

Covers: slash commands, subagents, auto-triggered skills, output styles,
status line, hooks, MCP servers, CI/CD (GitHub Actions + GitLab), Agent SDK
examples, devcontainer with egress firewall, and more.

## Install as a plugin

If you already use Claude Code:

```
/plugin install dev-starter-kit --marketplace scotthavird/claude-code-template
```

The plugin is named `dev-starter-kit` because Claude Code reserves plugin
names that start with `claude-`. Its components are namespaced under that
name, for example `/dev-starter-kit:commit`.

The plugin gives you the commands, subagents, skills, output styles, the
theme, the MCP servers and the `bin/` helper. It doesn't bring the hooks,
the status line or the permission rules. Those live in
`.claude/settings.json`, so you get them by forking or copying the repo.

## Fork as a base

1. **Use this template** to create a new repo.
2. **Open in a container** — VS Code / Cursor will prompt to "Reopen in Container", or use `Cmd+Shift+P` → _Dev Containers: Reopen in Container_. Claude Code, Prettier, ESLint, Ruff, and GH extensions are pre-installed.
3. **Authenticate** — copy `.claude/settings.local.json.example` → `.claude/settings.local.json` and add your `ANTHROPIC_API_KEY`, or run `claude /login`.
4. **Start a session** — `claude` in the repo root.
5. **Try a command** — `/analyze-project`, `/pr-review`, or `/debug`.

## Feature films

Short motion-graphics films of new Claude Code features, recorded from the
real `claude` CLI by the [Feature Showcase Pipeline](showcase/README.md).
Full gallery: [docs/features](docs/features/README.md).

<!-- showcase:start -->
<table>
<tr><td align="center" valign="top"><a href="docs/features/goal-until-green.md"><img src="docs/features/goal-until-green/poster.png" width="360" alt="/goal"><br><b>/goal</b></a><br><sub>v2.1.139 · commands</sub><br><sub>Set the finish line. Claude keeps working until it's true.</sub></td><td align="center" valign="top"><a href="docs/features/redact-tool-output.md"><img src="docs/features/redact-tool-output/poster.png" width="360" alt="Redact Secrets"><br><b>Redact Secrets</b></a><br><sub>v2.1.122 · hooks</sub><br><sub>Your hook rewrites tool output. Secrets never reach the model.</sub></td></tr>
</table>
<!-- showcase:end -->

## What's inside

### Slash commands (14)

`/analyze-project` `/commit` `/pr` `/test` `/lint-fix` `/pr-review`
`/security-audit` `/debug` `/refactor` `/explain` `/doc` `/implement-issue`
`/showcase` `/fix-until-green`

`/pr-review` was called `/review` until v2.1.223, when Claude Code made the
built-in `/review` an alias of `/code-review`. Use `/pr-review` for the
template's `pr-reviewer` subagent and `/code-review` for the built-in review.

[`REVIEW.md`](REVIEW.md) customizes `/code-review` (v2.1.333+): what to always
flag, what to skip, and how to cite findings. Edit it to fit your project. You
get it by forking or copying the repo; the plugin install doesn't include it.
See [best practices](docs/best-practices.md#tailor-code-review-with-reviewmd).

### Subagents (7)

`security-auditor` `doc-generator` `test-runner` `pr-reviewer`
`refactor-planner` `debugger` `dependency-auditor`

### Skills (7, auto-triggered)

`review-checklist` `db-migration` `test-writing` `api-design`
`performance-audit` `accessibility` `effort-aware`

`review-checklist` used to be called `code-review`. A project skill with that
name replaces the built-in `/code-review`, which then never reads `REVIEW.md`.

### Output styles (3)

`concise` `educational` `review`

### Hooks (real, not just logging)

- **Format on save** — Prettier / Ruff / gofmt / rustfmt
- **Block dangerous bash** — destructive patterns, force-push to main, pipe-to-shell (with quote/comment-aware matching)
- **Inject context on session start** — branch, commits, open PRs, and names the session after the branch (`sessionTitle`, v2.1.152+)
- **Notify when an agent needs you** — background agents and permission prompts ping the desktop via `terminalSequence` (OSC 9/777) or osascript/notify-send
- **Redact secrets from tool output** — uses v2.1.122 `updatedToolOutput` to scrub keys/JWTs/PATs before the model sees them
- **PreCompact checkpoint** — saves session state before compaction drops context (v2.1.105+)
- **Session cost on stop** — total cost plus per-tool `duration_ms` breakdown (v2.1.121+), with the model and context window size (v2.1.345+)

### Parallel and background agents

- [`docs/agent-view.md`](docs/agent-view.md) — `claude agents`, `claude --bg`, `/bg`, `/fork` vs `/subtask`, worktree isolation, cleanup
- `scripts/agents-status.sh` — `claude agents --json` as a table, a tmux status line (`--short`) or a blocked list (`--blocked`)
- `worktree.baseRef: "head"` — new worktrees keep your unpushed commits
- [`docs/cross-session-messaging.md`](docs/cross-session-messaging.md) — sessions messaging each other, and why relayed messages carry no authority
- `/fix-until-green` — sets up a `/goal` that keeps Claude fixing until the test suite passes

### CI/CD

- `.github/workflows/claude.yml` — `@claude` mentions in issues/PRs
- `.github/workflows/claude-review.yml` — automatic review on new PRs
- `.github/workflows/plugin-validate.yml` — `claude plugin validate` on every PR (no API key needed)
- `.github/workflows/showcase-publish.yml` — render a showcase film and upload it to R2 (push to `main` or `workflow_dispatch`)
- `.gitlab-ci.yml` — GitLab equivalent
- `scripts/ci-review.sh` — headless-mode example

### Agent SDK

`sdk/` has TypeScript and Python starters including a custom-tool example.

### DevContainer

- Node 20 + Python 3.12 + Docker-in-Docker
- Egress firewall (`init-firewall.sh`) restricting outbound network to an
  allowlist (Anthropic API, GitHub, npm, PyPI)
- `~/.claude` mounted so global settings and auto-memory persist

## Directory layout

```
.claude-plugin/      plugin.json + marketplace.json
.claude/             commands, agents, skills, output-styles, statusline, settings
.devcontainer/       container + firewall
.github/workflows/   Claude Code CI
.mcp.json            filesystem, memory, git, fetch
docs/                best-practices, permission-modes, hooks-cookbook, agent-view, cross-session-messaging, plugins, agent-sdk, integrations
scripts/             hook scripts + agents-status + log analyzer + CI review
sdk/                 TypeScript + Python SDK starters
showcase/            Feature Showcase Pipeline: spec.yaml → real recording → Remotion film + docs page
CLAUDE.md            persistent system prompt
REVIEW.md            review rules for the built-in /code-review (not part of the plugin install)
```

## Documentation

- [Best practices](docs/best-practices.md)
- [Permission modes](docs/permission-modes.md)
- [Hooks cookbook](docs/hooks-cookbook.md)
- [Agent view and background sessions](docs/agent-view.md)
- [Cross-session messaging](docs/cross-session-messaging.md)
- [Plugins](docs/plugins.md)
- [Agent SDK](docs/agent-sdk.md)
- [Integrations](docs/integrations.md)
- [The `.claude/` directory](docs/claude-directory.md)

## Customization

### Add a slash command

Create `.claude/commands/my-command.md`:

```markdown
---
description: What this command does
argument-hint: [arg1]
allowed-tools: Bash(git:*), Read
---

Your prompt here. $ARGUMENTS becomes the user's input.
```

### Add a subagent

Create `.claude/agents/my-agent.md`:

```markdown
---
name: my-agent
description: When this agent should be used.
tools: Read, Grep, Glob, Bash
model: sonnet
---

System prompt for the agent...
```

### Add a skill

Create `.claude/skills/my-skill/SKILL.md`:

```markdown
---
name: my-skill
description: Triggers on X, Y, Z contexts.
allowed-tools: Read, Grep
---

Instructions for the skill...
```

## Security notes

- `logs/` is gitignored — hook logs may contain sensitive prompts/outputs.
- `.claude/settings.local.json` is gitignored — put personal API keys there.
- Permission rules deny `Read(.env)`, `Read(./secrets/**)`, `Bash(rm -rf:*)`, `Bash(sudo:*)`, and pipe-to-shell patterns by default.
- `Read` rules don't cover MCP tools, so matching [parameter rules](docs/permission-modes.md#deny-rules-for-mcp-tools) keep the `filesystem` MCP server away from `.env*` and `secrets/` too. They need Claude Code v2.1.352 or later; older versions ignore them.
- Optional: [block writes outside the project](docs/permission-modes.md#block-writes-outside-the-project-opt-in) for Claude's file tools (v2.1.314 or later). It's off by default because it limits background agents. Plugin installs don't include the setting or its example, so add it to your own settings.
- The PreToolUse hook `block-dangerous-bash.sh` provides a second layer. It fails closed on Claude Code v2.1.295 or later: if the guard crashes, times out or is missing, the command is blocked. It needs `jq`. See [how to recover](docs/hooks-cookbook.md#fail-closed-or-fail-open) if it ever blocks everything.
- The devcontainer firewall restricts egress to a fixed allowlist.

## Learn more

- [Claude Code overview](https://code.claude.com/docs/en/overview)
- [Commands](https://code.claude.com/docs/en/commands)
- [Hooks](https://code.claude.com/docs/en/hooks)
- [Skills](https://code.claude.com/docs/en/skills)
- [Subagents](https://code.claude.com/docs/en/sub-agents)
- [Plugins](https://code.claude.com/docs/en/plugins)
- [Settings](https://code.claude.com/docs/en/settings)
- [MCP](https://code.claude.com/docs/en/mcp)
- [Agent SDK](https://code.claude.com/docs/en/agent-sdk/overview)
- [GitHub Actions](https://code.claude.com/docs/en/github-actions)
- [DevContainers](https://code.claude.com/docs/en/devcontainer)

## Contributing

Fork, customize, share. If you add a broadly useful command / skill /
agent, PRs are welcome.

## License

MIT — see [LICENSE](LICENSE).
