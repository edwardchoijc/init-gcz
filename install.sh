#!/usr/bin/env bash
# init-gcz one-click installer.
# Sets up commitlint + husky + commitizen in the current git repo, with
# commit-and-tag-version available for releases.
# Usage: /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/edwardchoijc/init-gcz/HEAD/install.sh)"

set -euo pipefail

# Configuration (overridable via environment variables).
REPO_URL="${INIT_GCZ_REPO:-https://github.com/edwardchoijc/init-gcz.git}"
TARGET_DIR="$(pwd -P)"

# Clone into a throwaway directory and remove it on exit, so the installer
# leaves nothing behind but the files it copies into the project.
SRC_DIR="$(mktemp -d "${TMPDIR:-/tmp}/init-gcz.XXXXXX")"
cleanup() { rm -rf "$SRC_DIR"; }
trap cleanup EXIT

# Logging helpers: colored when writing to a terminal, plain otherwise.
if [ -t 1 ]; then
  C_RESET=$'\033[0m'; C_INFO=$'\033[34m'; C_OK=$'\033[32m'; C_WARN=$'\033[33m'; C_ERR=$'\033[31m'
else
  C_RESET=""; C_INFO=""; C_OK=""; C_WARN=""; C_ERR=""
fi
info() { printf '%s==>%s %s\n' "$C_INFO" "$C_RESET" "$*"; }
ok()   { printf '    %s✓%s %s\n' "$C_OK" "$C_RESET" "$*"; }
warn() { printf '    %s!%s %s\n' "$C_WARN" "$C_RESET" "$*" >&2; }
die()  { printf '%sError:%s %s\n' "$C_ERR" "$C_RESET" "$*" >&2; exit 1; }

have() { command -v "$1" >/dev/null 2>&1; }

# Append missing rules without replacing existing .gitignore content.
add_gitignore_entry() {
  local entry="$1"
  if ! grep -qxF -- "$entry" "$GITIGNORE_FILE"; then
    printf '\n%s\n' "$entry" >>"$GITIGNORE_FILE"
  fi
}

confirm_overwrite() {
  local answer=""
  if [ ! -t 0 ]; then
    warn "no interactive input for $1; keeping the existing file"
    return 1
  fi
  printf '    %s already exists. Back up and overwrite? [y/N] ' "$1" >&2
  IFS= read -r answer || return 1
  case "$answer" in
    y|Y|yes|YES|Yes) return 0 ;;
    *) return 1 ;;
  esac
}

# Confirm conflicting files before backing up and replacing them.
sync_file() {
  local rel="$1"
  local src="$SRC_DIR/$rel"
  local dst="$TARGET_DIR/$rel"
  local backup
  [ -f "$src" ] || die "missing $rel in source repo ($SRC_DIR)"
  if [ -L "$dst" ] || { [ -e "$dst" ] && [ ! -f "$dst" ]; }; then
    warn "$rel is not a regular file; keeping it for manual setup"
    CONFIGS_READY=false
    return
  fi
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
    add_gitignore_entry "/$rel"
    return
  fi
  if [ -f "$dst" ]; then
    if ! confirm_overwrite "$rel"; then
      warn "kept existing $rel; merge the source configuration manually"
      CONFIGS_READY=false
      return
    fi
    backup="$(mktemp "$dst.init-gcz.bak.XXXXXX")"
    cp -p "$dst" "$backup"
    add_gitignore_entry "/${backup#"$TARGET_DIR/"}"
    warn "backed up existing $rel"
    if git -C "$TARGET_DIR" ls-files --error-unmatch -- "$rel" >/dev/null 2>&1; then
      warn "$rel is already tracked; its changes remain visible to Git"
    fi
  else
    mkdir -p "$(dirname "$dst")"
  fi
  add_gitignore_entry "/$rel"
  cp "$src" "$dst"
  ok "installed $rel"
}

# Merge template ignore patterns into the project's .gitignore.
merge_gitignore() {
  local src="$SRC_DIR/.gitignore"
  [ -f "$src" ] || return 0
  local entry
  while IFS= read -r entry || [ -n "$entry" ]; do
    case "$entry" in
      ''|'#'*) continue ;;
    esac
    add_gitignore_entry "$entry"
  done <"$src"
}

