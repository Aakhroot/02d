#!/usr/bin/env bash
set -euo pipefail

# Idempotent pnpm monorepo scaffolder
# Usage: ./scaffold.sh [repo-name] [--no-dev] [--with-postgres]

export PATH="$HOME/.local/bin:$PATH"

NO_DEV=false
WITH_POSTGRES=false
REPO_NAME="${REPO_NAME:-}"

for arg in "$@"; do
  case "$arg" in
    --no-dev) NO_DEV=true ;;
    --with-postgres) WITH_POSTGRES=true ;;
    -*)
      echo "Unknown option: $arg" >&2
      exit 1
      ;;
    *)
      if [ -z "$REPO_NAME" ]; then
        REPO_NAME="$arg"
      fi
      ;;
  esac
done

# Check prerequisites
if ! command -v node >/dev/null 2>&1; then
  echo "Error: node is required but not installed." >&2
  exit 1
fi
if ! command -v pnpm >/dev/null 2>&1; then
  echo "Error: pnpm is required. Install it via: npm install -g pnpm (or corepack enable)" >&2
  exit 1
fi

if [ -z "$REPO_NAME" ]; then
  if [ -t 0 ]; then
    read -rp "Enter repository name (e.g. my-app): " REPO_NAME
  fi
fi

if [ -z "$REPO_NAME" ]; then
  REPO_NAME="$(basename "$(pwd)")"
elif [ "$(basename "$(pwd)")" != "$REPO_NAME" ]; then
  mkdir -p "$REPO_NAME"
  cd "$REPO_NAME"
fi

# Sanitize package name (lowercase, alphanumeric and hyphens)
PKG_NAME="$(echo "$REPO_NAME" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9-]+/-/g; s/^-+|-+$//g')"
if [ -z "$PKG_NAME" ]; then
  PKG_NAME="monorepo-app"
fi

DB_NAME="$(echo "$PKG_NAME" | tr '-' '_')"

echo "Scaffolding monorepo '$PKG_NAME' in $(pwd)..."

# 1. Directory structure
mkdir -p apps/web/src/app
mkdir -p apps/api/src/db
mkdir -p apps/mobile
mkdir -p packages/shared/src

# 2. .gitignore
cat <<'EOF' > .gitignore
# Dependencies
node_modules/
.pnpm-store/

# Build outputs
dist/
build/
out/
.next/
.expo/
.turbo/

# Environment & secrets
.env
.env.local
.env.*.local
*.pem
*.key
*.p12
*.crt
secrets/

# Logs & caches
*.log
npm-debug.log*
pnpm-debug.log*
.eslintcache
.biome-cache/

# Test coverage
coverage/

# OS & Editor
.DS_Store
Thumbs.db
.vscode/*
!.vscode/extensions.json
.idea/
EOF

# 3. .env.example
cat <<EOF > .env.example
# Database (Local Postgres)
DATABASE_URL=postgresql://postgres:postgres@localhost:5432/${DB_NAME}

# API
PORT=3001
NODE_ENV=development

# Web
NEXT_PUBLIC_API_URL=http://localhost:3001
EOF

if [ ! -f .env ]; then
  cp .env.example .env
fi

# 4. pnpm-workspace.yaml
cat <<'EOF' > pnpm-workspace.yaml
packages:
  - "apps/*"
  - "packages/*"
EOF

# 5. Root package.json
cat <<EOF > package.json
{
  "name": "${PKG_NAME}",
  "private": true,
  "type": "module",
  "packageManager": "pnpm@10.0.0",
  "scripts": {
    "dev": "pnpm --parallel --filter @repo/api --filter @repo/web dev",
    "build": "pnpm -r build",
    "test": "pnpm -r test",
    "lint": "biome check apps packages",
    "format": "biome format --write apps packages",
    "typecheck": "pnpm -r typecheck"
  },
  "devDependencies": {
    "@biomejs/biome": "^1.9.4",
    "typescript": "^5.7.2"
  }
}
EOF

# 6. tsconfig.base.json
cat <<'EOF' > tsconfig.base.json
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "ESNext",
    "moduleResolution": "Bundler",
    "lib": ["ES2022"],
    "strict": true,
    "noUncheckedIndexedAccess": true,
    "esModuleInterop": true,
    "skipLibCheck": true,
    "forceConsistentCasingInFileNames": true,
    "resolveJsonModule": true,
    "isolatedModules": true,
    "declaration": true,
    "declarationMap": true,
    "sourceMap": true
  }
}
EOF

# 7. biome.json
cat <<'EOF' > biome.json
{
  "$schema": "https://biomejs.dev/schemas/1.9.4/schema.json",
  "vcs": {
    "enabled": true,
    "clientKind": "git",
    "useIgnoreFile": true
  },
  "files": {
    "ignoreUnknown": false,
    "ignore": ["node_modules", ".next", "dist", "build", "coverage"]
  },
  "formatter": {
    "enabled": true,
    "indentStyle": "space",
    "indentWidth": 2
  },
  "organizeImports": {
    "enabled": true
  },
  "linter": {
    "enabled": true,
    "rules": {
      "recommended": true
    }
  },
  "javascript": {
    "formatter": {
      "quoteStyle": "double"
    }
  }
}
EOF

# 8. packages/shared
cat <<'EOF' > packages/shared/package.json
{
  "name": "@repo/shared",
  "version": "0.0.1",
  "private": true,
  "type": "module",
  "exports": {
    ".": {
      "types": "./src/index.ts",
      "default": "./src/index.ts"
    }
  },
  "scripts": {
    "build": "tsc --noEmit",
    "typecheck": "tsc --noEmit",
    "test": "vitest run --passWithNoTests"
  },
  "dependencies": {
    "zod": "^3.24.1"
  },
  "devDependencies": {
    "typescript": "^5.7.2",
    "vitest": "^2.1.8"
  }
}
EOF

cat <<'EOF' > packages/shared/tsconfig.json
{
  "extends": "../../tsconfig.base.json",
  "compilerOptions": {
    "noEmit": true
  },
  "include": ["src/**/*.ts"]
}
EOF

