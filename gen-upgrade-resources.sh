#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Generate YAML to paste into the OpenShift console for an explicit upgrade
# on a cluster that cannot reach the update graph or signature store.
# Run on any machine with internet access. Needs curl, jq, base64.
# Usage: gen-upgrade-resources.sh VERSION [CHANNEL]
set -euo pipefail

version="${1:?usage: $0 VERSION [CHANNEL]}"
channel="${2:-stable-${version%.*}}"
mirror="https://mirror.openshift.com/pub/openshift-v4/signatures/openshift/release"

image="$(curl -fsS -H 'Accept: application/json' \
  "https://api.openshift.com/api/upgrades_info/v1/graph?channel=${channel}&arch=amd64" |
  jq -r --arg v "${version}" '.nodes[] | select(.version == $v) | .payload')"
if [[ -z "${image}" ]]; then
  echo "ERROR: ${version} not found in channel ${channel}" >&2
  exit 1
fi
digest="${image#*@sha256:}"

out_cm="release-signature-${version}.yaml"
out_cv="clusterversion-desiredUpdate-${version}.yaml"

{
  cat <<YAML
apiVersion: v1
kind: ConfigMap
metadata:
  name: release-image-${version}
  namespace: openshift-config-managed
  labels:
    release.openshift.io/verification-signatures: ""
binaryData:
YAML
  n=1
  while sig="$(curl -fs "${mirror}/sha256=${digest}/signature-${n}" | base64 -w0)" && [[ -n "${sig}" ]]; do
    echo "  sha256-${digest}-${n}: ${sig}"
    n=$((n + 1))
  done
  if (( n == 1 )); then
    echo "ERROR: no signatures found for sha256:${digest}" >&2
    exit 1
  fi
} > "${out_cm}"

cat > "${out_cv}" <<YAML
# Add under the existing spec: of ClusterVersion "version" (keep all other fields)
  desiredUpdate:
    version: ${version}
    image: ${image}
YAML

echo "Release image: ${image}" >&2
echo "Signatures:    $((n - 1))" >&2
echo "Wrote:         ${out_cm} (Import YAML, then Create)" >&2
echo "Wrote:         ${out_cv} (merge into ClusterVersion YAML, then Save)" >&2
