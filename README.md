# ocp-gen-upgrade-resources-hack

Generate YAML that you can paste into the OpenShift web console to start an
explicit upgrade on a cluster that cannot reach the OpenShift update graph
(`api.openshift.com`) or the release signature store (`mirror.openshift.com`).

This is useful when you have console access only (no `oc` CLI), so
`oc adm upgrade --to-image` and `oc adm release mirror` are not available.

## Requirements

Run the script on any machine with internet access (not the cluster). It needs:

- `bash`
- `curl`
- `jq`
- `base64` (GNU coreutils)

## Usage

```bash
./gen-upgrade-resources.sh VERSION [CHANNEL]
```

`CHANNEL` defaults to `stable-X.Y` for the given version. For example:

```bash
./gen-upgrade-resources.sh 4.20.49
```

The script looks up the release image digest for `VERSION` in the public
update graph, downloads every available release signature for that digest, and
writes two files:

- `release-signature-VERSION.yaml`: a ConfigMap in `openshift-config-managed`
  labelled `release.openshift.io/verification-signatures`, which the cluster
  version operator uses to verify the release image offline.
- `clusterversion-desiredUpdate-VERSION.yaml`: the `desiredUpdate` block to add
  to the `ClusterVersion` resource.

It exits with an error if the version is not in the channel or no signature is
found.

## Applying in the console

1. Click **+** (Import YAML) at the top right, paste
   `release-signature-VERSION.yaml`, and click **Create**. This needs
   cluster-admin.
2. Go to **Administration > Cluster Settings**, open the ClusterVersion details,
   and select the **YAML** tab. Add the `desiredUpdate` block under the existing
   `spec:`, keeping all other fields unchanged, and click **Save**. If the
   console reports a conflict, reload and add it again.
3. Watch `status.conditions` on ClusterVersion:
   - `ReleaseAccepted=True` then `Progressing=True`: the upgrade is running.
   - `ReleaseAccepted=False` mentioning signature verification: check step 1.
   - Image pull errors on the `version-*` pod in `openshift-cluster-version`:
     check mirroring and sigstore (see below).

## Caveats

- Check that the target version is a supported update path from the current
  version in the update graph before you start.
- Do not set `force: true`. It skips signature verification and upgradeable
  checks.
- If the cluster pulls release images through a mirror (ImageDigestMirrorSet),
  confirm the target release is present in that mirror.
- If `ClusterImagePolicy` resources exist, image pulls also require sigstore
  signatures to be available from the mirror. This script does not handle
  sigstore signatures.
- Check Cluster Settings for any `Upgradeable=False` condition before starting.

## Licence

Apache License 2.0. See [LICENSE](LICENSE).
