# 02d - Zero to Done
A curated catalog and workshop of developer productivity tools, automation scripts, and workflow utilities built to eliminate repetitive tasks and speed up daily engineering.

## The philosophy of 02d

02d is built on the belief that developer time is the most valuable resource in any engineering organization, and that every task that can be automated or simplified is a net win for productivity, code quality, and developer happiness.

## Structure

02d is organized as a **Toolbox** - a collection of small, focused, and independently useful utilities that can be used individually or combined to create more complex workflows.

## Categories

The toolbox is organized into categories of tools:

- **git**: Git-related tools for managing multiple accounts, workflows, and repository patterns
- **terminal**: Terminal utilities for enhancing productivity and workflow
- **repos**: Repository management and organization tools

## Core principles

- **Small and focused**: Each tool does one thing well and has minimal dependencies
- **Discoverable and easy to use**: Clear naming, consistent interfaces, and good documentation

## Tools

| Tool | Category | Description | Quick Start |
| --- | --- | --- | --- |
| [fullstack-ts-monorepo-starter](./fullstack-ts-monorepo-starter/README.md) | `repos` | Idempotent bash scaffolder for a pnpm TypeScript monorepo with Next.js, Hono, Drizzle ORM, Zod, Biome, and Vitest. | `./scaffold.sh my-app` |
| [git-multi-account-templates](./git-multi-account-templates/README.md) | `git` | Templates and configuration patterns for managing multiple Git accounts seamlessly on one machine. | See tool README |
| [multi-agent-repo-setup](./multi-agent-repo-setup/README.md) | `repos` | Idempotent bash script that sets up multi-agent rules (`AGENTS.md`, pointers), coordination docs, pre-commit hooks, and CI. | `./setup.sh /path/to/repo` |
| [small-vps-setup](./small-vps-setup/README.md) | `repos` | Idempotent bash script that adds Dockerfiles, production Compose, deploy workflow, and `infra/` scripts for a small Linux VPS. | `./setup.sh /path/to/repo --deploy caddy` |

## Contributing

See [CONTRIBUTING.md](./CONTRIBUTING.md) for how to add a new tool or improve an existing one.
