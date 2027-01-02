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

### Change the local admin password

Grafana keeps its own copy of the password in its database. Changing the Secret alone does not change the account, so both steps below are needed. Do not change the password in the Grafana UI, because the operator would then sign in with the old one.

1. Seal the new password for the Secret `grafana-admin-creds` in the namespace `observability`. Use a password that no other service uses.

   ```bash
   kubeseal --raw --namespace observability --name grafana-admin-creds --from-file=/dev/stdin
   ```

   Type the password, then press Ctrl+D twice without pressing Enter, so that no line break becomes part of it. Put the output in `admin-password` of the SealedSecret in `lgtm-grafana.yaml`, merge, and sync `apps` first and then `grafana`.

2. Check that the SealedSecret is synced, then copy the value from the Secret into the account. The password goes through stdin and is not printed.

   ```bash
   kubectl -n observability get sealedsecret grafana-admin-creds
   ```

   ```bash
   kubectl -n observability get secret grafana-admin-creds -o jsonpath='{.data.admin-password}' | base64 -d | kubectl -n observability exec -i deploy/grafana -c grafana -- grafana cli --homepath /usr/share/grafana --config /etc/grafana/grafana.ini admin reset-admin-password --password-from-stdin
   ```

   Keep `--config`. It points the command at the PostgreSQL database that the server uses.

3. Sign in as `admin` with the new password, check that the old one is refused, and check that the `Grafana` resource is still `success`.

Between steps 1 and 2 the operator cannot sign in, so dashboard changes wait. Dashboards that already exist and sign-in through authentik keep working. Run step 2 right after the sync.

To go back, revert the commit, sync, and run step 2 again.

This is a command and not a manifest because the password hash lives in the Grafana database, which GitOps does not manage.

## Rotating the client secret

Seal the same new value into both `authentik-grafana-oidc` and `grafana-oidc`, and replace both in one change.

## Checks after a change

Grafana uses the `Recreate` strategy, so it is unavailable while the new Pod starts.

1. Argo CD shows `authentik` and `grafana` as Synced and Healthy, and the Grafana Pod is Ready.
2. The sign-in page shows **Sign in with authentik**. Sign in with the owner account and check that the **Administration** menu is there.
3. The `Grafana` resource of the grafana-operator is still `success`: `kubectl -n observability get grafana`.
