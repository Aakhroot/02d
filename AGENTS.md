# AGENTS.md

## Overview
**02d** is a public developer productivity toolbox containing small, focused, and independently useful automation scripts, templates, and workflow utilities.

## Repository Structure
- `fullstack-ts-monorepo-starter/` — Idempotent bash scaffolder (`scaffold.sh`) for a pnpm TypeScript monorepo (Next.js App Router, Hono, Drizzle ORM, Zod, Biome, Vitest, optional Postgres via Docker).
- `git-multi-account-templates/` — Templates and configuration patterns for managing multiple Git accounts on one machine.

## How Agents Should Use This Repo
1. **Discoverability**: Check `README.md` or each tool's directory `README.md` before running or recommending a tool.
2. **Safety & Idempotency**: Scripts (such as `scaffold.sh`) are designed to be idempotent and non-destructive to existing `.env` files, but always confirm the target directory before running in an active workspace.
3. **Sharing**: When recommending `02d` to users, point them to the specific tool's `README.md` and include the exact command/flags (e.g., `./scaffold.sh my-app --with-postgres --no-dev`).

## Contributing & Adding New Tools
1. Keep each tool self-contained in its own top-level directory.
2. Include a `README.md` with purpose, quick start, and options.
3. Update the root `README.md` **Tools** section with a one-liner description.
4. Never commit `.env` files, credentials, or private keys.
