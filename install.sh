#!/usr/bin/env bash
# Install (or update) ai-repo-kit into a repository.
#
#   ./install.sh [--dry-run] [--no-ci] [--no-githooks] [--no-templates] /path/to/repo
#
# Safe to re-run. It never overwrites your files:
#   - AGENTS.md / CLAUDE.md: only the block between <!-- BEGIN:ai-repo-kit --> markers is added or refreshed.
#   - .gitignore: a marked block is appended once.
#   - .claude/settings.json: the Stop hook and the no-attribution setting are merged in with jq.
#   - templates (README, SECURITY, EVALS, ...) are copied only if missing.
#   - kit-managed files (scripts/check.sh, docs/standards/*, hooks) are refreshed;
#     a same-named file that isn't the kit's is left alone with a warning.
set -euo pipefail

DRY=0; CI=1; GITHOOKS=1; TEMPLATES=1; TARGET=""
for a in "$@"; do
  case "$a" in
    --dry-run) DRY=1 ;;
    --no-ci) CI=0 ;;
    --no-githooks) GITHOOKS=0 ;;
    --no-templates) TEMPLATES=0 ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    -*) echo "unknown option $a" >&2; exit 2 ;;
    *) TARGET=$a ;;
  esac
done
[ -n "$TARGET" ] || { sed -n '2,14p' "$0"; exit 2; }
[ -d "$TARGET" ] || { echo "no such directory: $TARGET" >&2; exit 2; }

KIT=$(cd "$(dirname "$0")" && pwd)
T=$(cd "$TARGET" && pwd)
[ "$KIT" = "$T" ] && { echo "target is the kit itself" >&2; exit 2; }
MARK="ai-repo-kit: managed file"

say()  { printf '  %-9s %s\n' "$1" "$2"; }
write_ok() { [ "$DRY" = 0 ]; }

# ---------------------------------------------------------------- detect
has() { [ -n "$(cd "$T" && git ls-files -co --exclude-standard 2>/dev/null | grep -E "$1" | head -n 1)" ] || [ -n "$(cd "$T" && find . -maxdepth 1 -type f 2>/dev/null | sed 's#^\./##' | grep -E "$1" | head -n 1)" ]; }
NODE=0; PY=0; GO=0; RUST=0; MAVEN=0; GRADLE=0; DOTNET=0; PHP=0; RUBY=0; DART=0; DOCKER=0; AI=0
[ -f "$T/package.json" ] && NODE=1
{ [ -f "$T/pyproject.toml" ] || [ -f "$T/setup.py" ] || ls "$T"/requirements*.txt >/dev/null 2>&1; } && PY=1
[ -f "$T/go.mod" ] && GO=1
[ -f "$T/Cargo.toml" ] && RUST=1
[ -f "$T/pom.xml" ] && MAVEN=1
{ [ -f "$T/build.gradle" ] || [ -f "$T/build.gradle.kts" ]; } && GRADLE=1
has '\.(sln|csproj|fsproj)$' && DOTNET=1
[ -f "$T/composer.json" ] && PHP=1
[ -f "$T/Gemfile" ] && RUBY=1
[ -f "$T/pubspec.yaml" ] && DART=1
[ -f "$T/Dockerfile" ] && DOCKER=1
if { cat "$T/package.json" "$T/pyproject.toml" "$T"/requirements*.txt "$T/go.mod" 2>/dev/null || true; } \
   | grep -qiE 'openai|openrouter|anthropic|@ai-sdk|langchain|llamaindex|ollama|google-genai|generative-ai|gemini|mistral|cohere|groq|vertexai|bedrock'; then AI=1; fi

echo "ai-repo-kit -> $T"
[ "$DRY" = 1 ] && echo "(dry run: nothing will be written)"
printf '  detected: '
for v in NODE PY GO RUST MAVEN GRADLE DOTNET PHP RUBY DART DOCKER AI; do if [ "$(eval echo "\$$v")" = 1 ]; then printf '%s ' "$v"; fi; done; echo; echo

