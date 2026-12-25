# pifanctl: node temperatures and fan control

[English](pifanctl.md) | [한국어](pifanctl-ko.md)

## Overview

[pifanctl](https://github.com/jyje/pifanctl) controls the PWM fan of the
cluster and records the temperature of every node. It is declared in
`clusters/r4spi/apps/pifanctl-v1-staging.yaml`, which uses the operator chart
from the pifanctl repository at a pinned release commit.

| Part | Where | What it does |
| --- | --- | --- |
| Operator | Deployment in `pifanctl` | Turns the `Fan` and `CoolingZone` resources into worker plans |
| Agent | DaemonSet in `pifanctl-workers`, on every node | Publishes `pifanctl_temperature_celsius{node,zone,type}` |
| Worker | Deployment in `pifanctl-workers`, on the node that has the fan | Drives the fan from the hottest node of its zone and reads the tachometer |
| Prometheus | `observability` | Keeps the temperatures (30 days) |
| Dashboard, alerts | Grafana, Prometheus | See Monitoring below |

If the worker loses the temperature of a zone member, or stops, the fan runs at
full speed.

The legacy `pifanctl` Application (chart 0.x) was retired after the v1 chart took
over the dashboard and alerts. Sections marked as history below describe it.

## Monitoring

The v1 operator chart ships the dashboard and the alerts. They are enabled under `monitoring` in `clusters/r4spi/apps/pifanctl-v1-staging.yaml`. The dashboard is `Hardware / pifanctl v1: temperature and fans`.

| Alert | Fires when |
| --- | --- |
| `PifanctlNodeHot`, `PifanctlNodeCritical` | a node is above 75 °C for 10 minutes, or above 82 °C for 2 minutes |
| `PifanctlTemperatureMissing` | no node temperature arrives for 10 minutes |
| `PifanctlAgentDown` | a temperature agent is not scraped for 5 minutes |
| `PifanctlFanNotReady` | the fan worker reports unhealthy regulation for 5 minutes |
| `PifanctlFanStalled` | duty is requested and the tachometer reads 0 RPM for 5 minutes |
| `PifanctlTachometerUnavailable` | the tachometer gives no reading for 10 minutes |
| `PifanctlFanMissing`, `PifanctlWorkerMissing` | one fan, or every fan worker, stops reporting for 5 minutes |

A stopped fan makes the worker report 0 RPM and `pifanctl_worker_fan_tachometer_ready` 0 at the same time. Do not require a ready tachometer in a stall alert: that condition can never be true.

When a component moves to another chart, move its dashboard and alerts in the same change. Then check that every query returns data and that each alert can fire.

## Day-to-day

- **Is the fan following the cluster?** `kubectl get fans,coolingzones` should
  show Ready. The dashboard shows the duty next to the zone temperature.
- **Add a node with a fan.** Add a `Fan` and a `CoolingZone` to `extraResources`
  in `pifanctl-v1-staging.yaml`.
- **Tune the curve.** Edit the control settings of the `Fan` in the same file.
- **Upgrade.** Move `targetRevision` to the release commit and the image tag to
  the same version.

## Retention

Prometheus keeps 30 days with a 18 GB size cap (`lgtm-prometheus.yaml`). The
TSDB held about 4 GB for 7 days, so 30 days is roughly 17 GB. The cap sits just
under the 20Gi volume request, so a larger-than-expected TSDB drops its oldest
blocks instead of filling the disk. The agents add a few hundred kilobytes per
month, so the budget is decided by the other workloads. For history beyond 30
days, send the recording rule `pifanctl:node_temperature_max_celsius:max` to a
long-term store.

## Rollout: replacing the hand-applied Deployment (history)

Before this was declared in git, pifanctl ran as a Deployment applied by hand
(`kubectl apply` of the upstream manifest, then edited in place) in the
`pifanctl` namespace. That Deployment is not owned by Argo CD, so Argo CD will
not remove it.

**Why this step is manual.** Argo CD never prunes objects it did not create. The
old Deployment and the new controller would both drive the same fan pin, so the
old one has to go, and a one-time deletion of an object that git never described
cannot be expressed in git.

**Prerequisites** (in this order):

1. The pifanctl pull request is merged, so `ghcr.io/jyje/pifanctl:v<appVersion>`
   exists and the chart is published.
2. The cluster pull request is merged and the `pifanctl` Application has synced.
   Check that the agent pods are running on every node.

**Steps.**

```sh
# 1. Record what is running now, for rollback.
kubectl get deployment pifanctl -n pifanctl -o yaml > pifanctl-legacy-deployment.yaml

# 2. Remove the legacy controller so only one process drives the pin.
kubectl delete deployment pifanctl -n pifanctl

# 3. The new controller (DaemonSet pifanctl-controller-default) takes over.
kubectl get pods -n pifanctl -o wide
kubectl logs -n pifanctl -l app.kubernetes.io/component=controller --tail=20
```

**Verify.** The controller log shows every node's temperature and the node it
follows (marked with `*`), the dashboard has data for every node, and
`pifanctl_fan_duty_percent` is reported:

```
Duty: 86.3%, Temperature: 70.5°C, Following: raspi-51, Source: prometheus, Nodes: raspi-51=70.5* raspi-41=52.1 raspi-50=51.8 raspi-40=49.2
```

**Rollback.** Delete the DaemonSet's controller (set
`controllers.default.enabled: false` in git) and `kubectl apply -f` the file
saved in step 1. The agents can stay.

