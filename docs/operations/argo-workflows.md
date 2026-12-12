# Argo Workflows

[한국어](argo-workflows-ko.md)

Argo Workflows runs as a manual pilot with two Applications:

- [`argo-workflows.yaml`](../../clusters/r4spi/apps/argo-workflows.yaml): the
  control plane
- [`argo-workflows-workflow-01.yaml`](../../clusters/r4spi/apps/argo-workflows-workflow-01.yaml):
  the data plane

Tracking issues: [#466](https://github.com/jyje/cluster/issues/466),
[#475](https://github.com/jyje/cluster/issues/475).

## Overview

| Item | Value |
| --- | --- |
| Address | <https://workflows.app.jyje.online> |
| Control plane namespace | `argo-workflows` (controller, server, ingress, OAuth client) |
| Data plane namespace | `workflow-01` (workflow Pods, sign-in rules, S3 account, quota) |
| Sign-in | authentik only, `AuthentikAdmin` and `ClusterAdmin` |
| Artifacts and logs | bucket `argo-workflows` of the [S3 gateway](versitygw.md) |
| Workflow ServiceAccount | `argo-workflow` (set by default) |

The chart runs with `singleNamespace: true`. Anyone who may submit a workflow can
mount a Secret of that namespace, so keep submission to administrators.

By default workflow containers get no ServiceAccount token. The executor
containers mount the token of `argo-workflow`. A workflow can override this
default, so review what you submit.

The ClusterWorkflowTemplate CRD must stay installed
(`controller.clusterWorkflowTemplates.enabled`). Without it the controller and the
server never become ready.

## Namespaces

The chart runs with `singleNamespace: true`, and the controller and the server get
`--managed-namespace workflow-01`. Workflows in any other namespace are ignored.
Anyone who may submit a workflow can mount a Secret of `workflow-01`, so keep
submission to administrators.

The chart creates Roles only in its own namespace. The data plane Application
declares the Roles that the controller, the server, the administrator and the
workflow Pods need in `workflow-01`. At every chart update, render the chart and
compare its Roles with these.

With `--managed-namespace` the server looks up the sign-in ServiceAccounts
(`workflows.argoproj.io/rbac-rule`) and their token Secrets in `workflow-01`, so
`argo-admin` lives in the data plane Application.

## Limits

| Limit | Value |
| --- | --- |
| Workflows running at once | 4 |
| Pods per workflow at once | 2 |
| Pods in `workflow-01` | 10 |
| Run time of a workflow | 1 hour |
| Successful Pods | deleted at once |
| Finished workflows | success 1 day, failure 7 days |
| Container defaults | 50m CPU and 128Mi, memory limit 512Mi |

Do not schedule frequent or high volume workflows. Every workflow writes to the
cluster datastore, and the storage is slow for small files.

## Run a sample

Submit this from the UI (namespace `workflow-01`). It writes an artifact and a log.

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata:
  generateName: sample-
spec:
  entrypoint: main
  templates:
    - name: main
      container:
        image: busybox:1.37.0
        command: [sh, -c]
        args: ["echo hello | tee /tmp/hello.txt"]
      outputs:
        artifacts:
          - name: hello
            path: /tmp/hello.txt
```

## Pause and resume

To pause, set `replicas: 0` under `controller` in
[`argo-workflows.yaml`](../../clusters/r4spi/apps/argo-workflows.yaml) and merge.
Only the controller stops. The server, the stored logs and artifacts, and the
data plane stay as they are. Running workflows do not advance while the
controller is down, and a workflow that passes its deadline in that time fails.

To resume, remove that line and merge. Wait until the `apps` Application shows
the new revision, then let `argo-workflows` sync. Then run the
[smoke test](examples/argo-workflows-smoke-test.yaml) and check that both steps
succeed.

Do not comment out a whole Application file to pause. The diff then covers the
entire file, and the restore does too, which hides what really changed. To remove
an Application for good, follow [application-removal.md](application-removal.md).

## Stored objects are not cleaned up

Deleting a workflow, by hand or by its lifetime, does not delete its logs and
artifacts in the bucket. After that the UI cannot show them. There is no workflow
archive database. Check the size of the bucket now and then and remove old
prefixes with an S3 client and the account of the bucket.

## Change a secret

All values are SealedSecrets (see
[introduction.md](../introduction.md#secrets)).

- **OAuth client secret:** reseal the blueprint
  `authentik-argo-workflows-oidc` in `authentik.yaml` and `argo-server-sso` in
  `argo-workflows.yaml` with the same value.
- **S3 secret key:** reseal `argo-workflows-s3` in `argo-workflows-workflow-01.yaml` and
  `versitygw-argo-workflows` in `versitygw.yaml` with the same value. Then check
  the log of the `versitygw-accounts` Job. If it ran before the new Secret
  arrived, sync the `versitygw` Application again.

## Verify

```bash
kubectl -n argocd get application argo-workflows argo-workflows-workflow-01
```

```bash
kubectl -n argo-workflows get pods,ingress,certificate
```

```bash
kubectl -n workflow-01 get pods,workflows,resourcequota
```

After a change, sign in, run the sample and open its log and artifact.
The [smoke test](examples/argo-workflows-smoke-test.yaml) also checks that an
artifact saved by one step can be read by the next.
