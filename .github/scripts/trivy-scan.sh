#!/usr/bin/env bash
# Report-only Trivy scan of one app: the built image (vulnerabilities and
# secrets) and its Dockerfile (misconfigurations). Findings go to the job
# summary; they never fail the build.
#
# Trivy is installed from its immutable GitHub release and checked against a
# pinned SHA-256 (TRIVY_VERSION / TRIVY_SHA256, set in ci.yml). Don't replace
# this with trivy-action or setup-trivy (CVE-2026-33634).
#
# Usage: trivy-scan.sh <app-dir> <image>
set -euo pipefail

app=${1:?app directory}
image=${2:?image tag}
version=${TRIVY_VERSION:?TRIVY_VERSION}
sha256=${TRIVY_SHA256:?TRIVY_SHA256}
summary=${GITHUB_STEP_SUMMARY:-/dev/stdout}

dir=$(mktemp -d)
tarball="trivy_${version}_Linux-64bit.tar.gz"
curl -fsSL --retry 3 -o "${dir}/${tarball}" \
  "https://github.com/aquasecurity/trivy/releases/download/v${version}/${tarball}"
echo "${sha256}  ${dir}/${tarball}" | sha256sum --check --strict
tar -xzf "${dir}/${tarball}" -C "${dir}" trivy
trivy="${dir}/trivy"
"${trivy}" --version

report() {
  local title=$1 output
  shift
  output=$("${trivy}" "$@" 2>&1) || output="trivy failed (exit $?):"$'\n'"${output}"
  {
    echo "### ${title}"
    echo
    echo '```'
    echo "${output}"
    echo '```'
  } >> "${summary}"
  echo "${output}"
}

report "Trivy image scan: ${app} (HIGH, CRITICAL)" \
  image --quiet --exit-code 0 --severity HIGH,CRITICAL --ignore-unfixed "${image}"
report "Trivy Dockerfile scan: ${app}" \
  config --quiet --exit-code 0 "${app}/Dockerfile"
