# Agent Template sign-in through authentik

[한국어](agent-sso-ko.md)

The Agent Template at `https://agent.app.jyje.online` offers sign-in through authentik, next to its access tokens. The rules behind this are in [authentik-access.md](authentik-access.md).

## How it works

| Part | Where |
| --- | --- |
| authentik provider and application `agent` | sealed blueprint `authentik-agent-oidc` in `authentik.yaml`, bound to `AuthentikAdmin`. [Readable copy](examples/agent-blueprint.yaml) without the secret |
| Client secret in the Agent Template | `AGENT_OIDC_CLIENT_SECRET` in the SealedSecret `agent-auth` in `agent-secrets.yaml`, same value as in the blueprint |
| Agent Template settings | `oidc` values in `agent.yaml` |
| Redirect URI | `https://agent.app.jyje.online/api/auth/oidc/callback` |

- The Agent Template has no roles. Everyone who gets in has the same rights and sees only their own sessions. To admit more people, add a binding for their group to the blueprint.
- Keep `oidc.allowedUsers` empty. authentik sends `email_verified: false` by default, so any entry would refuse everyone.
- `AGENT_USER_TOKENS` still works for scripts and as a fallback when authentik is down. Sessions made with a token do not move to the authentik account.
- A sign-in lasts 12 hours. Removing someone from the group takes effect when their session ends. Signing out does not end the authentik session.

## Rotating the client secret

Seal the same new value into both `authentik-agent-oidc` and `agent-auth`, and replace both in one change. Fill in the readable copy to rebuild the blueprint, and do not commit the filled file. Then restart the API, because it reads the secret only at start:

```bash
kubectl -n agent rollout restart deployment/agent-api
```

## Renaming the blueprint

A change in git renames the provider and the application. It does not rename the entry in the authentik Blueprints list, because authentik keeps the name it saw when it first found the file. This is the one manual step, done against the live database:

```bash
kubectl -n authentik exec -i deployment/authentik-worker -- ak shell <<'PY'
from authentik.blueprints.models import BlueprintInstance
instance = BlueprintInstance.objects.get(path__endswith="<file>.yaml", name="<old name>")
instance.name = "<new name>"
instance.save(update_fields=["name"])
PY
```

```bash
kubectl -n authentik rollout restart deployment/authentik-server deployment/authentik-worker
```

The restart is not needed for the new name. It shows that the name survives a new discovery run.

## Checks after a change

1. Argo CD shows `authentik`, `agent-secrets` and `agent` as Synced and Healthy, and the Pods are Ready.
2. `https://authentik.app.jyje.online/application/o/agent/.well-known/openid-configuration` answers 200. A new blueprint can take about an hour to be found. Until then the button leads to a "sign-in failed" message, and access tokens keep working.
3. **Continue with authentik** signs in the owner account and returns to the Agent Template.
4. An access token still signs in.

If sign-in fails, the reason is in `kubectl -n agent logs deployment/agent-api`. `token/ returned HTTP 400` right after a change usually means the API started before the new secret arrived. Restart it as shown above.
