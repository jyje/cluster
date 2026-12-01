# Argo CD local admin password

> 한국어: [argocd-admin-ko.md](argocd-admin-ko.md)

The local `admin` account stays enabled as a web sign-in that does not depend on
the identity provider. Neither the password nor its hash is stored in Git.

## How it works

- The `argo-cd` chart creates `argocd-secret` without any admin keys. Argo CD
  keeps its own keys there, such as `server.secretkey`.
- Keep the placeholder in `configs.secret.extra`. If the chart renders no
  `data` field at all, apply removes the whole map, including
  `server.secretkey`.
- A SealedSecret named `argocd-secret` in
  `clusters/r4spi/apps/argocd.yaml` adds `admin.password` and
  `admin.passwordMtime`.
- Two annotations on the Secret control the merge:
  `sealedsecrets.bitnami.com/patch` keeps the other keys, and
  `sealedsecrets.bitnami.com/managed` makes the controller restore the admin
  keys when the Secret changes.
- `skip-set-owner-references` on the SealedSecret template means that deleting
  the SealedSecret does not delete `argocd-secret`.

## Change the password

Do not change it in the UI or with `argocd account update-password`. The
controller puts the value from Git back.

From the repository root:

```bash
python3 scripts/seal_argocd_admin_password.py
```

The script asks for the new password twice and writes only encrypted values into
the Application. Commit the change, merge it, sync `apps` first and then
`argocd`.

## Verify

```bash
kubectl -n argocd get sealedsecret argocd-secret
```

The SealedSecret must report that it is synced. Check that `argocd-secret` still
has `admin.password`, `admin.passwordMtime` and `server.secretkey`, then sign in
as `admin` with the new password.

## If sign-in fails

Cluster access does not depend on the admin password. With a kubeconfig:

```bash
argocd app get argocd --core
```

Look at the events of the SealedSecret. If it cannot be decrypted, seal the
password again and merge the fix, or revert the commit that broke it.
