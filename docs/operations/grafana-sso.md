# Grafana sign-in through authentik

[한국어](grafana-sso-ko.md)

Grafana at `https://grafana.app.jyje.online` offers sign-in through authentik, next to the local login form. The rules behind this are in [authentik-access.md](authentik-access.md).

## How it works

| Part | Where |
| --- | --- |
| authentik provider and application `grafana` | sealed blueprint `authentik-grafana-oidc` in `authentik.yaml`, bound to `AuthentikAdmin` |
| Client secret in Grafana | SealedSecret `grafana-oidc` in `lgtm-grafana.yaml`, same value as in the blueprint |
| Grafana settings | `grafana.ini` section `auth.generic_oauth` in `lgtm-grafana.yaml` |
| Redirect URI | `https://grafana.app.jyje.online/login/generic_oauth` |

Roles come from the `groups` claim:

| authentik group | Grafana role |
| --- | --- |
| `AuthentikAdmin` | `GrafanaAdmin` (server admin) |
| `ClusterAdmin` | `GrafanaAdmin` (server admin) |
| anyone else | `Viewer` (the application binding already keeps them out) |

Roles are applied again at every sign-in, so removing the group removes the role at the next sign-in. To make someone a Grafana admin, add their authentik account to `AuthentikAdmin`. Nobody is named in git.

## Local admin account

The local `admin` account stays and must keep working: the grafana-operator signs in with it to manage dashboards. Its name and password are in the Secret `grafana-admin-creds`.

```bash
kubectl -n observability get secret grafana-admin-creds -o jsonpath='{.data.admin-password}' | base64 -d
```

Do not turn off the login form or basic authentication without giving the operator another credential first.

## Rotating the client secret

Seal the same new value into both `authentik-grafana-oidc` and `grafana-oidc`, and replace both in one change.

## Checks after a change

Grafana uses the `Recreate` strategy, so it is unavailable while the new Pod starts.

1. Argo CD shows `authentik` and `grafana` as Synced and Healthy, and the Grafana Pod is Ready.
2. The sign-in page shows **Sign in with authentik**. Sign in with the owner account and check that the **Administration** menu is there.
3. The `Grafana` resource of the grafana-operator is still `success`: `kubectl -n observability get grafana`.
