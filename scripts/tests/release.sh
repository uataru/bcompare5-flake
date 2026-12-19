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
cp "$src/cog.toml" .
printf '# Changelog\n\n## Unreleased\n\nInitial snapshot.\n' >CHANGELOG.md
git add .
git commit -qm "Initial snapshot"
git push -q origin main

# Simulate the GitHub identity, but push to the local bare repository.
git() {
  if [[ "$*" == "remote get-url --push origin" ]]; then
    echo https://github.com/uataru/bcompare5-flake
  else
    command git "$@"
  fi
}

gh() {
  case "$1 $2" in
  "repo view") echo uataru/bcompare5-flake ;;
  "release list") cat "$HOME/published" ;;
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
  "eval --no-update-lock-file --raw .#packages.x86_64-linux.bcompare5.version")
    if [[ -f flake.nix ]]; then
      sed -nE 's/^ +version = "([^"]+)";/\1/p' flake.nix
    else
      printf '%s' "$VERSION"
    fi
    ;;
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

git commit -q --allow-empty -m 'fix(package): restore desktop integration'
fix=$(git rev-parse HEAD)
[[ $(./scripts/release.sh --dry-run) == "No release needed."* ]]
if ./scripts/release.sh --retry <<<y; then exit 1; fi
if VERSION=5.2.8.33051 ./scripts/release.sh --dry-run; then exit 1; fi
VERSION=5.2.8.33053
sed -i '/^## Unreleased$/a\\nMigration notes.' CHANGELOG.md
git commit -qam "update(bcompare): package Beyond Compare $VERSION"
preview=$(./scripts/release.sh --dry-run)
[[ "$preview" == *"Migration notes."* && "$preview" == *"#### Bug Fixes"* ]]
[[ "$preview" == *"restore desktop integration"* && "$preview" == *"github.com/uataru/bcompare5-flake/commit/$fix"* ]]
[[ "$preview" == *"#### Updates"* && "$preview" == *"package Beyond Compare $VERSION"* ]]
[[ "$preview" != *"## Unreleased"* && "$preview" != *"Initial snapshot"* && "$preview" != *"chore(release)"* ]]
./scripts/release.sh <<<y
[[ $(git tag --list "v$VERSION" --format='%(contents)') == "${preview#*$'\n\n'}" ]]
grep -Fq 'restore desktop integration' CHANGELOG.md
grep -Fq "compare/$tag...v$VERSION" CHANGELOG.md
[[ $(grep -c 'Initial snapshot' CHANGELOG.md) == 1 ]]
[[ $(tail -1 "$HOME/published") == "v$VERSION" ]]
[[ $(git rev-parse origin/main) == "$(git rev-parse HEAD)" && -z $(git status --porcelain) ]]

# Exercise unattended releases with a local remote and simulated upstream.
curl() {
  [[ "${!#}" == https://www.scootersoftware.com/kb/linux_install ]] || return 1
  echo '<a href="/files/bcompare-4.4.7.28397.x86_64.tar.gz">BC4</a>'
  printf '<a href="/files/bcompare-%s.x86_64.tar.gz">BC5</a>\n' "$UPSTREAM"
}
nix-prefetch-url() {
  [[ "$1" == "https://www.scootersoftware.com/files/bcompare-$UPSTREAM.x86_64.tar.gz" ]] || return 1
  echo "${PREFETCH_HASH:-$HASH}"
}
export -f curl nix-prefetch-url
export GITHUB_ACTIONS=true GITHUB_REPOSITORY=uataru/bcompare5-flake GITHUB_REF=refs/heads/main
export UPSTREAM=$VERSION HASH=1nvbk1v6bkj5fbmc0k06cyhvlc6qhzq7ljh1b129s59iyzwz66nw
sed -E "s/^( +version = )\"[^\"]+\";/\1\"$VERSION\";/; s/^( +sha256 = ).*/\1\"old\";/" "$src/flake.nix" >flake.nix
git add flake.nix
git commit -qm 'build: add package'
git push -q origin main
base=$(git rev-parse HEAD)
[[ $(./scripts/release.sh --ci) == "No release needed."* ]]
if GITHUB_REF=refs/heads/topic ./scripts/release.sh --ci; then exit 1; fi
if UPSTREAM=6.0.0.40000 ./scripts/release.sh --ci; then exit 1; fi
if UPSTREAM=5.2.8.33052 ./scripts/release.sh --ci; then exit 1; fi
UPSTREAM=5.2.9.33054
if PREFETCH_HASH=invalid ./scripts/release.sh --ci; then exit 1; fi
[[ $(git rev-parse HEAD) == "$base" && -z $(git status --porcelain) ]]
if FAIL_BUILD=1 ./scripts/release.sh --ci; then exit 1; fi
[[ $(git --git-dir="$tmp/remote.git" rev-parse main) == "$base" ]]
[[ -z $(git tag -l "v$UPSTREAM") ]]

if FAIL_PUBLISH=1 ./scripts/release.sh --ci; then exit 1; fi
released=$(git --git-dir="$tmp/remote.git" rev-parse "v$UPSTREAM^{}")
[[ "$released" == "$(git rev-parse HEAD)" && "$released" == "$(git rev-parse origin/main)" ]]
grep -Fq "sha256 = \"$HASH\";" flake.nix
grep -Fq "package Beyond Compare $UPSTREAM" CHANGELOG.md
[[ $(tail -1 "$HOME/published") == "v$VERSION" ]]
./scripts/release.sh --ci
./scripts/release.sh --ci
[[ $(grep -Fxc "v$UPSTREAM" "$HOME/published") == 1 && $(git rev-parse HEAD) == "$released" ]]

git commit -q --allow-empty -m 'Invalid message'
if UPSTREAM=5.2.9.33055 ./scripts/release.sh --ci; then exit 1; fi
[[ $(git --git-dir="$tmp/remote.git" rev-parse main) == "$released" ]]
echo "Release tests passed."