print_manual_setup() {
  info "merge the following fields into your existing package.json"
  info "preserve existing scripts; add husky to prepare instead of replacing its commands"
  info "keep any stricter Node.js version requirement"
  node - "$SRC_DIR/package.json" <<'NODE'
const fs = require("fs");
const source = JSON.parse(fs.readFileSync(process.argv[2], "utf8"));
const { prepare, commit, release } = source.scripts;
console.log(JSON.stringify({
  scripts: { prepare, commit, release },
  engines: source.engines,
  devDependencies: source.devDependencies,
  config: { commitizen: source.config.commitizen }
}, null, 2));
NODE
  info "after resolving configuration conflicts, run 'npm install' and 'npm run prepare'"
}

# Verify prerequisites.
for cmd in git node npm; do
  have "$cmd" || die "$cmd is required but not installed."
done
[ "$(git -C "$TARGET_DIR" rev-parse --is-inside-work-tree 2>/dev/null)" = true ] \
  || die "current directory is not a git repository; run 'git init' in your project root first."
[ "$TARGET_DIR" = "$(git -C "$TARGET_DIR" rev-parse --show-toplevel)" ] \
  || die "run the installer from your git project root."

HAS_PACKAGE_JSON=false
CONFIGS_READY=true
if [ -e "$TARGET_DIR/package.json" ] || [ -L "$TARGET_DIR/package.json" ]; then
  HAS_PACKAGE_JSON=true
fi

# Clone the source repo into the temp directory.
info "fetching init-gcz"
git clone --quiet --depth 1 "$REPO_URL" "$SRC_DIR"

# Keep installed files and generated hooks out of version control.
GITIGNORE_FILE="$TARGET_DIR/.gitignore"
if [ -L "$GITIGNORE_FILE" ] || { [ -e "$GITIGNORE_FILE" ] && [ ! -f "$GITIGNORE_FILE" ]; }; then
  die ".gitignore is not a regular file; merge ignore rules manually."
fi
touch "$GITIGNORE_FILE"
info "merging ignore rules into $GITIGNORE_FILE"
merge_gitignore
add_gitignore_entry "/.husky/_/"

# Copy config files into the target project.
info "copying config files into $TARGET_DIR"
if [ "$HAS_PACKAGE_JSON" = true ]; then
  warn "package.json already exists; keeping it and skipping automatic npm setup"
else
  sync_file "package.json"
fi
sync_file "commitlint.config.js"
# Copy husky hooks, preserving husky's generated _/ directory.
if [ -L "$TARGET_DIR/.husky" ] || { [ -e "$TARGET_DIR/.husky" ] && [ ! -d "$TARGET_DIR/.husky" ]; }; then
  warn ".husky is not a regular directory; keeping it for manual setup"
  CONFIGS_READY=false
else
  while IFS= read -r hook; do
    sync_file ".husky/${hook#"$SRC_DIR/.husky/"}"
  done < <(find "$SRC_DIR/.husky" -type f ! -path "*/_/*")
fi

# Install dependencies and enable husky hooks.
if [ "$HAS_PACKAGE_JSON" = true ] || [ "$CONFIGS_READY" = false ]; then
  if [ "$HAS_PACKAGE_JSON" = true ]; then
    print_manual_setup
  else
    info "automatic npm setup skipped; resolve configuration conflicts first"
    info "then run 'npm install' and 'npm run prepare'"
  fi
  info "local files installed; manual setup is still required in $TARGET_DIR"
else
  info "installing dependencies (npm install)"
  ( cd "$TARGET_DIR" && npm install )
  info "enabling husky hooks (npm run prepare)"
  ( cd "$TARGET_DIR" && npm run prepare )
  info "done — commitlint + husky are ready in $TARGET_DIR"
fi

info "run 'npm run commit' to write a commit message interactively (commitizen)"
info "run 'npm run release' to cut a release (bump version, update CHANGELOG, tag)"
