# Fullstack TypeScript Monorepo Starter

An idempotent bash script (`scaffold.sh`) that scaffolds a production-ready **pnpm** monorepo with **Next.js (App Router)**, **Hono**, **Drizzle ORM**, **Zod**, **Biome**, and **Vitest**.

## Purpose

Starting a fullstack TypeScript monorepo from scratch requires wiring up workspaces, strict ESM `tsconfig` inheritance, shared validation schemas, end-to-end typed API clients, linting, testing, CI, and optional local Postgres. `scaffold.sh` automates all of that in one command so you can start building immediately.

## Tech Stack

```mermaid
flowchart LR
  Web["apps/web<br/>Next.js (App Router)"] -- "hc&lt;AppType&gt;" --> API["apps/api<br/>Hono + Vitest"]
  API --> DB[("Postgres<br/>Drizzle ORM")]
  Shared["packages/shared<br/>Zod Schemas &amp; Types"] -.-> Web
  Shared -.-> API
```

## Why It Is Helpful

- **Idempotent**: Safe to re-run without overwriting your `.env`.
- **End-to-End Type Safety**: `packages/shared` holds Zod schemas and inferred types; `apps/api` exports `AppType` for `hc<AppType>` in `apps/web` (and future `apps/mobile` Expo apps).
- **Clear Boundaries**: Business logic lives in `apps/api` only; `apps/web` handles presentation and routing.
- **Ready for Teams & AI Agents**: Includes `AGENTS.md`, Biome formatting/linting, Vitest, and a GitHub Actions CI workflow.
- **Zero-Friction Local DB**: Optionally generates `docker-compose.yml`, installs Docker if missing, and starts Postgres.

## Quick Start

```bash
chmod +x scaffold.sh
./scaffold.sh my-app
```

If you omit `my-app`, the script will prompt you for a repository name (and create `./<repo-name>` automatically).

### Remote Quick Run

Run the scaffolder directly without cloning `02d`:

```bash
curl -fsSL https://raw.githubusercontent.com/Aakhroot/02d/main/fullstack-ts-monorepo-starter/scaffold.sh | bash -s -- my-app --no-dev
```

## Options

| Option | Description |
| --- | --- |
| `[repo-name]` | Name of the repository/folder to create (optional; prompts if omitted). |
| `--with-postgres` | Generates `docker-compose.yml`, installs Docker if missing, and starts Postgres. |
| `--no-dev` | Skips starting `pnpm dev` after `pnpm install` (useful for CI or scripts). |

### Examples

```bash
# Interactive mode (prompts for repo name and Postgres)
./scaffold.sh

# Non-interactive with Postgres, without starting dev servers
./scaffold.sh my-app --with-postgres --no-dev
```

## What Gets Created

```text
my-app/
├── apps/
│   ├── api/        # Hono API, Drizzle ORM, Vitest health test
│   ├── web/        # Next.js App Router + typed Hono client
│   └── mobile/     # Reserved for future native / Expo app
├── packages/
│   └── shared/     # Shared Zod schemas & inferred TypeScript types
├── .github/workflows/ci.yml
├── AGENTS.md
├── biome.json
├── package.json
├── pnpm-workspace.yaml
└── tsconfig.base.json
```

## Root Commands

- `pnpm dev` — Run `apps/web` and `apps/api` together
- `pnpm build` — Build all workspace packages
- `pnpm test` — Run Vitest across all packages
- `pnpm lint` — Run Biome lint and format checks
- `pnpm typecheck` — Run TypeScript typechecking across all packages
