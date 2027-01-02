# LiteLLM access: inside the cluster only

[한국어](litellm-internal-access-ko.md)

LiteLLM has no Ingress and no public host. Applications in the cluster call it by its Service name, which CoreDNS resolves:

| Caller | Base URL |
| --- | --- |
| Same namespace (`ollama-system`) | `http://litellm:4000/v1` |
| Any other namespace | `http://litellm.ollama-system.svc.cluster.local:4000/v1` |

The dashboard lists LiteLLM on the Stack page only. It has no application card, because there is no page to open.

## Who may connect

The NetworkPolicy `litellm` in `clusters/r4spi/apps/litellm.yaml` admits these pods on port 4000 and nothing else:

| Application | Namespace | Pod labels |
| --- | --- | --- |
| Open WebUI | `ollama-system` | `app.kubernetes.io/name: open-webui` |
| Agent Template (Aegra) | `agent` | `app.kubernetes.io/name: agent`, `app.kubernetes.io/component: aegra` |
| Hermes Agent Henry | `hermes-agent-henry` | `app.kubernetes.io/name: hermes-agent` |

To connect a new application, add its namespace and pod labels to the policy and give it its own virtual key. A caller that is missing from the policy sees a timeout, not an error answer.

## Administration

The admin UI and the API docs are turned off (`DISABLE_ADMIN_UI`, `NO_DOCS`, `NO_OPENAPI`), and so is sign-in through authentik. Models and settings live in git. Keys and users are managed through the API, from a machine with cluster access:

```bash
kubectl -n ollama-system port-forward svc/litellm 4000:4000
```

Then call `http://127.0.0.1:4000` with the master key from Secret `litellm-creds`.

## Checks after a change

1. Argo CD shows `litellm` as Synced and Healthy, and both LiteLLM Pods are Ready.
2. A chat in Open WebUI and in the Agent Template gets an answer.
3. A pod that is not in the table above cannot open a connection to port 4000.
4. No Ingress or HTTPRoute points to the Service `litellm`.
