#!/usr/bin/env bash
set -euo pipefail

# Small Linux VPS setup script using standard open-source tools.
# Idempotent: creates missing files without overwriting existing custom files
# unless --force is passed. Never overwrites existing .env files.

TARGET_DIR=""
FORCE=false
DOMAIN="example.com"
DEPLOY_TOOL="coolify" # coolify | dokploy | caddy

usage() {
  cat <<EOF
Usage: $(basename "$0") [TARGET_DIR] [OPTIONS]

Adds Dockerfiles, docker-compose.prod.yml, GitHub Actions deploy workflow,
and infra/ provisioning/backup scripts for managing a small Linux VPS with
standard open-source tools.

Options:
  --domain DOMAIN    Domain name for production reverse proxy (default: example.com)
  --deploy TOOL      Deployment target: coolify | dokploy | caddy (default: coolify)
  --force            Overwrite existing generated files (never overwrites .env)
  -h, --help         Show this help message

Examples:
  ./$(basename "$0") .
  ./$(basename "$0") ../my-app --deploy caddy --domain app.example.com
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --domain)
      DOMAIN="${2:?--domain requires a value}"
      shift 2
      ;;
    --deploy)
      DEPLOY_TOOL="${2:?--deploy requires a value}"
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

case "$DEPLOY_TOOL" in
  coolify|dokploy|caddy) ;;
  *) echo "Invalid --deploy value: $DEPLOY_TOOL (expected coolify, dokploy, or caddy)" >&2; exit 1 ;;
esac

mkdir -p "$TARGET_DIR"
TARGET_DIR="$(cd "$TARGET_DIR" && pwd)"

echo "Setting up small VPS config in: $TARGET_DIR"
echo "  deploy=$DEPLOY_TOOL  domain=$DOMAIN  force=$FORCE"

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

# Never overwrite an existing .env
write_env_example() {
  local abs_path="$TARGET_DIR/.env.example"
  if [[ -e "$abs_path" && "$FORCE" == "false" ]]; then
    SKIPPED+=(".env.example")
    return 0
  fi
  cat > "$abs_path" <<EOF
# Application
NODE_ENV=production
APP_DOMAIN=${DOMAIN}
API_PORT=3001
WEB_PORT=3000

# Database (Postgres)
POSTGRES_DB=app
POSTGRES_USER=app
POSTGRES_PASSWORD=change-me-in-deploy-tool
DATABASE_URL=postgres://app:change-me-in-deploy-tool@postgres:5432/app

# Backups (restic or rclone to object storage)
RESTIC_REPOSITORY=s3:https://your-s3-endpoint/your-bucket
RESTIC_PASSWORD=change-me
AWS_ACCESS_KEY_ID=change-me
AWS_SECRET_ACCESS_KEY=change-me

# Deploy webhook (stored in GitHub Actions secrets, never committed)
DEPLOY_WEBHOOK_URL=https://deploy.${DOMAIN}/api/v1/deploy?uuid=change-me
EOF
  CREATED+=(".env.example")
}

write_file "docs/VPS.md" <<EOF
# Small VPS Operations

Target: one small Linux VPS (e.g., Ubuntu on Hetzner or DigitalOcean).

