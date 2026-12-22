# Contributing to 02d

Thank you for helping improve **02d**! Because this repository is a collection of small, focused developer utilities, contributions should stay simple and self-contained.

## Adding a New Tool

1. **Create a top-level directory** with a clear, lowercase, hyphenated name (e.g., `my-new-tool/`).
2. **Keep it self-contained** — minimal dependencies, no hidden coupling to other tools.
3. **Add a `README.md`** inside the tool's directory covering:
   - Purpose and why it is helpful
   - Quick start / usage example
   - Options or flags (if any)
4. **Make scripts safe & idempotent** where possible (avoid overwriting user `.env` files or secrets).
5. **Update the root `README.md`** by adding a row to the **Tools** table with the tool link, category, one-line description, and quick start command.
6. **Update `AGENTS.md`** with a one-line entry under **Repository Structure**.

## Pull Request Checklist

- [ ] Tool works standalone and has a clear `README.md`.
- [ ] Root `README.md` and `AGENTS.md` are updated.
- [ ] No `.env` files, credentials, API keys, or private keys are included.
- [ ] Keep changes small and focused on one tool or fix.
