#!/usr/bin/env bash
# Publish a GitHub release for every app whose current version has none yet.
#
# Per app folder (one with config.yaml): tag "<slug>-v<version>" on the
# checked-out tip of main, with that version's CHANGELOG.md entry as the
# release notes, marked as the latest release.
#
# Why the tip and not the commit that set the version: GITHUB_TOKEN can't
# create a tag on a commit whose .github/workflows differ from the default
# branch (that needs the `workflows` permission, which GITHUB_TOKEN never
# gets); the API answers "403 Resource not accessible by integration". The
# tip ships the same app: CI's version check fails any change to shipped
# files that doesn't bump the version.
# Does nothing for an app whose tag or release already exists, so it is safe
# to run on every push and by hand (workflow_dispatch) for the first release.
#
# Runs in .github/workflows/release.yml. Environment:
#   GH_TOKEN  token for the GitHub API (contents: write)
#   REPO      owner/name
#   DRY_RUN   if "true", print what would be released, create nothing
set -euo pipefail

: "${REPO:?}"
DRY_RUN=${DRY_RUN:-false}

# changelog_entry <changelog> <version>: the lines under "## <version>", up to
# the next "## " heading, without leading and trailing blank lines.
changelog_entry() {
  awk -v want="## $2" '
    $0 == want { found = 1; next }
    found && /^## / { exit }
    found { print }
  ' "$1" | sed -e '/./,$!d' | sed -e ':a' -e '/^\n*$/{$d;N;ba' -e '}'
}

released=0
for config in */config.yaml; do
  app=${config%/config.yaml}
  version=$(sed -n 's/^version: *"\{0,1\}\([^"]*\)"\{0,1\} *$/\1/p' "${config}" | head -n 1)
  name=$(sed -n 's/^name: *"\{0,1\}\([^"]*\)"\{0,1\} *$/\1/p' "${config}" | head -n 1)
  tag="${app}-v${version}"

  if git rev-parse -q --verify "refs/tags/${tag}" >/dev/null \
    || git ls-remote --exit-code --tags origin "refs/tags/${tag}" >/dev/null 2>&1; then
    echo "${app}: tag ${tag} exists; nothing to do."
    continue
  fi
  if gh release view "${tag}" --repo "${REPO}" >/dev/null 2>&1; then
    echo "${app}: release ${tag} exists; nothing to do."
    continue
  fi

  notes=$(changelog_entry "${app}/CHANGELOG.md" "${version}")
  if [[ -z "${notes}" ]]; then
    echo "${app}: no '## ${version}' entry in ${app}/CHANGELOG.md; not releasing." >&2
    exit 1
  fi
  # The checked-out tip of main (see the header for why).
  target=$(git rev-parse HEAD)

  echo "${app}: releasing ${tag} at ${target:0:12}"
  if [[ "${DRY_RUN}" == true ]]; then
    printf '%s\n' "--- notes for ${tag} ---" "${notes}" "---"
    continue
  fi
  gh release create "${tag}" --repo "${REPO}" --target "${target}" \
    --title "${name} ${version}" --notes "${notes}" --latest
  released=$((released + 1))
done

echo "Released ${released} app version(s)."