cat <<'EOF' > packages/shared/src/index.ts
import { z } from "zod";

export const HealthResponseSchema = z.object({
  status: z.literal("ok"),
  timestamp: z.string().datetime(),
  service: z.string(),
});

export type HealthResponse = z.infer<typeof HealthResponseSchema>;
EOF

# 9. apps/api
cat <<'EOF' > apps/api/package.json
{
  "name": "@repo/api",
  "version": "0.0.1",
  "private": true,
  "type": "module",
  "exports": {
    ".": {
      "types": "./src/app.ts",
      "default": "./dist/index.js"
    }
  },
  "scripts": {
    "dev": "tsx watch src/index.ts",
    "build": "tsc",
    "start": "node dist/index.js",
    "typecheck": "tsc --noEmit",
    "test": "vitest run --passWithNoTests",
    "db:generate": "drizzle-kit generate",
    "db:migrate": "drizzle-kit migrate",
    "db:studio": "drizzle-kit studio"
  },
  "dependencies": {
    "@hono/node-server": "^1.13.7",
    "@repo/shared": "workspace:*",
    "drizzle-orm": "^0.38.3",
    "hono": "^4.6.14",
    "postgres": "^3.4.5"
  },
  "devDependencies": {
    "@types/node": "^22.10.2",
    "drizzle-kit": "^0.30.1",
    "tsx": "^4.19.2",
    "typescript": "^5.7.2",
    "vitest": "^2.1.8"
  }
}
EOF

cat <<'EOF' > apps/api/tsconfig.json
{
  "extends": "../../tsconfig.base.json",
  "compilerOptions": {
    "outDir": "./dist",
    "rootDir": "./src",
    "types": ["node"]
  },
  "include": ["src/**/*.ts"]
}
EOF

cat <<'EOF' > apps/api/drizzle.config.ts
import { defineConfig } from "drizzle-kit";

export default defineConfig({
  schema: "./src/db/schema.ts",
  out: "./drizzle",
  dialect: "postgresql",
  dbCredentials: {
    url: process.env.DATABASE_URL ?? "postgresql://postgres:postgres@localhost:5432/app",
  },
});
EOF

cat <<'EOF' > apps/api/src/db/schema.ts
import { pgTable, serial, text, timestamp } from "drizzle-orm/pg-core";

export const healthLogs = pgTable("health_logs", {
  id: serial("id").primaryKey(),
  status: text("status").notNull(),
  checkedAt: timestamp("checked_at").defaultNow().notNull(),
});
EOF

cat <<'EOF' > apps/api/src/db/index.ts
import { drizzle } from "drizzle-orm/postgres-js";
import postgres from "postgres";
import * as schema from "./schema.js";

const connectionString =
  process.env.DATABASE_URL ?? "postgresql://postgres:postgres@localhost:5432/app";

const client = postgres(connectionString);
export const db = drizzle(client, { schema });
EOF

cat <<'EOF' > apps/api/src/app.ts
import { HealthResponseSchema } from "@repo/shared";
import { Hono } from "hono";
import { cors } from "hono/cors";

const app = new Hono();

app.use(
  "*",
  cors({
    origin: process.env.CORS_ORIGIN ?? "http://localhost:3000",
  }),
);

const routes = app.get("/health", (c) => {
  const payload = HealthResponseSchema.parse({
    status: "ok",
    timestamp: new Date().toISOString(),
    service: "api",
  });
  return c.json(payload);
});

export type AppType = typeof routes;
export { app };
EOF

