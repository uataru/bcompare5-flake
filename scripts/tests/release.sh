#!/usr/bin/env bash

set -euo pipefail

src=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp" GIT_CONFIG_GLOBAL=/dev/null GIT_ALLOW_PROTOCOL=file

git init -q --bare -b main "$tmp/remote.git"
git init -q -b main "$tmp/work"
cd "$tmp/work"
git config user.name "Release Test"
git config user.email test@example.org
git remote add origin "$tmp/remote.git"
mkdir scripts
cp "$src/scripts/release.sh" scripts/
printf '# Changelog\n\n## Unreleased\n\nInitial snapshot.\n' >CHANGELOG.md
git add .
git commit -qm "Initial snapshot"
git push -q origin main

# Simulate the GitHub identity, but push to the local bare repository.
git() {
  if [[ "$*" == "remote get-url --push origin" ]]; then
    echo git@github.com:uataru/bcompare5-flake.git
  else
    command git "$@"
  fi
}

gh() {
  case "$1 $2" in
  "repo view") echo uataru/bcompare5-flake ;;
  "release create")
    [[ "$*" == "release create $3 --verify-tag --title $3 --notes-from-tag" ]] || return 1
    [[ -z "${FAIL_PUBLISH:-}" ]] || return 1
    echo "$3" >>"$HOME/published"
    ;;
  *) return 1 ;;
  esac
}

nix() {
  [[ $1 == --extra-experimental-features && $2 == "nix-command flakes" ]] || return 1
  shift 2
  case "$*" in
  "eval --no-update-lock-file --raw .#packages.x86_64-linux.bcompare5.version") printf '%s' "$VERSION" ;;
  "flake check --no-update-lock-file") [[ -z "${FAIL_CHECK:-}" ]] ;;
  "build --no-update-lock-file --no-link .#bcompare5")
    echo build >>"$HOME/builds"
    [[ -z "${FAIL_BUILD:-}" ]]
    ;;
  *) return 1 ;;
  esac
}
export -f git gh nix

export VERSION=5.2.8.33052
tag=v$VERSION
initial=$(git rev-parse HEAD)
preview=$(./scripts/release.sh --dry-run)
[[ "$preview" == "## $tag"* && "$preview" == *"Initial snapshot."* ]]
[[ "$preview" == *"nix run github:uataru/bcompare5-flake/$tag"* ]]
./scripts/release.sh <<<n
[[ ! -e "$HOME/builds" ]]
if VERSION=5.2.8 ./scripts/release.sh --dry-run; then exit 1; fi
if FAIL_CHECK=1 ./scripts/release.sh <<<y; then exit 1; fi
[[ ! -e "$HOME/builds" ]]
if FAIL_BUILD=1 ./scripts/release.sh <<<y; then exit 1; fi
[[ $(git rev-parse HEAD) == "$initial" && -z $(git tag) && -z $(git status --porcelain) ]]

./scripts/release.sh --local <<<y
[[ $(git cat-file -t "$tag") == tag && $(git rev-parse "$tag^{}") == "$(git rev-parse HEAD)" ]]
[[ -z $(git --git-dir="$tmp/remote.git" tag) && ! -e "$HOME/published" ]]
annotation=$(git rev-parse "$tag")
if FAIL_PUBLISH=1 ./scripts/release.sh --retry <<<y; then exit 1; fi
[[ $(git --git-dir="$tmp/remote.git" rev-parse "$tag") == "$annotation" ]]
./scripts/release.sh --retry <<<y
[[ $(git rev-parse "$tag") == "$annotation" && $(cat "$HOME/published") == "$tag" ]]

git commit -q --allow-empty -m 'Update packaging'
[[ $(./scripts/release.sh --dry-run) == "No release needed."* ]]
if ./scripts/release.sh --retry <<<y; then exit 1; fi
if VERSION=5.2.8.33051 ./scripts/release.sh --dry-run; then exit 1; fi
VERSION=5.2.8.33053
./scripts/release.sh <<<y
grep -Fq "compare/$tag...v$VERSION" CHANGELOG.md
[[ $(grep -c 'Initial snapshot' CHANGELOG.md) == 1 ]]
[[ $(tail -1 "$HOME/published") == "v$VERSION" ]]
[[ $(git rev-parse origin/main) == "$(git rev-parse HEAD)" && -z $(git status --porcelain) ]]
echo "Release tests passed."