## Rolled out (history)

Rolled out on 2026-10-01. The hand-applied Deployment was removed after the
`pifanctl` Application synced, and the controller has driven the fan from the
cluster maximum since. Two things only a real board showed:

- **The controller needs root.** The image runs as a non-root user, but
  `RPi.GPIO` maps `/dev/mem`. As a non-root user the controller crash-loops with
  `No access to /dev/mem`. Chart 0.1.2 runs it as root by default.
- **A group's `nodeSelector` is used as written.** Chart 0.1.0 merged it with
  its own default label, which matched no node and left the DaemonSet with no
  pods and no error. Fixed in 0.1.1.

## CI runners (ARC)

The `r4spi-microk8s` runner scale set serves the pifanctl repository. After
upgrading the ARC controller and scale set (0.14.2 to 0.15.0), the
`AutoscalingRunnerSet` was gone and the Application stayed `OutOfSync`, because
the scale set Application has no `selfHeal`. Syncing the Application once
restored it and the listener came back. After any ARC upgrade, check
`kubectl get autoscalingrunnersets -n arc-system`, sync the scale set
Application if it is empty, and run one workflow to see a runner pick it up.

## Pausing for a trial, and recovering (history)

A trial that drives the same fan (for example a new controller from a branch)
must not run next to this one: two controllers on one pin fight over it. Pausing
this release has two traps.

- **Freeze the Application, do not just scale it.** `argocd.argoproj.io/skip-reconcile=true`
  stops Argo CD from touching it, but then it keeps showing `Synced` and
  `Healthy` while nothing is running. Look at the DaemonSets, not at the badge.
- **A key added by hand to a DaemonSet cannot be removed by Argo CD.** A
  `nodeSelector` entry added with `kubectl patch` is owned by another field
  manager, so a sync restores the image but leaves the entry, and the pods stay
  at zero.

**Why recovery is manual.** The paused state and the trial were applied outside
git, so there is nothing in git to converge from. Before undoing anything, look
for another Application that drives the fan
(`kubectl get applications -n argocd | grep -i pifan`, and a privileged pod on
the fan node). Removing the freeze while a trial still runs would start a second
controller on the pin.

**Steps, once the trial is finished or abandoned.**

```sh
# 1. Remove the trial. A hand-made Application has no finalizer, so delete its
#    custom resources first (the operator clears its own finalizers), then the
#    namespace, then its cluster-scoped objects. Leave the Grafana CRDs alone.
kubectl delete application <trial-app> -n argocd
kubectl delete <trial-custom-resources> --all -A
kubectl delete namespace <trial-namespace>
kubectl delete crd <trial-crds>
kubectl delete clusterrole,clusterrolebinding <trial-rbac>

# 2. Unfreeze this release and recreate the DaemonSets from git.
kubectl annotate application pifanctl -n argocd argocd.argoproj.io/skip-reconcile-
kubectl delete ds pifanctl-agent pifanctl-controller-default -n pifanctl
kubectl patch application pifanctl -n argocd --type merge -p '{"operation":{"sync":{}}}'
```

Argo CD does not recreate deleted objects on its own for a revision it has
already synced, hence the explicit sync. The `PrometheusRule` and
`GrafanaDashboard` are shared by name with a trial that reuses this chart, and
the Application reports a `SharedResourceWarning` while both exist; they come
back to this release after the trial is removed.

