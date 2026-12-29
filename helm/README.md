# Helm charts

We keep copies of Helm charts in this repository because upstream providers can change their policies or suffer outages, and in those situations the original chart may become unavailable or change in unexpected ways. Storing vendored copies here avoids losing the chart we depend on and keeps deployments reproducible.

This directory holds those vendored charts. Each chart lives under **`helm/<group>/<chart-name>-<version>/`**.

## Group and provider

- **Group** = folder under `helm/` (app/family name). One group can contain charts from multiple providers.
- **Provider** = Helm repo name used for `helm pull`. Same as group when one repo per family, or distinct when a group aggregates multiple sources (e.g. cert-manager: jetstack + adfinis).

When adding or upgrading a chart, use the table below to choose group and provider; then pull with `helm pull <provider>/<chart-name> --untar --version <version>` and place under `helm/<group>/<chart-name>-<version>/`.

Run `./helm/setup-repos.sh` to point your local `helm repo` config at every provider in the table below (parsed straight from this file, so it can't drift from what's documented here). Safe to re-run any time, e.g. if a provider URL below changes or a local repo alias stops resolving.

## Group and provider (repo URL)

Top-level groups vendored here (dependency charts excluded). Check each group folder for chart versions.

| Group | Provider | URL |
|-------|----------|-----|
| github-actions-runner-controller | actions-runner-controller | https://actions-runner-controller.github.io/actions-runner-controller (legacy v1 `actions-runner-controller` chart only — does not serve the gha-runner-scale-set charts below) |
| github-actions-runner-controller | actions | oci://ghcr.io/actions/actions-runner-controller-charts/gha-runner-scale-set-controller and .../gha-runner-scale-set (OCI-only, no traditional Helm repo) |
| pifanctl | jyje | oci://ghcr.io/jyje/charts/pifanctl (published by jyje/pifanctl's release-chart workflow) |
| agent | jyje | oci://ghcr.io/jyje/charts/agent (published by jyje/agent's images workflow) |
| valkey | valkey | https://valkey.io/valkey-helm (official valkey-io/valkey-helm chart; patched for extraResources) |
| authentik | goauthentik | https://charts.goauthentik.io/ |
| gateway-api | kubernetes-sigs | https://github.com/kubernetes-sigs/gateway-api (custom Helm wrapper; no official Helm repo — CRDs vendored from release manifests) |
| airflow | apache-airflow | https://airflow.apache.org (official chart) |
| argo | argo | https://argoproj.github.io/argo-helm |
| homer-k8s | bananaops | https://bananaops.github.io/homer-k8s |
| homer-operator | rajsinghtech | oci://ghcr.io/rajsinghtech/homer-operator/charts/homer-operator |
| higress | higress.io | https://higress.io/helm-charts (umbrella chart higress; patched for extraResources) |
| cloudflare | cloudflare | https://cloudflare.github.io/helm-charts (chart: cloudflare-tunnel-remote-0.1.2-custom, patched for secretName + extraResources) |
| cert-manager | jetstack | https://charts.jetstack.io |
| cert-manager | adfinis | https://charts.adfinis.com |
| cnpg | cnpg | https://cloudnative-pg.github.io/charts |
| error-pages | tarampampam | oci://ghcr.io/tarampampam/error-pages/charts/error-pages (OCI-only, no traditional Helm repo) |
| grafana | grafana | https://grafana.github.io/helm-charts |
| grafana | grafana | oci://ghcr.io/grafana/helm-charts/grafana-operator (grafana-operator only, published as OCI rather than to the Helm repo above) |
| hermes-agent | jyje | oci://ghcr.io/jyje/hermes-agent-helm/hermes-agent |
| infisical | infisical | https://dl.cloudsmith.io/public/infisical/helm-charts/helm/charts/ |
| ingress | ingress-nginx | https://kubernetes.github.io/ingress-nginx (vendored only, not deployed since web traffic moved to Higress) |
| traefik | traefik | https://traefik.github.io/charts (vendored only, not deployed since Traefik was replaced by Envoy Gateway and Higress) |
| envoy-gateway | envoyproxy | oci://docker.io/envoyproxy/gateway-helm and oci://docker.io/envoyproxy/gateway-crds-helm |
| gameplane | gameplane | oci://ghcr.io/gameplanepanel/charts/gameplane (pre-v1; patched for extraResources) |
| istio | istio | https://istio-release.storage.googleapis.com/charts |
| jyje | — | (this repo; no external Helm repo) |
| litellm | berriai | oci://docker.litellm.ai/berriai/litellm-helm |
| longhorn | longhorn | https://charts.longhorn.io |
| metrics-server | metrics-server | https://kubernetes-sigs.github.io/metrics-server |
| n8n-io | n8n-io | oci://ghcr.io/n8n-io/n8n-helm-chart/n8n (OCI-only, official chart) |
| prometheus | prometheus-community | https://prometheus-community.github.io/helm-charts |
| milvus | milvus | https://zilliztech.github.io/milvus-helm/ |
| nfs-subdir-external-provisioner | nfs-subdir-external-provisioner | https://kubernetes-sigs.github.io/nfs-subdir-external-provisioner/ |
| nvidia | nvidia | https://helm.ngc.nvidia.com/nvidia |
| ollama-helm | ollama-helm | https://otwld.github.io/ollama-helm/ |
| open-webui | open-webui | https://helm.openwebui.com/ |
| portainer | portainer | https://portainer.github.io/k8s/ |
| qdrant | qdrant | https://qdrant.github.io/qdrant-helm |
| sealed-secrets | sealed-secrets | https://bitnami.github.io/sealed-secrets |
| versity | versity | oci://ghcr.io/versity/versitygw/charts/versitygw (OCI-only; patched for extraResources) |
| seaweedfs | seaweedfs | https://seaweedfs.github.io/seaweedfs/helm |
| seaweedfs | seaweedfs-csi-driver | https://seaweedfs.github.io/seaweedfs-csi-driver/helm |
