# Review instructions

Rules for `/code-review` only. General project context stays in `CLAUDE.md`.
Edit these to fit your repo. They apply once merged to the default branch.

## Always flag

- **Secrets:** a key, token, password or `.env` value in code, logs, test
  output or docs. Files under `showcase/features` hold fake demo secrets on
  purpose; flag those only if a value looks real.
- **Hooks that stop blocking:** a change to
  `scripts/hooks/block-dangerous-bash.sh` that lets a blocked command through,
  or that exits with anything but 2 when it means to block.
- **Weaker redaction:** a secret pattern that
  `scripts/hooks/redact-secrets.sh` used to catch and no longer does.
- **Unquoted shell variables:** an expansion that can split on spaces or
  expand a glob, above all in a path passed to `rm`, `mv` or `cp`.
- **Looser permissions:** in `.claude/settings.json`, a removed or narrowed
  `deny` rule, a broader `allow` rule, or a hook that is no longer wired up.
- **Untested or undocumented behavior:** a script or hook that behaves
  differently with no change to its `test-*.sh` file, or a command, agent,
  skill or setting that changes while `README.md` still describes the old one.

## Skip

- Formatting and import order. `scripts/hooks/format-on-save.sh` handles them.
- Lockfiles such as `pnpm-lock.yaml`.
- Generated pages and media under `docs/features`.

## Every finding

- Cite the file and line, as `file:line`.
- Say what goes wrong and when: the input or state, then the result.
- If you can't point to the line that causes it, leave it out.