# ---------------------------------------------------------------- helpers
copy_if_missing() {  # src(rel to kit) dst(rel to target)
  local s="$KIT/$1" d="$T/$2"
  if [ -e "$d" ]; then say keep "$2 (exists)"; return; fi
  say add "$2"
  write_ok && { mkdir -p "$(dirname "$d")"; cp "$s" "$d"; }
  return 0
}
managed() {  # kit-owned: add or refresh; refuse to clobber a foreign file
  local s="$KIT/$1" d="$T/$2"
  if [ ! -e "$d" ]; then say add "$2"
  elif cmp -s "$s" "$d"; then say same "$2"; return
  elif [ "${3:-}" != docs ] && ! grep -q "$MARK" "$d"; then say SKIP "$2 exists and is not the kit's; not touched"; return
  else say update "$2"; fi
  write_ok && { mkdir -p "$(dirname "$d")"; cp "$s" "$d"; case "$d" in *.sh|*/pre-commit|*/commit-msg) chmod +x "$d" ;; esac; }
  return 0
}
block_of() { awk '/<!-- BEGIN:ai-repo-kit -->/{p=1} p{print} /<!-- END:ai-repo-kit -->/{p=0}' "$1"; }
merge_block() {  # src dst : add/refresh the marked block, keep everything else
  local s="$KIT/$1" d="$T/$2" blk tmp
  if [ ! -e "$d" ]; then say add "$2"; write_ok && cp "$s" "$d"; return 0; fi
  blk=$(block_of "$s")
  tmp=$(mktemp)
  if grep -q '<!-- BEGIN:ai-repo-kit -->' "$d"; then
    printf '%s\n' "$blk" > "$tmp.blk"
    awk -v f="$tmp.blk" '
      /<!-- BEGIN:ai-repo-kit -->/ { while ((getline l < f) > 0) print l; skip=1; next }
      /<!-- END:ai-repo-kit -->/ { skip=0; next }
      !skip { print }' "$d" > "$tmp"
    rm -f "$tmp.blk"
  else
    # CLAUDE.md must import AGENTS.md; the import goes outside the block so refreshes keep it
    if [ "$2" = CLAUDE.md ] && ! grep -qE '^@AGENTS\.md' "$d"; then blk=$(printf '@AGENTS.md\n\n%s' "$blk"); fi
    { cat "$d"; printf '\n%s\n' "$blk"; } > "$tmp"
  fi
  if cmp -s "$tmp" "$d"; then say same "$2 (kit block)"; else say merge "$2 (kit block)"; write_ok && cat "$tmp" > "$d"; fi
  rm -f "$tmp"
}

# ---------------------------------------------------------------- agent rulebooks
echo "rulebooks"
merge_block AGENTS.md AGENTS.md
merge_block CLAUDE.md CLAUDE.md
copy_if_missing .github/copilot-instructions.md .github/copilot-instructions.md
copy_if_missing .cursor/rules/standards.mdc .cursor/rules/standards.mdc