cat <<'EOF' > apps/api/src/index.ts
import { serve } from "@hono/node-server";
import { app } from "./app.js";

const port = Number(process.env.PORT ?? 3001);

serve(
  {
    fetch: app.fetch,
    port,
  },
  (info) => {
    console.log(`API listening on http://localhost:${info.port}`);
  },
);
EOF

cat <<'EOF' > apps/api/src/app.test.ts
import { HealthResponseSchema } from "@repo/shared";
import { describe, expect, it } from "vitest";
import { app } from "./app.js";

describe("GET /health", () => {
  it("returns 200 and a valid HealthResponse payload", async () => {
    const res = await app.request("/health");
    expect(res.status).toBe(200);

    const json = await res.json();
    const parsed = HealthResponseSchema.safeParse(json);
    expect(parsed.success).toBe(true);
    if (parsed.success) {
      expect(parsed.data.status).toBe("ok");
      expect(parsed.data.service).toBe("api");
    }
  });
});
EOF

# 10. apps/web (Next.js App Router)
cat <<'EOF' > apps/web/package.json
{
  "name": "@repo/web",
  "version": "0.0.1",
  "private": true,
  "type": "module",
  "scripts": {
    "dev": "next dev --port 3000",
    "build": "next build",
    "start": "next start --port 3000",
    "typecheck": "tsc --noEmit",
    "test": "vitest run --passWithNoTests"
  },
  "dependencies": {
    "@repo/api": "workspace:*",
    "@repo/shared": "workspace:*",
    "hono": "^4.6.14",
    "next": "^15.1.3",
    "react": "^19.0.0",
    "react-dom": "^19.0.0"
  },
  "devDependencies": {
    "@types/node": "^22.10.2",
    "@types/react": "^19.0.2",
    "@types/react-dom": "^19.0.2",
    "typescript": "^5.7.2",
    "vitest": "^2.1.8"
  }
}
EOF

cat <<'EOF' > apps/web/next.config.ts
import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  transpilePackages: ["@repo/shared"],
};

export default nextConfig;
EOF

cat <<'EOF' > apps/web/tsconfig.json
{
  "extends": "../../tsconfig.base.json",
  "compilerOptions": {
    "lib": ["dom", "dom.iterable", "esnext"],
    "allowJs": true,
    "noEmit": true,
    "jsx": "preserve",
    "incremental": true,
    "plugins": [
      {
        "name": "next"
      }
    ],
    "paths": {
      "@/*": ["./src/*"]
    }
  },
  "include": ["next-env.d.ts", "**/*.ts", "**/*.tsx", ".next/types/**/*.ts"],
  "exclude": ["node_modules"]
}
EOF

cat <<'EOF' > apps/web/src/app/layout.tsx
import type { Metadata } from "next";
import type { ReactNode } from "react";

export const metadata: Metadata = {
  title: "Monorepo Web",
  description: "Next.js App Router frontend",
};

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="en">
      <body>{children}</body>
    </html>
  );
}
EOF

cat <<'EOF' > apps/web/src/app/page.tsx
import type { AppType } from "@repo/api";
import { HealthResponseSchema } from "@repo/shared";
import { hc } from "hono/client";

async function getApiHealth() {
  const apiUrl = process.env.NEXT_PUBLIC_API_URL ?? "http://localhost:3001";
  const client = hc<AppType>(apiUrl);
  try {
    const res = await client.health.$get(undefined, {
      init: { cache: "no-store" },
    });
    if (!res.ok) {
      return { ok: false as const, error: `HTTP ${res.status}` };
    }
    const data = HealthResponseSchema.parse(await res.json());
    return { ok: true as const, data };
  } catch (err) {
    return {
      ok: false as const,
      error: err instanceof Error ? err.message : "Failed to reach API",
    };
  }
}

export default async function HomePage() {
  const health = await getApiHealth();

  return (
    <main style={{ fontFamily: "system-ui, sans-serif", padding: "2rem" }}>
      <h1>Monorepo Web</h1>
      <section style={{ marginTop: "1.5rem" }}>
        <h2>API Health</h2>
        {health.ok ? (
          <pre>{JSON.stringify(health.data, null, 2)}</pre>
        ) : (
          <p>API unreachable: {health.error}</p>
        )}
      </section>
    </main>
  );
}
EOF

# 11. apps/mobile placeholder
cat <<'EOF' > apps/mobile/README.md
# Mobile App

Reserved for future native / Expo app.
Will import shared schemas from `@repo/shared` and typed Hono client (`AppType`) from `@repo/api`.
EOF

# 12. AGENTS.md
cat <<'EOF' > AGENTS.md
# AGENTS.md

