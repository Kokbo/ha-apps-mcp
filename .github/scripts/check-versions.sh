#!/usr/bin/env bash
# Version and changelog check for pull requests.
#
# Home Assistant only offers an app update when `version` in its config.yaml
# changes. For every app folder this PR touches:
#   - files that ship (anything except *.md, icon.png, logo.png and
#     translations/) changed, but `version` didn't  -> fail
#     (Renovate PRs are exempt: a post-merge job bumps their version)
#   - `version` changed, but it isn't a higher X.Y.Z  -> fail
#   - `version` changed, but CHANGELOG.md has no "## <version>" entry -> fail
#   - package.json "version" differs from config.yaml  -> fail
#
# Usage: check-versions.sh <base-commit>
# Environment: HEAD_REF (the PR's head branch, e.g. renovate/foo)

# is_higher and version_at are used as conditions on purpose.
# shellcheck disable=SC2310
set -euo pipefail

base=${1:?base commit}
head_ref=${HEAD_REF:-}

# shellcheck source=.github/scripts/annotate.sh
. "$(dirname "$0")/annotate.sh"

errors=0
error() {
  annotate_error "version check: $1" "$2"
  echo "FAIL: $1: $2" >&2
  errors=$((errors + 1))
}

# version_at <rev> <app>: the version in <app>/config.yaml at <rev>, or "".
version_at() {
  local yaml
  yaml=$(git show "$1:$2/config.yaml" 2>/dev/null) || return 0
  sed -n 's/^version: *"\{0,1\}\([^"]*\)"\{0,1\} *$/\1/p' <<<"${yaml}" | head -n 1
}

# is_higher <new> <old>: true if <new> is a higher X.Y.Z than <old>.
is_higher() {
  local highest
  highest=$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n 1)
  [[ "$1" != "$2" && "${highest}" == "$1" ]]
}

changed=$(git diff --name-only "${base}...HEAD")
mapfile -t apps < <(sed -n 's#^\([^/]*\)/.*#\1#p' <<<"${changed}" | sort -u || true)

checked=0
for app in "${apps[@]}"; do
  [[ -f "${app}/config.yaml" ]] || continue
  checked=$((checked + 1))
  errors_before=${errors}

  shipped=$(grep "^${app}/" <<<"${changed}" \
    | grep -vE "\.md$|^${app}/(icon|logo)\.png$|^${app}/translations/" || true)
  old=$(version_at "${base}" "${app}")
  new=$(version_at HEAD "${app}")

  if [[ ! "${new}" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    error "${app}" "version '${new}' in config.yaml is not X.Y.Z"
    continue
  fi

  if [[ -f "${app}/package.json" ]]; then
    pkg=$(jq -r '.version // ""' "${app}/package.json")
    if [[ "${pkg}" != "${new}" ]]; then
      error "${app}" "package.json version '${pkg}' differs from config.yaml version '${new}'"
    fi
  fi

  if [[ "${new}" == "${old}" ]]; then
    if [[ -z "${shipped}" ]]; then
      echo "ok: ${app}: docs only, no version bump needed"
    elif [[ "${head_ref}" == renovate/* ]]; then
      echo "ok: ${app}: Renovate PR; the version is bumped after merge"
    else
      shipped_list=$(tr '\n' ' ' <<<"${shipped}")
      error "${app}" "files that ship changed, but version is still ${new}. Bump it in config.yaml (and package.json) and add a '## <version>' entry to CHANGELOG.md. Changed: ${shipped_list}"
    fi
    continue
  fi

  if [[ -n "${old}" ]] && ! is_higher "${new}" "${old}"; then
    error "${app}" "version ${new} is not higher than ${old}"
  fi
  if ! grep -qxF "## ${new}" "${app}/CHANGELOG.md" 2>/dev/null; then
    error "${app}" "version changed to ${new}, but ${app}/CHANGELOG.md has no '## ${new}' entry"
  elif [[ "${errors}" -eq "${errors_before}" ]]; then
    echo "ok: ${app}: ${old:-new app} -> ${new}, with changelog entry"
  fi
done

[[ "${checked}" -gt 0 ]] || echo "No app folders changed."
if [[ "${errors}" -gt 0 ]]; then
  echo "${errors} version check error(s)." >&2
  exit 1
fi