**Verify.** All agents and the controller are `Running` with the image from git,
the controller log follows the hottest node, `up` is 1 for every `pifanctl-*`
target, and no `Pifanctl*` alert fires.

## Alpha.6 CRD migration acceptance window

The `pifanctl-v1-staging` Application pins operator chart 0.1.0-alpha.6 at
`e04f73b53e52050a31da274723a8d4b2ca8e61a1` and the Python 3.12
compatibility image `ghcr.io/jyje/pifanctl-issue:cbc8958-py312`. Its verified
image digest is
`sha256:774e8355d08ba18bcca660c4045d7dfc8f3ed25e77661c305f97c97ea387f49f`.
The default Python 3.14 image is not substituted during this trial: this
cluster's legacy CA profile requires the verified Python 3.12 client.

Automatic synchronization was disabled during this acceptance window.
The initial preparation merge alone did not start the candidate worker. Preserve
the existing alpha.3 image, Application, CRDs, resource UIDs/specs/finalizers
and runtime snapshot before proceeding. The v0 rollback archive must also
pass its checksum inventory.

1. With the alpha.3 worker still regulating, explicitly apply the dual-version
   CRDs, rewrite every resource to v1, verify the complete inventory, and only
   then clear the alpha storage history. Exercise the reverse rewrite and
   restore the archived alpha-only definitions. Verify the original worker
   UID and uninterrupted healthy telemetry. Do not delete a CRD or finalizer.
2. Promote storage again, then manually synchronize the exact candidate
   Application source. Keep the same operator identity, Node UID and PWM
   channel. Worker replacement uses Recreate and the shared host lock.
3. Verify source-matched Argo success, one worker, fresh four-member telemetry,
   readiness, image identity and requested duty. Exercise the archived image
   rollback through a reviewed GitOps change before returning to the candidate.
4. Restore automation after acceptance, retaining the archives until the
   release decision. Electrical waveform, RPM, hardware failures and target
   temperature stability remain separate release gates.