## Stack
- **Language**: TypeScript everywhere, strict mode, ESM.
- **Web**: Next.js (App Router) in `apps/web`.
- **API**: Hono on Node.js in `apps/api`. Exports `AppType` for typed Hono clients (`hc<AppType>`).
- **Shared**: `packages/shared` (`@repo/shared`) with Zod schemas and inferred TypeScript types.
- **Database**: Postgres with Drizzle ORM and `drizzle-kit` migrations (`apps/api/src/db`).
- **Tooling**: pnpm workspaces, Biome for lint/format, Vitest for tests.

## Folder Map
- `apps/web` — Next.js App Router frontend (presentation & routing only).
- `apps/api` — Hono backend (all business logic, DB access, and API routes).
- `apps/mobile` — Reserved for future native/Expo app.
- `packages/shared` — Shared Zod schemas and inferred TypeScript types.

## Root Commands
- `pnpm dev` — Run `apps/web` and `apps/api` together.
- `pnpm build` — Build all workspace packages.
- `pnpm test` — Run Vitest across all workspace packages.
- `pnpm lint` — Run Biome lint and format checks.
- `pnpm typecheck` — Run TypeScript typechecking across all packages.

## Rules
1. Business logic goes in the API (`apps/api`) only, never inside Next.js.
2. Shared types and validation go in `packages/shared`.
3. Run `pnpm lint`, `pnpm typecheck`, and `pnpm test` before finishing any task.
4. Keep changes small and commit often.
EOF

# 13. Optional local Postgres via Docker Compose
if [ "$WITH_POSTGRES" = false ] && [ -t 0 ]; then
  read -rp "Include docker-compose.yml for local Postgres? [y/N]: " pg_choice
  if [[ "$pg_choice" =~ ^[Yy]$ ]]; then
    WITH_POSTGRES=true
  fi
fi

if [ "$WITH_POSTGRES" = true ]; then
  cat <<EOF > docker-compose.yml
services:
  postgres:
    image: postgres:16-alpine
    restart: unless-stopped
    environment:
      POSTGRES_USER: postgres
      POSTGRES_PASSWORD: postgres
      POSTGRES_DB: ${DB_NAME}
    ports:
      - "5432:5432"
    volumes:
      - postgres_data:/var/lib/postgresql/data

volumes:
  postgres_data:
EOF

  if ! command -v docker >/dev/null 2>&1; then
    echo "Docker not found. Installing Docker..."
    if command -v curl >/dev/null 2>&1 && [ "$(uname -s)" = "Linux" ]; then
      curl -fsSL https://get.docker.com | sh
    elif command -v brew >/dev/null 2>&1 && [ "$(uname -s)" = "Darwin" ]; then
      brew install --cask docker
    else
      echo "Error: Could not auto-install Docker. Please install Docker manually and re-run." >&2
      exit 1
    fi
  fi

  echo "Starting Postgres via Docker Compose..."
  if docker compose version >/dev/null 2>&1; then
    docker compose up -d
  elif command -v docker-compose >/dev/null 2>&1; then
    docker-compose up -d
  else
    echo "Error: Docker Compose not available. Please install Docker Compose and run 'docker compose up -d'." >&2
    exit 1
  fi
fi

# 14. GitHub Actions CI
mkdir -p .github/workflows
cat <<'EOF' > .github/workflows/ci.yml
name: CI

on:
  push:
    branches: [main]
  pull_request:

jobs:
  check:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: pnpm/action-setup@v4
        with:
          version: 10
      - uses: actions/setup-node@v4
        with:
          node-version: 22
          cache: pnpm
      - run: pnpm install --frozen-lockfile
      - run: pnpm lint
      - run: pnpm typecheck
      - run: pnpm test
EOF

# 15. Initialize Git if needed
if [ ! -d .git ] && command -v git >/dev/null 2>&1; then
  git init -q
fi

echo ""
echo "=== Scaffold Checklist for '${PKG_NAME}' ==="
echo "  [x] Root configs (package.json, pnpm-workspace.yaml, tsconfig.base.json, biome.json, .gitignore, .env.example)"
echo "  [x] AGENTS.md"
echo "  [x] packages/shared (Zod schemas & inferred TypeScript types)"
echo "  [x] apps/api (Hono + Drizzle ORM + Vitest health test)"
echo "  [x] apps/web (Next.js App Router + typed Hono client)"
echo "  [x] apps/mobile (placeholder for native/Expo)"
echo "  [x] .github/workflows/ci.yml"
if [ "$WITH_POSTGRES" = true ]; then
  echo "  [x] docker-compose.yml (Postgres started)"
else
  echo "  [ ] docker-compose.yml (skipped; pass --with-postgres to enable)"
fi
echo "============================================"
echo ""

echo "Installing dependencies..."
pnpm install

if [ "$NO_DEV" = false ]; then
  echo "Starting dev servers..."
  pnpm dev
else
  echo "Skipping dev server (--no-dev). Run 'pnpm dev' when ready."
fi