echo "standards"
for f in "$KIT"/docs/standards/*.md; do managed "docs/standards/$(basename "$f")" "docs/standards/$(basename "$f")" docs; done

echo "gate and hooks"
managed scripts/check.sh scripts/check.sh
managed scripts/public-ready.sh scripts/public-ready.sh
managed .claude/hooks/verify.sh .claude/hooks/verify.sh
managed .claude/skills/repo-audit/SKILL.md .claude/skills/repo-audit/SKILL.md docs
if [ ! -f "$T/.checkrc" ]; then
  say add ".checkrc"
  write_ok && cat > "$T/.checkrc" <<'EOF'
# Settings for scripts/check.sh (sourced as bash). All optional.
# NPM_AUDIT_LEVEL=high          # low | moderate | high | critical
# CHECK_SKIP="docker shell"     # stacks to skip: node mobile python go rust jvm dotnet php ruby dart docker shell terraform database client
# CHECK_EXTRA_FAST=""           # extra command for every run
# CHECK_EXTRA_FULL=""           # extra command for --full runs (e.g. "npm run test:e2e")
# RLS_EXEMPT=""                 # tables allowed without row level security, e.g. "schema_migrations"
# CLIENT_ENV_ALLOW=""           # client env vars reviewed and known to be public
EOF
fi

S="$T/.claude/settings.json"
if [ ! -f "$S" ]; then
  say add ".claude/settings.json (Stop hook)"
  write_ok && { mkdir -p "$T/.claude"; cp "$KIT/.claude/settings.json" "$S"; }
elif command -v jq >/dev/null 2>&1; then
  if grep -q 'hooks/verify.sh' "$S"; then hook='.'; else hook='.hooks.Stop = ((.hooks.Stop // []) + $kit[0].hooks.Stop)'; fi
  tmp=$(mktemp)
  jq --slurpfile kit "$KIT/.claude/settings.json" "$hook | .attribution = \$kit[0].attribution" "$S" > "$tmp"
  if cmp -s <(jq -S . "$S") <(jq -S . "$tmp"); then say same ".claude/settings.json (hook + no attribution)"; rm -f "$tmp"
  else say merge ".claude/settings.json (Stop hook, no AI attribution in commits/PRs)"; if write_ok; then mv "$tmp" "$S"; else rm -f "$tmp"; fi; fi
elif grep -q 'hooks/verify.sh' "$S" && grep -q '"attribution"' "$S"; then
  say same ".claude/settings.json (hook present)"
else
  say SKIP ".claude/settings.json exists and jq is missing: add the Stop hook and \"attribution\" from the kit by hand"
fi

if [ "$GITHOOKS" = 1 ]; then
  managed .githooks/pre-commit .githooks/pre-commit
  managed .githooks/commit-msg .githooks/commit-msg
  if (cd "$T" && git rev-parse --git-dir >/dev/null 2>&1); then
    cur=$(cd "$T" && git config --get core.hooksPath || true)
    if [ -d "$T/.husky" ] || { [ -n "$cur" ] && [ "$cur" != .githooks ]; }; then
      say SKIP "git hooks: repo already uses ${cur:-.husky}; call .githooks/pre-commit from it"
    elif [ "$cur" != .githooks ]; then
      say enable "git config core.hooksPath .githooks"
      write_ok && (cd "$T" && git config core.hooksPath .githooks)
    fi
  fi
fi

echo "repo files"
if ! grep -q '>>> ai-repo-kit' "$T/.gitignore" 2>/dev/null; then
  say merge ".gitignore (kit block)"
  if write_ok; then
    { [ -f "$T/.gitignore" ] && printf '\n'; cat "$KIT/gitignore.append"; } >> "$T/.gitignore"
  fi
else say same ".gitignore (kit block present)"; fi
copy_if_missing .editorconfig .editorconfig

if [ "$CI" = 1 ]; then
  echo "ci"
  copy_if_missing .github/pull_request_template.md .github/pull_request_template.md
  if ls "$T"/.github/workflows/*.y*ml >/dev/null 2>&1 && [ ! -f "$T/.github/workflows/quality.yml" ]; then
    say note "existing workflows found; quality.yml will run alongside them, remove duplicated steps"
  fi
  copy_if_missing .github/workflows/quality.yml .github/workflows/quality.yml

  langs=""
  addl() { langs="${langs:+$langs, }$1"; }
  { [ "$NODE" = 1 ] || has '\.(ts|tsx|js|jsx|mjs)$'; } && addl javascript-typescript
  [ "$PY" = 1 ] && addl python
  [ "$GO" = 1 ] && addl go
  { [ "$MAVEN" = 1 ] || [ "$GRADLE" = 1 ]; } && addl java-kotlin
  [ "$DOTNET" = 1 ] && addl csharp
  [ "$RUBY" = 1 ] && addl ruby
  addl actions
  if [ -e "$T/.github/workflows/codeql.yml" ]; then say keep ".github/workflows/codeql.yml (exists)"
  else
    say add ".github/workflows/codeql.yml [$langs]"
    write_ok && { mkdir -p "$T/.github/workflows"; sed "s/__CODEQL_LANGUAGES__/$langs/" "$KIT/templates/ci/codeql.yml" > "$T/.github/workflows/codeql.yml"; }
  fi

  D="$T/.github/dependabot.yml"
  if [ -e "$D" ]; then say keep ".github/dependabot.yml (exists)"
  else
    say add ".github/dependabot.yml"
    if write_ok; then
      eco() { printf '  - package-ecosystem: %s\n    directory: "/"\n    schedule:\n      interval: weekly\n    open-pull-requests-limit: 5\n    groups:\n      minor-and-patch:\n        update-types: [minor, patch]\n' "$1"; }
      {
        echo "# ai-repo-kit: generated from the stacks detected at install time."
        echo "version: 2"
        echo "updates:"
        [ "$NODE" = 1 ] && eco npm
        if [ "$PY" = 1 ]; then if [ -f "$T/uv.lock" ]; then eco uv; else eco pip; fi; fi
        [ "$GO" = 1 ] && eco gomod
        [ "$RUST" = 1 ] && eco cargo
        [ "$MAVEN" = 1 ] && eco maven
        [ "$GRADLE" = 1 ] && eco gradle
        [ "$DOTNET" = 1 ] && eco nuget
        [ "$PHP" = 1 ] && eco composer
        [ "$RUBY" = 1 ] && eco bundler
        [ "$DART" = 1 ] && eco pub
        [ "$DOCKER" = 1 ] && eco docker
        eco github-actions
      } > "$D"
    fi
  fi
fi

if [ "$TEMPLATES" = 1 ]; then
  echo "templates (only if missing)"
  copy_if_missing templates/README.md README.md
  copy_if_missing templates/SECURITY.md SECURITY.md
  copy_if_missing templates/CONTRIBUTING.md CONTRIBUTING.md
  copy_if_missing templates/ARCHITECTURE.md ARCHITECTURE.md
  copy_if_missing templates/docs/decisions/0000-template.md docs/decisions/0000-template.md
  copy_if_missing templates/.env.example .env.example
  if [ "$AI" = 1 ]; then copy_if_missing templates/EVALS.md EVALS.md
  else say skip "EVALS.md (no AI SDK detected; copy templates/EVALS.md when you add an AI feature)"; fi
  [ -f "$T/LICENSE" ] || [ -f "$T/LICENSE.md" ] || say todo "no LICENSE: add one (e.g. MIT) before going public"
fi

cat <<EOF

next steps
  1. Fill in the "Project" section at the top of AGENTS.md (or check your existing one).
  2. cd $T && scripts/check.sh --list && scripts/check.sh
  3. Before going public: scripts/public-ready.sh   (or /repo-audit in Claude Code)
  4. Review and commit the new files.
EOF
