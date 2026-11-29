# ai-repo-kit

Drop-in engineering standards for any repository, in any language, so that every AI coding agent (Claude Code, Cursor, Codex, Copilot, Gemini) and every human follows the same rules. It **runs the checks automatically** after changes and can **audit a repo before it goes public or to production**.

## What you get

| Piece | What it does |
|---|---|
| `AGENTS.md` | The rulebook all agents read: the change loop, definition of done, "never" list, how to start a new project. |
| `CLAUDE.md` | Imports `AGENTS.md` and adds Claude Code specifics (hook, `/repo-audit`, `/code-review`, `/security-review`). |
| `.cursor/rules/`, `.github/copilot-instructions.md` | Point Cursor and Copilot at the same rulebook. |
| `docs/standards/` | Code quality (OOP/SOLID, design patterns), DSA patterns and performance, databases (schema, constraints, migrations, transactions, RLS), system design (caching, rate limiting, queues, load balancing, sharding, Kafka, Redis, microservices, Kubernetes), REST API design, testing (every layer and stack), security (OWASP web/API/LLM/mobile), AI features (evals, RAG, GraphRAG, agents, hallucination, budget caps), a "try to break it" pass, self-review, public-repo and production checklists. |
| `scripts/check.sh` | One quality gate. Detects Node/TS, React Native/Expo, Python, Go, Rust, Java/Kotlin, .NET, PHP, Ruby, Dart/Flutter, Docker, shell, Terraform, and runs their format, lint, type, test, build, audit, SAST and secret checks. Missing tools are reported as **skipped**, never as passed. |
| `scripts/public-ready.sh` | Read-only "safe to publish?" audit: secrets in the whole git history, tracked key/env files, emails, phone numbers, home paths, private IPs, internal hosts, missing README/LICENSE/SECURITY/.env.example, big files. |
| `.claude/hooks/verify.sh` + `.claude/settings.json` | Claude Code **Stop hook**: when Claude finishes a turn with uncommitted changes, the fast gate runs; if it fails, Claude is sent back to fix it (max 3 times, then it must tell you). Cached, so unchanged trees cost nothing. |
| `.claude/skills/repo-audit/` | `/repo-audit`: full evidence-based audit written to `reports/audit-<date>.md`. |
| `.githooks/pre-commit` | Blocks commits with secrets or `.env` files, then runs the fast gate (`SKIP_CHECK=1` to skip the gate, never the secret scan). |
| `.githooks/commit-msg` | Blocks AI attribution in commit messages (`Co-Authored-By: Claude/Copilot/...`, "Generated with ..."). You are the author; `.claude/settings.json` also turns Claude Code's attribution off. |
| `.github/workflows/quality.yml` | CI runs the same `scripts/check.sh --full` with the toolchains the repo needs, plus dependency review on PRs. |
| `templates/ci/codeql.yml` → `.github/workflows/codeql.yml`, `dependabot.yml` | Static security analysis and dependency updates, configured for the detected languages. |
| `templates/` | `README`, `SECURITY`, `EVALS`, `ARCHITECTURE`, ADR, `CONTRIBUTING`, `.env.example`, copied only when missing. |

## Install

```bash
git clone https://github.com/mahermubeen/ai-repo-kit.git
# preview
./ai-repo-kit/install.sh --dry-run /path/to/repo
# install (safe to re-run: it updates kit files and never overwrites yours)
./ai-repo-kit/install.sh /path/to/repo
```

Options: `--no-ci`, `--no-githooks`, `--no-templates`.

What it does to existing files:
- `AGENTS.md`, `CLAUDE.md`: adds or refreshes only the `<!-- BEGIN:ai-repo-kit -->` block; adds `@AGENTS.md` to `CLAUDE.md` if missing.
- `.claude/settings.json`: merges the Stop hook and `"attribution"` (off) in (needs `jq`).
- `.gitignore`: appends a marked block once.
- Existing workflows, `dependabot.yml`, `codeql.yml`, README, SECURITY etc. are left alone.
- A `scripts/check.sh` that isn't the kit's is never replaced.

