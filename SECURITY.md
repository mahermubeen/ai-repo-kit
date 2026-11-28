# Security

## Reporting a vulnerability

Please report privately via GitHub → Security → "Report a vulnerability". Don't open a public issue. You'll get a reply within 7 days.

## Scope

ai-repo-kit is shell scripts, Markdown and workflow templates that get copied into other repositories and run there. Relevant issues include:

- `install.sh` writing outside the target repo, overwriting files it says it keeps, or following symlinks unsafely.
- `scripts/check.sh` or `scripts/public-ready.sh` reporting a check as passed when it didn't run, or executing untrusted content from the scanned repo.
- `.githooks/pre-commit` or `.claude/hooks/verify.sh` being bypassable in a way the docs don't state.
- Workflow templates with excessive permissions or injectable expressions.

## Risks considered

| Risk | How it's handled |
|---|---|
| Secrets committed by users of the kit | gitleaks in pre-commit, the gate and CI; tracked `.env`/key files fail the gate; public-ready scans full history. |
| False "all clear" | Missing tools are reported as SKIPPED, never as passed; the summary lists them. |
| Workflow permissions | Templates use `permissions: contents: read` by default; CodeQL adds only `security-events: write`. |
| Overwriting user files | Templates are copied only when missing; managed files are marked; `--dry-run` previews every change. |

## Known gaps
- The checks are pattern-based: they find mechanical problems, not authorisation or business-logic flaws.
