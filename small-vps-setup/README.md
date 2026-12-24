# small-vps-setup

An idempotent bash script that adds Dockerfiles, production Compose, GitHub Actions deploy workflow, and `infra/` provisioning/backup scripts for managing a small Linux VPS with standard open-source tools.

## Quick Start

```bash
chmod +x ./setup.sh
./setup.sh /path/to/your-repo --deploy caddy --domain app.example.com
```

### Remote Quick Run

```bash
curl -fsSL https://raw.githubusercontent.com/Aakhroot/02d/main/small-vps-setup/setup.sh | bash -s -- . --deploy caddy --domain app.example.com
```

### Chain with `fullstack-ts-monorepo-starter` and `multi-agent-repo-setup`

```bash
curl -fsSL https://raw.githubusercontent.com/Aakhroot/02d/main/fullstack-ts-monorepo-starter/scaffold.sh | bash -s -- my-app --with-postgres --no-dev \
  && curl -fsSL https://raw.githubusercontent.com/Aakhroot/02d/main/multi-agent-repo-setup/setup.sh | bash -s -- my-app \
  && curl -fsSL https://raw.githubusercontent.com/Aakhroot/02d/main/small-vps-setup/setup.sh | bash -s -- my-app --deploy caddy --domain app.example.com
```

## Options

| Flag | Default | Description |
| --- | --- | --- |
| `--domain DOMAIN` | `example.com` | Domain name used in `.env.example` and `infra/Caddyfile`. |
| `--deploy TOOL` | `coolify` | Deployment target: `coolify`, `dokploy`, or `caddy`. |
| `--force` | `false` | Overwrite existing generated files (never overwrites `.env`). |
| `-h, --help` | — | Show usage instructions. |

## What It Creates

- `apps/api/Dockerfile`, `apps/web/Dockerfile`, `docker-compose.prod.yml`
- `.github/workflows/deploy.yml`
- `infra/provision.sh`, `infra/backup-postgres.sh`, `infra/Caddyfile`
- `docs/VPS.md`, `.env.example`