See the upstream [storage procedure](https://github.com/jyje/pifanctl/blob/main/docs/v1/api-migration.md)
and [acceptance plan](https://github.com/jyje/pifanctl/blob/main/PLAN.md).

### Runtime image rollback trial

During the manual acceptance window, select the archived alpha.3 image
`69a829f-py312` again while retaining the dual-version chart and stable v1
instance manifests. This tests compatibility and the Recreate/shared-lock
return path without deleting CRDs or changing the physical rack topology.
Verify the current source after manual synchronization, one Ready worker,
resource UIDs, fresh direct worker/Prometheus observations and the restored
image. Return to the verified alpha.6 image through a subsequent GitOps change
and restore automatic synchronization after successful verification. This is
a runtime image rollback, not the full v0 topology rollback or electrical
acceptance.

### Return to the verified candidate

The alpha.6 candidate held healthy for 121.6 seconds, and the archived alpha.3
image rollback held for 62.6 seconds. Both runs checked one worker, matching
Argo source/revision, resource UIDs/specs, image digest, direct worker heartbeat
and each member's original Prometheus sample timestamp. These are runtime
observations, not target-temperature stabilization or physical RPM evidence.

The subsequent reverse storage trial restored both original alpha-only CRD
specifications and alpha storage history with their UIDs intact. A new complete
v1 promotion then passed with explicit declaration/history checks. No finalizer
was forced. Earlier failed freshness and observer attempts remain excluded from
acceptance in the upstream report.

The final GitOps source restores `cbc8958-py312` and automatic self-heal. Observe
source-matched readiness and a further healthy hold after it synchronizes. The
legacy controller remains disabled and the temperature agents remain reused.
Retain the archives and continue hardware, thermal and fleet acceptance before
publishing a stable v1 release.


## v1 managed runtime and RPM feedback

The current deployment is `clusters/r4spi/apps/pifanctl-v1-staging.yaml`.
It pins a released operator chart source and the matching Python 3.14 runtime, uses four
managed temperature agents and one worker for the shared rack fan.

The Fan declares `spec.feedback.tachometer` on BCM23 (physical pin 16), with
`pull: up`, two pulses per revolution and a five-second rolling window. The
maintainer explicitly authorized the internal 3.3 V pull-up. The installed
NF-A12x25 PWM 12 V model is powered from the Pi 5 V supply. A preliminary bounded
measurement obtained 936-942 RPM. These are actual 5 V installation observations,
not rated 12 V speed/airflow acceptance. GPIO18 (physical pin 12), its existing
1 kHz software PWM and the normal thermal curve are retained.

Check the deployed declaration and collector state:

```sh
kubectl --context microk8s -n pifanctl get fan r4spi-rack-fan \
  -o jsonpath='{.spec.feedback.tachometer}{"\n"}{.status.feedback.tachometer}{"\n"}'
```

The CR's `status.feedback.tachometer` includes `ready`, `pulseCount`, `rpm` and
`observedAt` for a valid complete window. Status is rate limited; worker metrics
provide more frequent samples. The existing worker ServiceMonitor is selected
by Prometheus through `release: prometheus` and scrapes these metrics:

```promql
pifanctl_worker_fan_rpm{fan="r4spi-rack-fan"}
pifanctl_worker_fan_tachometer_ready{fan="r4spi-rack-fan"}
time() - pifanctl_worker_fan_rpm_observed_timestamp_seconds{fan="r4spi-rack-fan"}
```

`NoPulses` is inconclusive about rotor motion until wiring and physical context
are checked. Unknown or stale observations must not be treated as a working fan.
RPM feedback does not implement RPM closed-loop control or change thermal
failsafe behavior. To disable it, remove `spec.feedback` from the Fan in this
GitOps declaration and wait for the worker to acknowledge the new plan. Remove
feedback before rolling the runtime back to a version without collector support.
See the upstream [tachometer guide](https://github.com/jyje/pifanctl/blob/main/docs/v1/tachometer.md).


### Completed duty-response acceptance window (2026-10-09)

The completed v1.1 RPM trial temporarily disabled only this Application's `selfHeal`.
Automatic synchronization of new Git revisions stays enabled. Existing PWM
hardware, worker identity, temperature agents and feedback remain unchanged.
The final GitOps change must restore self-heal after restoring the normal Fan
control declaration. Do not leave the acceptance window as the permanent state.

Trial stages use the existing single managed worker and complete 100%, 75%, 50%
and 30% commanded-duty observations. A temporary curve is flat below 55 C and
rises to full duty by 60 C; failsafe and exit duty remain 100%. Stale member
telemetry and local-sensor failure retain the worker's full-duty safety behavior.
An independent in-cluster deadline guardian restores the captured control
configuration if the remote runner disappears. Configuration acknowledgement,
collector errors, source timestamps and every member's temperature are checked
throughout. No second GPIO writer or artificial RPM is introduced.

The first positive-RPM-only baseline was interrupted when the normal curve
reached idle. Preserve that result and use a complete-window baseline that
permits `NoPulses` at zero command. Prometheus history already records zero RPM
followed by positive RPM under normal thermal control; this observation does not
establish a calibrated minimum startup duty or rated 12 V speed.

- [x] Verify the independent guardian is armed before changing control.
- [x] Record acknowledged stages, at least 30 s settlement and 60 s observations.
- [x] Abort at 55 C, stale telemetry, unexpected ownership or collector errors.
- [x] Restore the captured control and source-matched Argo state on every exit.
- [ ] Restore GitOps self-heal and remove temporary trial annotations/processes.
- [ ] Publish actual measurements and retained limitations in the hardware issue.


The four measured stages completed: 100% averaged 1,826 RPM, 75% averaged
1,524 RPM, 50% averaged 1,178.77 RPM and 30% averaged 817.38 RPM. Each used
at least 30 seconds of settlement and 60 seconds of observations. Peak member
temperature was 50.7 C. The deliberate stop/restart was skipped because its
precondition required every member below 50 C. Natural idle/restart observations
remain separate evidence, not a minimum startup-duty certification.

The original normal control was restored, the guardian acknowledged cancellation,
and temporary annotations were removed. This closeout restores `selfHeal: true`.
See the upstream [measured report](https://github.com/jyje/pifanctl/blob/main/docs/v1/hardware-verification/rpm-5v/README.md).

## v1.2.2 GitOps rollout (2026-10-09)

The Application pins the released chart at
`632fa7062c66a6357c7d8aa463bd9de51408edfa` and image
`ghcr.io/jyje/pifanctl:v1.2.2`. Operator chart version and appVersion are both
1.2.2. The release includes complete software line/branch coverage and typed
strict-TLS diagnostics. Physical measurement and thermal acceptance remain
separate from software coverage.

The instance topology, control curve, BCM18 PWM output, BCM23 tachometer input,
internal pull-up, four rack members and Prometheus integration are unchanged.
The independent PWM probe remains unconfigured.

### Deployment checklist

- [x] Verify the published release tag resolves to the pinned source commit.
- [x] Archive the pre-upgrade Application, runtime, Fan/CoolingZone and CRD state locally.
- [x] Render the chart with the existing Helm release identity and pass server-side dry-run.
- [x] Merge the GitOps change and verify the parent Application selects the merged revision.
- [x] Verify the child Application is Synced/Healthy at the pinned release commit.
- [x] Verify the operator, four agents and one worker run v1.2.2 with fresh telemetry and RPM.

### Verified deployment evidence

Deployment PR #163 was merged as
`04160923d925fb5f0bd2264fa547b3ff57214a6b`. At 05:26 UTC on 2026-10-09,
the parent Application selected that revision, and the child was Synced/Healthy
at the pinned pifanctl release commit. The operator, four managed agents and
single worker were Ready on `v1.2.2`, with zero container restarts. The worker
reported Python 3.14.8 and application version 1.2.2.

The Fan and CoolingZone retained their pre-upgrade specifications and UIDs.
Both reported Ready/Regulating, with all four members present. The worker
returned to its existing control curve after startup: one sample showed a
46.3 C control temperature, 32.1% commanded duty and 858 RPM, with a heartbeat
age below three seconds. These are deployment observations, not a new thermal
stability or physical rotation acceptance test.

Prometheus returned temperature samples for all four members with source ages
below 14 seconds and tachometer feedback with an acquisition age below seven
seconds. Independent measured PWM duty remained `NaN` because no probe is
configured. Commanded duty and measured RPM must not be interpreted as an
independent electrical PWM measurement. The pre-upgrade archive is retained
locally for recovery.

### Rollback

Revert this Application's source to
`083f50ed5865384f8238fe62d480344ff3bb5d66` and image to `v1.2.0` through GitOps,
then refresh the parent and verify the child revision and actual runtime.
Both releases use the stable v1 API and existing feedback settings. Preserve
resource UIDs, finalizers, rack membership and the single actuator identity.
The locally archived state supports investigation; do not delete CRDs or
manually start another fan writer for a version rollback.

## v1.5.1 GitOps rollout (2026-10-17 KST)

The Application pins the released chart at
`aba63731a4e71776f0e39b4586019e64e429aeca` and image
`ghcr.io/jyje/pifanctl:v1.5.1`. Operator chart version and appVersion are both
1.5.1. Between 1.2.2 and 1.5.1 the release adds per-node temperatures in
`CoolingZone.status.nodeTemperatures` (1.3.0), an opt-in worker egress policy
(1.4.0), an optional worker namespace and worker admission policy (1.5.0) and the
kubernetes Python client 37 (1.5.1). None of the new options is enabled here.
Workers, plans and agents stay in the `pifanctl` namespace.

The instance topology, control curve, BCM18 PWM output, BCM23 tachometer input,
internal pull-up, four rack members and Prometheus integration are unchanged.

### Expected change set

A server-side diff of the rendered chart against the live cluster showed only:

- the `coolingzones` CRD gains the additive, status-only `nodeTemperatures` field
  in both served versions;
- the operator Deployment changes image and gains `--worker-namespace pifanctl`,
  which equals the release namespace;
- the agent DaemonSet changes image.

No RBAC, Service, NetworkPolicy or ServiceMonitor object changes. The operator then
replaces the worker Deployment with the new image. The worker exits at full duty
and the new one takes over, so expect a short period at `failsafeDuty`/`exitDuty`
of 100%, and `nodeTemperatures` entries shown as `Unavailable` until the new worker
reports.

### Deployment checklist

- [x] Verify the release tag resolves to the pinned source commit.
- [x] Archive the pre-upgrade Application, runtime, Fan/CoolingZone and CRD state locally.
- [x] Render the chart with the existing Helm release identity and compare it with the live cluster.
- [x] Merge the GitOps change and verify the parent Application selects the merged revision.
- [x] Verify the child Application is Synced/Healthy at the pinned release commit.
- [x] Verify the operator, four agents and one worker run v1.5.1 with fresh telemetry and RPM.
- [x] Verify `kubectl get coolingzone r4spi-rack -o yaml` lists all four members with reason `Fresh`.

### Verified deployment evidence

Deployment PR #170 was merged as `a6aea9d58`. The parent Application picked it up
at about 17:28 UTC on 2026-10-16 (02:28 KST on 2026-10-17, about two and a half minutes after the merge), and
the child was Synced/Healthy at `aba63731a4e71776f0e39b4586019e64e429aeca`. Times
below are UTC and come from polling every ten seconds, so they are approximate.

- The operator, four managed agents and the single worker run `ghcr.io/jyje/pifanctl:v1.5.1`,
  with zero container restarts.
- The Fan and CoolingZone kept their UIDs (`dace8f05-...` and `f2dd2630-...`) and
  their specifications.
- Worker replacement: the old worker stopped at about 17:29:20 and the fan reported
  100% duty with `ready=False` at 17:29:46. The new worker was Ready by about 17:29:57.
  The falling duty was rate limited (95% at 17:29:57, 60% at 17:30:23) and the fan
  returned to regulation at about 39.8% by 17:31:00. This was a short period at full
  duty, as expected for a worker replacement. It is an observation, not a measurement
  of fan speed during the gap.
- At 17:35 UTC `status.nodeTemperatures` listed all four members with reason `Fresh`
  and a sample age of a few seconds. `status.temperatureCelsius` was 52.35,
  `missingNodeNames` was empty, and the zone was `Ready/Regulating`.
- The tachometer reported 1002 RPM with feedback ready. Independent measured PWM duty is
  still unavailable because no probe is configured. Commanded duty and RPM are not an
  independent electrical measurement.

### Observation: operator readiness

`/readyz` on the operator returned 503 intermittently (14 non-200 answers during about
three minutes of one-second polling). The cause is the code, not this release:
`Operator.reconcile()` sets `ready = False` at the start of each pass and `True` at
the end, so a request during a pass gets 503. The same code is in 1.2.2. The Pod stayed
Ready because the kubelet needs three consecutive failures, but the probe logs
`Unhealthy` warning events. This is tracked upstream as a possible improvement.

### Rollback

Revert this Application's source to
`632fa7062c66a6357c7d8aa463bd9de51408edfa` and image to `v1.2.2` through GitOps,
then refresh the parent and verify the child revision and actual runtime.
The CRD addition is additive and stays installed; do not delete CRDs. Preserve
resource UIDs, finalizers, rack membership and the single actuator identity, and do
not start another fan writer by hand.

## v1.5.2 GitOps rollout (2026-11-28)

The Application pins the released chart at
`aa1352d207afa8bfad3c03038072e6e3f3cae998` and image
`ghcr.io/jyje/pifanctl:v1.5.2`. The release keeps the operator `/readyz` ready while
a reconcile pass runs (jyje/pifanctl#104) and includes a Python dependency update.
A server-side diff against the live cluster showed only the operator and agent image
changes. The worker Deployment follows the operator image, so the worker is replaced
once. While no worker holds a fresh heartbeat the Fan is not regulating, see
[pifanctl-worker-namespace.md](pifanctl-worker-namespace.md) for what was observed.

### Rollback

Revert this Application's source to
`aba63731a4e71776f0e39b4586019e64e429aeca` and image to `v1.5.1` through GitOps.
Both releases use the same CRDs, namespaces and feedback settings.

## v1.6.1 GitOps rollout (2026-12-25)

The Application pins the released chart at
`21ffe00c0c2470be86130b24ad8de0167ab2d88b` and image `ghcr.io/jyje/pifanctl:v1.6.1`.
The chart now ships the dashboard and alerts, which replace the interim
PrometheusRule and the legacy dashboard. Deployment PR #585 was merged as
`e86602eeace50b385d983b5ccc9913da5743660d`.

Observed between 07:20 and 07:30 UTC:

- The operator, four agents and the worker run v1.6.1 and are Ready with no restarts.
- The Fan and CoolingZone are Ready, and all four node temperatures are `Fresh`.
- The nine alerts and the recording rule are loaded and healthy, and none fires.
- Every dashboard query returns data.
- This Application does not prune, so `pifanctl-interim` was deleted by hand after
  the new rules were loaded. The Application then returned to Synced/Healthy.

No alert was made to fire on the live fan. The firing conditions are covered by
the promtool tests of the pifanctl repository.

### Rollback

Revert PR #585 through GitOps. This also brings the interim PrometheusRule back.
