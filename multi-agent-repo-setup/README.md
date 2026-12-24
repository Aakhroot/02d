# multi-agent-repo-setup

An idempotent bash script that sets up any repository for multi-agent cooperation (Claude Code, Gemini CLI, Codex), token efficiency, and quality gates.

## Quick Start

```bash
chmod +x ./setup.sh
./setup.sh /path/to/your-repo
```

### Remote Quick Run

```bash
curl -fsSL https://raw.githubusercontent.com/Aakhroot/02d/main/multi-agent-repo-setup/setup.sh | bash -s -- .
```

### Chain with Other `02d` Tools

Skips existing files by default (such as `AGENTS.md` and `.github/workflows/ci.yml` from `fullstack-ts-monorepo-starter`) unless `--force` is passed:

```bash
curl -fsSL https://raw.githubusercontent.com/Aakhroot/02d/main/fullstack-ts-monorepo-starter/scaffold.sh | bash -s -- my-app --with-postgres --no-dev \
  && curl -fsSL https://raw.githubusercontent.com/Aakhroot/02d/main/multi-agent-repo-setup/setup.sh | bash -s -- my-app
```

## Options

| Flag | Default | Description |
| --- | --- | --- |
| `--hook TOOL` | `lefthook` | Pre-commit hook tool: `lefthook` or `husky`. |
| `--force` | `false` | Overwrite existing generated files. |
| `-h, --help` | — | Show usage instructions. |

## What It Creates

- `AGENTS.md`, `CLAUDE.md`, `GEMINI.md`
- `docs/TASKS.md`, `docs/DECISIONS.md`
- `lefthook.yml` (or `.husky/pre-commit`)
- `.github/workflows/ci.yml`
