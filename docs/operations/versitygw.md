# VersityGW runbook

[한국어](versitygw-ko.md)

[VersityGW](https://github.com/versity/versitygw) serves a POSIX volume over the S3 API. It stores buckets as directories and objects as plain files, and needs no database. Rollout issue: #462.

## Overview

| Part | Choice |
| :-- | :-- |
| Namespace, Argo CD project | `versitygw`, `ai` |
| Chart | `helm/versity/versitygw-0.4.13` (official, one local patch: the standard `extraResources` key) |
| Image | `ghcr.io/versity/versitygw:v1.11.0` (the chart default is `latest`, so the Application pins it) |
| Replicas | one, `Recreate` strategy |
| Storage | `subdir-usb` volume `versitygw-data`, 50Gi requested (NFS does not enforce the size) |
| Endpoint | `http://versitygw.versitygw.svc:7070`, cluster internal only |
| Region, addressing | `us-east-1`, path style |
| Credentials | Secret `versitygw-root`, from a SealedSecret in the Application |
| Accounts | internal IAM, kept in the `iam` directory of the data volume, see [Accounts](#accounts) (#466) |

The ingress, the admin API and the web UI are off.

## Using it

Point an S3 client at the endpoint above and enable path-style addressing. The root keys are in the Secret `versitygw-root` (`rootAccessKeyId`, `rootSecretAccessKey`). Keep them for administration. Give each application its own account and bucket before connecting it.

## Accounts

The `PostSync` Job `versitygw-accounts` creates every application account and its bucket, so nothing is created by hand. The admin API shares the S3 port.

| Account | Role | Bucket | Secret key |
| :-- | :-- | :-- | :-- |
| `argo-workflows` | `user` (cannot create buckets) | `argo-workflows` | Secret `versitygw-argo-workflows`, key `secretKey` |

To add an account, seal its secret key in the Application, add an `ensure` line and the matching environment variable to the Job, merge, then sync the Application by hand. Argo CD does not start a hook for a change that only touches the Job.

## Verification

1. The Application is Synced and Healthy, and the Pod is Ready. The gateway checks extended attribute support at startup and exits if the volume cannot store metadata.
2. Create a bucket, upload a small object and a large one (multipart), download both, compare checksums, then delete them.
3. Restart the Pod through Argo CD and confirm that the data is still there.

## Operations

- **Upgrade:** vendor the new chart, then change `path` and `image.tag` together. The tag does not follow the chart.
- **Rotate the root keys:** seal new values for the name `versitygw-root` in the namespace `versitygw`, merge, then restart the Pod. The Pod does not reload a changed Secret by itself.
- **Extended attribute check fails:** set `gateway.backend.sidecarDir` to keep metadata in a separate directory on durable storage. This needs a second volume mount.

## Limits

This is one replica on one disk. It is not a backup target. If the disk or the node that exports it fails, the gateway and its data are unavailable.
