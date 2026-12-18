#!/usr/bin/env bash

set -euo pipefail

cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
repo=uataru/bcompare5-flake
nix_cmd=(nix --extra-experimental-features 'nix-command flakes')
usage="Usage: $0 [--dry-run | --local | --retry]"

fail() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

check_tree() {
  local status
  [[ $(git branch --show-current) == main ]] || fail "Switch to main first."
  status=$(git status --porcelain --ignore-submodules=none)
  [[ -z "$status" ]] || fail "Commit or stash changes first."
  [[ $(git rev-parse --is-shallow-repository) == false ]] || fail "Fetch full history and tags first."
  [[ $(git rev-parse HEAD) == "$head" ]] || fail "HEAD changed. Preview the release again."
}

latest_tag() {
  git tag --list --sort=-version:refname |
    awk '/^v[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ && !found {print; found=1}'
}

# Backticks in the release notes are Markdown code spans.
# shellcheck disable=SC2016
release_notes() {
  printf 'This flake packages Beyond Compare %s for `x86_64-linux`.\n' "$version"
  awk '/^## Unreleased$/ {draft=1; next} /^## / {exit} draft {print}' CHANGELOG.md
  if [[ -n "$previous" ]]; then
    cog -q changelog "$previous..$head" |
      awk '/^## Unreleased/ {next} /^#### / {print ""} NF' || return 1
  fi
  printf '\nRun this release with `nix run github:%s/%s`.\n' "$repo" "$tag"
  if [[ -n "$previous" ]]; then
    printf '\n[Full diff](https://github.com/%s/compare/%s...%s)\n' "$repo" "$previous" "$tag"
  fi
}

create_tag() (
  local tmp
  tmp=$(mktemp CHANGELOG.md.XXXXXX)
  trap 'rm -f -- "$tmp"' EXIT
  {
    printf '# Changelog\n\n## Unreleased\n\n## %s - %s\n\n%s\n' "$tag" "$(date -u +%F)" "$notes"
    sed -n '/^## v[0-9]/,$p' CHANGELOG.md | sed '1s/^/\n/'
  } >"$tmp"
  chmod 644 "$tmp"
  mv -- "$tmp" CHANGELOG.md
  git commit --only -m "chore(release): $tag" -- CHANGELOG.md
  git tag -a "$tag" --cleanup=whitespace -m "$notes"
)

check_remote() {
  case "$(git remote get-url --push origin)" in
  "git@github.com:$repo.git" | "https://github.com/$repo.git" | "ssh://git@github.com/$repo.git") ;;
  *) fail "Check the push URL of origin." ;;
  esac
  [[ $(gh repo view --json nameWithOwner --jq .nameWithOwner) == "$repo" ]] || fail "Unexpected GitHub repository."
  git fetch --tags origin main
  git merge-base --is-ancestor FETCH_HEAD HEAD || fail "Integrate origin/main first."
  [[ $(latest_tag) == "$previous" ]] || fail "Tags changed. Preview again."
}

mode=${1:-}
(($# <= 1)) || fail "$usage"
case "$mode" in
-h | --help)
  echo "$usage"
  echo "  --dry-run  Preview the Beyond Compare version and release notes."
  echo "  --local    Create the changelog commit and annotated tag locally."
  echo "  --retry    Publish the existing annotated tag at HEAD."
  exit 0
  ;;
"" | --dry-run | --local | --retry) ;;
*) fail "$usage" ;;
esac

head=$(git rev-parse HEAD)
check_tree
version=$("${nix_cmd[@]}" eval --no-update-lock-file --raw .#packages.x86_64-linux.bcompare5.version)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Unexpected Beyond Compare version: $version"
tag="v$version"
previous=$(latest_tag)
if [[ "$mode" == --retry ]]; then
  [[ "$tag" == "$previous" && $(git cat-file -t "refs/tags/$tag") == tag ]] || fail "Expected an annotated $tag tag."
  [[ $(git rev-parse "refs/tags/$tag^{}") == "$head" ]] || fail "$tag must point to HEAD."
  notes=$(git tag --list "$tag" --format='%(contents)')
elif [[ "$tag" == "$previous" ]]; then
  echo "No release needed. $tag already exists."
  exit 0
else
  if [[ -n "$previous" ]]; then
    printf '%s\n' "$previous" "$tag" | sort -VC || fail "$tag is older than $previous."
    git merge-base --is-ancestor "$previous" "$head" || fail "$previous must be an ancestor of HEAD."
    cog -q check "$previous..$head"
  fi
  [[ $(grep -m1 '^## ' CHANGELOG.md) == '## Unreleased' ]] || fail "Start CHANGELOG.md with an Unreleased section."
  notes=$(release_notes | cat -s)
fi
[[ -n "$notes" ]] || fail "Missing release notes."
printf '## %s\n\n%s\n' "$tag" "$notes"
if [[ "$mode" == --dry-run ]]; then exit 0; fi

if [[ "$mode" == --local ]]; then
  printf '\nCommit the changelog and tag %s locally? [y/N] ' "$tag"
else
  printf '\nPush main and %s to %s and create a GitHub release? [y/N] ' "$tag" "$repo"
fi
read -r answer || answer=""
case "${answer,,}" in
y | yes) ;;
*)
  echo "Cancelled."; exit 0
  ;;
esac

if [[ "$mode" != --local ]]; then check_remote; fi
"${nix_cmd[@]}" flake check --no-update-lock-file
"${nix_cmd[@]}" build --no-update-lock-file --no-link .#bcompare5
check_tree
if [[ "$mode" != --retry ]]; then create_tag; fi
if [[ "$mode" != --local ]]; then
  git push --atomic origin HEAD:refs/heads/main "refs/tags/$tag"
  gh release create "$tag" --verify-tag --title "$tag" --notes-from-tag
fi