## Deployment
Selected tool: **${DEPLOY_TOOL}**
- **Coolify / Dokploy**: Self-hosted, open-source PaaS deploying straight from GitHub with auto-builds, SSL, and rollbacks. Trigger deploys via the webhook in GitHub Actions.
- **Docker Compose + Caddy**: Simpler alternative using \`docker-compose.prod.yml\` and \`infra/Caddyfile\` for automatic HTTPS.

## Database & Backups
- Postgres runs in a container with a persistent volume (\`postgres_data\`).
- Nightly backups run \`pg_dump\` and push to object storage via \`restic\` or \`rclone\` (see \`infra/backup-postgres.sh\`).
- **Verify a restore once** before trusting backups:
  \`\`\`bash
  restic restore latest --target /tmp/restore
  psql "\$SCRATCH_DATABASE_URL" < /tmp/restore/db.sql
  \`\`\`

## Monitoring & Logs
- **Uptime Kuma**: uptime checks and alerts (Slack/Discord/email).
- **Beszel or Netdata**: CPU, memory, and disk metrics.
- **Logs**: \`docker logs\` with JSON log rotation enabled in \`docker-compose.prod.yml\` (\`max-size: 10m\`, \`max-file: 3\`).

## Agent Access
- Agents never get \`root\`. Use a limited \`deploy\` user or scoped API token.
- Require explicit human approval before deleting volumes, dropping databases, or modifying \`ufw\`.
EOF

write_file ".github/workflows/deploy.yml" <<'EOF'
name: Deploy

on:
  push:
    branches: [main]

jobs:
  deploy:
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
      - name: Trigger deploy webhook
        env:
          DEPLOY_WEBHOOK_URL: ${{ secrets.DEPLOY_WEBHOOK_URL }}
        run: |
          if [ -z "$DEPLOY_WEBHOOK_URL" ]; then
            echo "DEPLOY_WEBHOOK_URL secret is not set; skipping webhook trigger."
            exit 0
          fi
          curl -fsS -X POST "$DEPLOY_WEBHOOK_URL"
EOF

write_file "apps/api/Dockerfile" <<'EOF'
# syntax=docker/dockerfile:1
FROM node:22-alpine AS base
RUN corepack enable

FROM base AS build
WORKDIR /app
COPY pnpm-lock.yaml pnpm-workspace.yaml package.json ./
COPY apps/api/package.json ./apps/api/
RUN pnpm install --frozen-lockfile --filter api...
COPY apps/api ./apps/api
COPY packages ./packages
RUN pnpm --filter api build

FROM base AS runner
WORKDIR /app
ENV NODE_ENV=production
COPY --from=build /app/apps/api/dist ./apps/api/dist
COPY --from=build /app/apps/api/package.json ./apps/api/
COPY --from=build /app/node_modules ./node_modules
EXPOSE 3001
CMD ["node", "apps/api/dist/index.js"]
EOF

write_file "apps/web/Dockerfile" <<'EOF'
# syntax=docker/dockerfile:1
FROM node:22-alpine AS base
RUN corepack enable

FROM base AS build
WORKDIR /app
COPY pnpm-lock.yaml pnpm-workspace.yaml package.json ./
COPY apps/web/package.json ./apps/web/
RUN pnpm install --frozen-lockfile --filter web...
COPY apps/web ./apps/web
COPY packages ./packages
RUN pnpm --filter web build

FROM base AS runner
WORKDIR /app
ENV NODE_ENV=production
COPY --from=build /app/apps/web/.next ./apps/web/.next
COPY --from=build /app/apps/web/public ./apps/web/public
COPY --from=build /app/apps/web/package.json ./apps/web/
COPY --from=build /app/node_modules ./node_modules
EXPOSE 3000
CMD ["pnpm", "--filter", "web", "start"]
EOF

if [[ "$DEPLOY_TOOL" == "caddy" ]]; then
  write_file "docker-compose.prod.yml" <<EOF
x-logging: &default-logging
  driver: json-file
  options:
    max-size: "10m"
    max-file: "3"

services:
  caddy:
    image: caddy:2-alpine
    restart: unless-stopped
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./infra/Caddyfile:/etc/caddy/Caddyfile:ro
      - caddy_data:/data
      - caddy_config:/config
    depends_on:
      - web
      - api
    logging: *default-logging

  web:
    build:
      context: .
      dockerfile: apps/web/Dockerfile
    restart: unless-stopped
    env_file: .env
    expose:
      - "3000"
    depends_on:
      - api
    logging: *default-logging

  api:
    build:
      context: .
      dockerfile: apps/api/Dockerfile
    restart: unless-stopped
    env_file: .env
    expose:
      - "3001"
    depends_on:
      postgres:
        condition: service_healthy
    logging: *default-logging

  postgres:
    image: postgres:16-alpine
    restart: unless-stopped
    env_file: .env
    volumes:
      - postgres_data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U \$\${POSTGRES_USER:-app} -d \$\${POSTGRES_DB:-app}"]
      interval: 10s
      timeout: 5s
      retries: 5
    logging: *default-logging

volumes:
  postgres_data:
  caddy_data:
  caddy_config:
EOF
else
  write_file "docker-compose.prod.yml" <<'EOF'
x-logging: &default-logging
  driver: json-file
  options:
    max-size: "10m"
    max-file: "3"

services:
  web:
    build:
      context: .
      dockerfile: apps/web/Dockerfile
    restart: unless-stopped
    env_file: .env
    expose:
      - "3000"
    depends_on:
      - api
    logging: *default-logging

  api:
    build:
      context: .
      dockerfile: apps/api/Dockerfile
    restart: unless-stopped
    env_file: .env
    expose:
      - "3001"
    depends_on:
      postgres:
        condition: service_healthy
    logging: *default-logging

  postgres:
    image: postgres:16-alpine
    restart: unless-stopped
    env_file: .env
    volumes:
      - postgres_data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U $${POSTGRES_USER:-app} -d $${POSTGRES_DB:-app}"]
      interval: 10s
      timeout: 5s
      retries: 5
    logging: *default-logging

volumes:
  postgres_data:
EOF
fi

write_file "infra/Caddyfile" <<EOF
${DOMAIN} {
  reverse_proxy web:3000
}

api.${DOMAIN} {
  reverse_proxy api:3001
}
EOF

write_file "infra/provision.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

# Repeatable Ubuntu VPS provisioning script.
# Run once as root on a fresh VPS:
#   DEPLOY_USER=deploy SSH_PUBKEY="ssh-ed25519 ..." bash infra/provision.sh

DEPLOY_USER="${DEPLOY_USER:-deploy}"
SSH_PUBKEY="${SSH_PUBKEY:-}"

if [[ "$(id -u)" -ne 0 ]]; then
  echo "Run as root." >&2
  exit 1
fi

apt-get update -y
apt-get upgrade -y
apt-get install -y ufw fail2ban unattended-upgrades ca-certificates curl

if ! id "$DEPLOY_USER" >/dev/null 2>&1; then
  adduser --disabled-password --gecos "" "$DEPLOY_USER"
  usermod -aG sudo "$DEPLOY_USER"
fi

if [[ -n "$SSH_PUBKEY" ]]; then
  install -d -m 700 -o "$DEPLOY_USER" -g "$DEPLOY_USER" "/home/$DEPLOY_USER/.ssh"
  echo "$SSH_PUBKEY" > "/home/$DEPLOY_USER/.ssh/authorized_keys"
  chown "$DEPLOY_USER:$DEPLOY_USER" "/home/$DEPLOY_USER/.ssh/authorized_keys"
  chmod 600 "/home/$DEPLOY_USER/.ssh/authorized_keys"
fi

sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config
systemctl reload ssh || systemctl reload sshd

ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

systemctl enable --now fail2ban
dpkg-reconfigure -f noninteractive unattended-upgrades

echo "Provisioning complete. Verify SSH login as '$DEPLOY_USER' before closing this session."
EOF

if [[ -f "$TARGET_DIR/infra/provision.sh" ]]; then
  chmod +x "$TARGET_DIR/infra/provision.sh"
fi

write_file "infra/backup-postgres.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

# Nightly Postgres backup to object storage using restic.
# Cron example (03:00 daily):
#   0 3 * * * /path/to/repo/infra/backup-postgres.sh >> /var/log/pg-backup.log 2>&1

CONTAINER="${POSTGRES_CONTAINER:-postgres}"
DB_USER="${POSTGRES_USER:-app}"
DB_NAME="${POSTGRES_DB:-app}"

: "${RESTIC_REPOSITORY:?RESTIC_REPOSITORY must be set}"
: "${RESTIC_PASSWORD:?RESTIC_PASSWORD must be set}"

docker exec "$CONTAINER" pg_dump -U "$DB_USER" "$DB_NAME" \
  | restic backup --stdin --stdin-filename "${DB_NAME}.sql"

restic forget --keep-daily 7 --keep-weekly 4 --keep-monthly 6 --prune
EOF

if [[ -f "$TARGET_DIR/infra/backup-postgres.sh" ]]; then
  chmod +x "$TARGET_DIR/infra/backup-postgres.sh"
fi

write_env_example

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

cat <<EOF

Manual steps remaining:
  1. Create your small Linux VPS (e.g. Hetzner / DigitalOcean Ubuntu).
  2. Run infra/provision.sh with DEPLOY_USER and SSH_PUBKEY.
  3. Install Docker and ${DEPLOY_TOOL} (if not using raw Docker Compose + Caddy).
  4. Point DNS A records for ${DOMAIN} (and api.${DOMAIN}) to the VPS IP.
  5. Copy .env.example values into ${DEPLOY_TOOL} or your server .env (never commit .env).
  6. Add DEPLOY_WEBHOOK_URL to GitHub Actions secrets.
  7. Install Uptime Kuma and Beszel/Netdata for monitoring.
  8. Schedule infra/backup-postgres.sh via cron and test a restore once.
EOF