Prefer copying by hand? Copy everything except `install.sh`, `README.md`, `gitignore.append` and `templates/`, then pick the templates you need, copy `templates/ci/codeql.yml` to `.github/workflows/` and replace `__CODEQL_LANGUAGES__`, and run `git config core.hooksPath .githooks`.

## After installing
1. Fill in the **Project** section at the top of `AGENTS.md`: what it is, run commands, layout, files never to touch.
2. `scripts/check.sh --list` to see the detected stacks, then `scripts/check.sh`.
3. Tune `.checkrc` if needed (audit level, skipped stacks, extra commands like e2e).
4. Install the tools the summary says were skipped. Recommended on macOS:
   `brew install gitleaks shellcheck hadolint` and, per stack, `uv`/`ruff`, `govulncheck`, `cargo-audit`.
5. On GitHub: enable secret scanning + push protection, Dependabot alerts, private vulnerability reporting, and a ruleset requiring the Quality check on `main`.

## Daily use
```bash
scripts/check.sh            # fast: secrets, format, lint, types, unit tests
scripts/check.sh --full     # + build, e2e/a11y scripts, dependency audit, SAST, full-history secret scan
scripts/public-ready.sh     # before flipping a repo to public
```
In Claude Code: `/repo-audit` for the full audit; the Stop hook runs on its own.

## Gate conventions it looks for
- **Node:** `package.json` scripts `lint`, `typecheck` (or a `tsconfig.json`), `test`, `build`, optional `format:check`, `test:e2e`, `e2e`, `test:a11y`. Package manager from the lockfile.
- **Python:** `ruff`, `mypy`/`pyright` when configured, `pytest`, `bandit`, `pip-audit` from `.venv`, `PATH` or `uvx`.
- **Go:** `gofmt`, `go vet`, `staticcheck` if present, `go test -race`, `govulncheck`.
- **Rust:** `cargo fmt`, `clippy -D warnings`, `cargo test`, `cargo audit`.
- **JVM:** `mvnw`/`mvn` test or verify, `gradlew`/`gradle` check or build. **.NET:** `dotnet format`, `dotnet test`, vulnerable packages.
- **PHP:** composer validate/audit, php-cs-fixer, phpstan, pest/phpunit. **Ruby:** rubocop, rspec/minitest, brakeman, bundle-audit.
- **Dart/Flutter:** format, analyze, test. **Docker:** hadolint + non-root `USER`. **Shell:** shellcheck. **Terraform:** fmt, trivy/tflint.
- **Always:** gitleaks on uncommitted, staged and new files (whole history in `--full`), no tracked `.env`/keys, no conflict markers.
- **Database:** every `create table` in `supabase/migrations/` or `migrations/` / `db/migrations/` SQL files has `enable row level security` (exempt tables with `RLS_EXEMPT="schema_migrations ..."` in `.checkrc`).
- **Client env vars:** no `NEXT_PUBLIC_`/`VITE_`/`EXPO_PUBLIC_`/`REACT_APP_`/`PUBLIC_` (etc.) variable named like a secret (`SECRET`, `SERVICE_ROLE`, `PRIVATE`, `PASSWORD`, LLM provider keys, `AWS_`, `DATABASE_URL`), and no Supabase service-role key in client code (`"use client"` files, `components/`, `public/`, `client/`, `frontend/`, or any JS/TS in an Expo/React Native app). Reviewed exceptions go in `CLIENT_ENV_ALLOW` in `.checkrc`.

## Limits
- The scripts find mechanical problems. Design flaws, authorisation logic and business bugs still need the checklists and a human or `/repo-audit` review.
- A check that is skipped didn't run. Read the summary.
- The hook is Claude Code specific; other agents follow `AGENTS.md` and the pre-commit hook and CI catch the rest.
