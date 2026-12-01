# Removing an application

How to take a deployment down while keeping its data volumes.

## Why some steps are manual

The root Application `apps` syncs automatically but does not prune, and some child Applications have no resources finalizer. Deleting a manifest from Git therefore leaves the child Application and its workloads running. Do not run a prune sync on `apps`, because it would also act on unrelated drift.

## Steps

1. Check the reclaim policy of every volume the application uses. Continue only when it is `Retain`. Otherwise change the plan first, so that a backup volume survives.

   ```bash
   kubectl get pv -o custom-columns=NAME:.metadata.name,POLICY:.spec.persistentVolumeReclaimPolicy,NS:.spec.claimRef.namespace,CLAIM:.spec.claimRef.name
   ```

2. Merge a pull request that removes the Application manifest and every reference to it (ignore rules, gateway patches, dashboard cards, chart catalog entry).
3. Wait until `apps` has picked up the merged revision.
4. Delete each child Application on its own. Without a finalizer this removes only the Argo CD object.

   ```bash
   kubectl -n argocd delete application <name>
   ```

5. Delete objects that live outside the application namespace, for example an `ImageUpdater` in `argocd`.
6. Delete the application namespace. This removes workloads, claims, Secrets and certificates. Volumes with `Retain` stay as `Released`.

   ```bash
   kubectl delete namespace <namespace>
   ```

7. Confirm that the volumes still exist and that `apps` is healthy.

Do not delete the `Released` PersistentVolume objects. They record where the data is.

## Using a retained volume again

A `Released` volume cannot be bound until its old claim reference is cleared. That is a manual change to a live object, so agree on it and record it first. Then create a claim that names the volume in `spec.volumeName`. Sealed secrets from Git history work only while the sealed-secrets controller keeps the same keys.

## Record

| Date | Application | Retained volumes (claim) |
| :-- | :-- | :-- |
| 2026-12-01 | `open-attendee-dev`, `open-attendee-stg`, `open-attendee-prd` | `open-attendee-dev-data`, `open-attendee-stg-data`, `open-attendee-prd-data` |
| 2026-12-01 | `n8n` | `n8n`, `n8n-backup`, `n8n-rehearsal-data` (already released) |

For `n8n`, the database and the encryption key are both in the volume of claim `n8n`.
