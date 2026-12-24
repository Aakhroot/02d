#!/usr/bin/env bash
set -euo pipefail

# Multi-agent collaboration and quality-gates setup script.
# Idempotent: creates missing files without overwriting existing custom files
# unless --force is passed.

TARGET_DIR=""
FORCE=false
GIT_HOOK="lefthook" # lefthook | husky

usage() {
  cat <<EOF
Usage: $(basename "$0") [TARGET_DIR] [OPTIONS]

Sets up a repository for multi-agent collaboration (Claude Code, Gemini CLI,
Codex), token efficiency, and quality gates.

Options:
  --hook TOOL    Pre-commit hook tool: lefthook | husky (default: lefthook)
  --force        Overwrite existing generated files
  -h, --help     Show this help message

Examples:
  ./$(basename "$0") .
  ./$(basename "$0") ../my-app --hook husky
  ./$(basename "$0") ../my-app --force
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --hook)
      GIT_HOOK="${2:?--hook requires a value}"
      shift 2
      ;;
    --force)
      FORCE=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
    *)
      if [[ -z "$TARGET_DIR" ]]; then
        TARGET_DIR="$1"
      else
        echo "Unexpected positional argument: $1" >&2
        usage >&2
        exit 1
      fi
      shift
      ;;
  esac
done

TARGET_DIR="${TARGET_DIR:-.}"

case "$GIT_HOOK" in
  lefthook|husky) ;;
  *) echo "Invalid --hook value: $GIT_HOOK (expected lefthook or husky)" >&2; exit 1 ;;
esac

mkdir -p "$TARGET_DIR"
TARGET_DIR="$(cd "$TARGET_DIR" && pwd)"

echo "Setting up multi-agent config in: $TARGET_DIR"
echo "  hook=$GIT_HOOK  force=$FORCE"

CREATED=()
SKIPPED=()

write_file() {
  local rel_path="$1"
  local abs_path="$TARGET_DIR/$rel_path"
  mkdir -p "$(dirname "$abs_path")"

  if [[ -e "$abs_path" && "$FORCE" == "false" ]]; then
    SKIPPED+=("$rel_path")
    cat > /dev/null
    return 0
  fi

  cat > "$abs_path"
  CREATED+=("$rel_path")
}

# 1. Single source of truth for agent rules
write_file "AGENTS.md" <<'EOF'
# AGENTS.md

Single source of truth for all coding agents (Claude Code, Gemini CLI, Codex) working in this repository. Keep this file under ~150 lines.

## Deeper Docs (read only when needed)
- [docs/TASKS.md](docs/TASKS.md) — Active work, owners, next steps, and multi-session plans.
- [docs/DECISIONS.md](docs/DECISIONS.md) — Short log of architectural/tooling decisions. Do not undo them without discussion.

## Working Together Without Collisions
- One task per branch. Prefix with agent and task, e.g. `claude/add-login`, `gemini/fix-lint`, `codex/api-health`.
- Use `git worktree` so two agents never edit the same working directory at once.
- Pull and rebase (`git pull --rebase`) before starting work. Make small commits with clear messages.
- Never force push to `main`. All changes to `main` go through pull requests.
- Update `docs/TASKS.md` when you start and finish a task.
- Record non-trivial decisions in `docs/DECISIONS.md` (1–2 lines each).

## Token Efficiency
- Read the minimum: search with `grep`/file tree first, then open only relevant files and line ranges.
- Never paste large files or logs into chat; summarize them.
- Keep command output small (`--quiet`, `--reporter=dot`, `| tail -n 30`).
- Plan briefly before big changes; save large task plans in `docs/TASKS.md` so a fresh session can resume.
- Start a fresh session between unrelated tasks.
- Use faster/cheaper models for simple edits and stronger models for design and hard bugs.
- Prefer repo scripts (`pnpm lint`, `pnpm typecheck`, `pnpm test`) over improvising commands.
- Do not reformat or touch files unrelated to your task.

## Quality Gates
Before finishing any task, run:
```bash
pnpm lint
pnpm typecheck
pnpm test
```
Pre-commit hooks run lint and typecheck. GitHub Actions runs the same checks on every pull request.
EOF

# Thin pointer files for agent-specific filenames
write_file "CLAUDE.md" <<'EOF'
Read [AGENTS.md](AGENTS.md).
EOF

write_file "GEMINI.md" <<'EOF'
Read [AGENTS.md](AGENTS.md).
EOF

# 2. Coordination docs
write_file "docs/TASKS.md" <<'EOF'
# TASKS.md

Track active work so multiple agents do not collide. Update this file when starting and finishing a task.

## In Progress
| Task | Owner (Agent) | Branch | Notes / Plan |
| --- | --- | --- | --- |
| _None yet_ | — | — | — |

## Next Up
- [ ] Review and customize `AGENTS.md` if needed
- [ ] Activate pre-commit hooks (`pnpm exec lefthook install` or `pnpm exec husky`)

## Done
- [x] Bootstrapped multi-agent rules, coordination docs, and quality gates
EOF

write_file "docs/DECISIONS.md" <<'EOF'
# DECISIONS.md

One or two lines per important decision so future agents do not undo it.

- **Single rules file**: `AGENTS.md` is the sole rules source; `CLAUDE.md` and `GEMINI.md` are thin pointers only.
- **Worktree isolation**: Each concurrent agent uses its own `git worktree` and branch (`<agent>/<task>`).
EOF

# 3. Quality gates: pre-commit hook
if [[ "$GIT_HOOK" == "lefthook" ]]; then
  write_file "lefthook.yml" <<'EOF'
pre-commit:
  parallel: true
  commands:
    lint:
      run: pnpm lint
    typecheck:
      run: pnpm typecheck
EOF
else
  write_file ".husky/pre-commit" <<'EOF'
pnpm lint
pnpm typecheck
EOF
  if [[ -f "$TARGET_DIR/.husky/pre-commit" ]]; then
    chmod +x "$TARGET_DIR/.husky/pre-commit"
  fi
fi

# 4. GitHub Actions CI workflow
write_file ".github/workflows/ci.yml" <<'EOF'
name: CI

on:
  pull_request:
    branches: [main]

jobs:
  checks:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: pnpm/action-setup@v4
        with:
          version: 9
      - uses: actions/setup-node@v4
        with:
          node-version: 22
          cache: pnpm
      - run: pnpm install --frozen-lockfile
      - run: pnpm lint
      - run: pnpm typecheck
      - run: pnpm test
EOF

echo ""
echo "Summary:"
echo "  Created (${#CREATED[@]}):"
for f in "${CREATED[@]}"; do
  echo "    + $f"
done
if [[ ${#SKIPPED[@]} -gt 0 ]]; then
  echo "  Skipped existing (${#SKIPPED[@]}):"
  for f in "${SKIPPED[@]}"; do
    echo "    = $f"
  done
fi

echo ""
echo "Next step: activate your pre-commit hook (e.g. 'pnpm exec lefthook install' or 'pnpm exec husky')."
