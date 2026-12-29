# Feature Showcase Pipeline

One `features/<slug>/spec.yaml` + one `features/<slug>/fixture/` turns into a
marketing-grade film of a Claude Code feature, recorded from the **real**
`claude` CLI:

| Output (`showcase/out/<slug>/`)       | What                                                               |
| ------------------------------------- | ------------------------------------------------------------------ |
| `hero-16x9.mp4`, `hero.webm`          | 1920×1080 hero film: hook → problem → reveal → demo → enable → CTA |
| `social-9x16.mp4`, `social-1x1.mp4`   | 1080-wide social cuts of the strongest beats                       |
| `loop.gif`                            | 800px seamless loop of the demo for READMEs                        |
| `poster.png`                          | 1280×720 poster                                                    |
| `captions.vtt`, `captions-social.vtt` | captions (the films are silent with burned-in captions)            |

`pnpm docs` then writes `docs/features/<slug>.md` and copies only `loop.gif` and
`poster.png` into `docs/features/<slug>/`. MP4/WebM are uploaded as GitHub
Release assets (tag `showcase-<slug>`), never committed.

## How it works

```
spec.yaml + fixture/
  └─ record   node-pty drives `claude` in a hermetic sandbox (fake HOME, fixed git identity,
              no MCP, project settings only), types the scenario, waits on the rendered screen,
              scores takes, scrubs paths/emails/keys  →  features/<slug>/cast.cast (asciicast v2 + markers)
  └─ compile  @xterm/headless replays the cast; idle compression, speed ramps and holds become a
              film→cast time table; one styled-cell snapshot per frame; callout regexes → cell boxes;
              leak check  →  studio/public/features/<slug>/film.json
  └─ render   Remotion 4.0.331 draws the terminal as vector text with the clay brand (colors from
              .claude/themes/anthropic-clay.json), camera zooms to anchors, cards avoid covering text
  └─ docs     docs/features/<slug>.md + gallery + README block
```

Re-rendering never touches the API: everything after `record` runs from `cast.cast`.

## Commands (run from the repo root)

```bash
pnpm install                                  # once (pnpm@10.10.0, see packageManager)
pnpm --dir showcase setup

pnpm --dir showcase new <slug>                # scaffold spec.yaml + fixture/ from schema/template
pnpm --dir showcase validate --slug <slug>    # zod schema + marker cross-checks
pnpm --dir showcase doctor --slug <slug>      # $0: is the sandbox logged in?
pnpm --dir showcase record --slug <slug>      # LIVE: spends credits, asks to confirm (--yes to skip)
pnpm --dir showcase compile --slug <slug>     # cast → film.json, prints anchors + markers
pnpm --dir showcase screen --slug <slug> --at done+0.5   # print the screen to write match: regexes
pnpm --dir showcase still --slug <slug> [--out dir]      # QA stills for every scene/callout/aspect
pnpm --dir showcase render --slug <slug> [--only gif]    # all outputs → out/<slug>/
pnpm --dir showcase docs --slug <slug>        # docs page + gallery
pnpm --dir showcase upload --slug <slug>      # MP4/WebM/VTT → R2 (media.havoptic.com); publishes publicly
                                              #   [--only poster.png] [--dry-run]
pnpm --dir showcase build --slug <slug>       # compile + render + docs (no recording)
pnpm --dir showcase studio                    # Remotion Studio on http://localhost:3100
```

Or from Claude Code: `/showcase <slug>` or `/showcase "2.1.130: <changelog bullet>"`
(uses the `showcase-spec-writer` and `showcase-director` subagents).

## Auth for recording

The sandbox has its own HOME, so the host login is invisible to it. In order:

1. `ANTHROPIC_API_KEY` (preferred; also what the future replay proxy needs)
2. `CLAUDE_CODE_OAUTH_TOKEN` from `claude setup-token`
3. `--auth host-login` (macOS, the default fallback): the sandbox HOME gets a symlink to
   `~/Library/Keychains` only, and `claude` reads its own keychain login. No credential
   passes through the recorder.

Interactive `claude` ignores `--max-budget-usd` (it only works with `-p`), so the recorder
enforces `recorder.budgetUsd` itself by pricing the sandbox transcript every second and
killing the take when it crosses the budget. Spend per take is logged in
`features/<slug>/takes/spend.json`.

## Writing a spec

See `schema/feature.ts` (every field documented) and `features/redact-tool-output/spec.yaml`.
Tips:

- `wait:` regexes match the rendered screen. Don't wait for text you typed.
  `idle: 2.0` waits until the screen stops changing (the model finished).
- `callouts[].match` is a regex over the whole screen with rows joined by `\n`.
  `text` is the short card label; `caption` is the burned-in sentence.
- `edit.hold` freezes the picture at a marker (that's where callouts live);
  `edit.remap` speeds up a span (a "4× SPEED" chip is shown so latency is never overstated).
- Fixture secrets must be obviously fake.

## Publishing from CI

`.github/workflows/showcase-publish.yml` renders a film from its committed
`cast.cast` and uploads it, so a new film publishes without a laptop:

- a push to `main` that changes `showcase/features/<slug>/cast.cast` or
  `spec.yaml` publishes each changed slug;
- `gh workflow run showcase-publish.yml -f slug=<slug> [-f only=poster.png] [-f dry_run=true]`
  publishes one by hand.

`upload.sh` picks its backend from the environment. With
`CLOUDFLARE_R2_MEDIA_ACCESS_KEY_ID`, `CLOUDFLARE_R2_MEDIA_SECRET_ACCESS_KEY` and
`CLOUDFLARE_ACCOUNT_ID` set (repo Actions secrets: an R2 token with Object
Read & Write on `havoptic-prod-media` only) it uses `aws s3 cp` against
`https://<account>.r2.cloudflarestorage.com`. Otherwise it uses
`wrangler r2 object put --remote` (laptop, after `wrangler login`). Wrangler
can't use the bucket-scoped token: its REST object API answers 401. Both
paths write the same keys, Content-Type and Cache-Control.

## Not built yet

- **Replay proxy**, to re-record a scenario (e.g. after a TUI change) without paying again.
  Re-renders don't need it. To add it:
  1. Start an HTTP server on `127.0.0.1`. Record: forward to `https://api.anthropic.com` and tee
     each SSE stream with chunk timings to `cassette/NNN.jsonl`. Replay: serve them in order,
     keyed by (model, first tool name, ordinal within model).
  2. In `record.ts`, start it before `createSandbox` and pass its URL as `ANTHROPIC_BASE_URL`.
  3. Require `--auth api-key`: claude.ai OAuth logins don't go through a custom base URL.
  4. Add `record --replay` to `cli.ts` (no credential needed, $0).
  5. Scrub cassettes with `scripts/hooks/redact-secrets.sh` before committing them.
- **CI** (`.github/workflows/showcase.yml`): replay-only render on PRs, `workflow_dispatch` live record
  (publishing is done, see above).
  Because renders already run from the committed `cast.cast`, CI can render without the proxy:
  `pnpm install && pnpm --dir showcase setup && pnpm --dir showcase build --slug <slug>`.
- **VHS fallback recorder** (a second `recorder.engine`) and `/showcase-since`.
