# Argo CD 로컬 admin 비밀번호

> English: [argocd-admin.md](argocd-admin.md)

로컬 `admin` 계정은 identity provider에 의존하지 않는 웹 로그인 수단으로
유지합니다. 비밀번호와 해시는 모두 Git에 저장하지 않습니다.

## 동작 방식

- `argo-cd` 차트는 admin 키 없이 `argocd-secret`을 만듭니다. Argo CD는
  `server.secretkey` 같은 자체 키를 여기에 보관합니다.
- `configs.secret.extra`의 placeholder는 지우지 마세요. 차트가 `data` 필드를
  전혀 렌더링하지 않으면 apply가 `server.secretkey`를 포함한 map 전체를
  삭제합니다.
- `clusters/r4spi/apps/argocd.yaml`의 `argocd-secret` SealedSecret이
  `admin.password`와 `admin.passwordMtime`을 추가합니다.
- Secret의 annotation 두 개가 병합을 제어합니다.
  `sealedsecrets.bitnami.com/patch`는 다른 키를 유지하고,
  `sealedsecrets.bitnami.com/managed`는 Secret이 바뀌면 컨트롤러가 admin 키를
  복원하게 합니다.
- SealedSecret template의 `skip-set-owner-references` 때문에 SealedSecret을
  삭제해도 `argocd-secret`은 삭제되지 않습니다.

## 비밀번호 변경

UI나 `argocd account update-password`로 바꾸지 마세요. 컨트롤러가 Git의 값으로
되돌립니다.

레포 루트에서 실행합니다.

```bash
python3 scripts/seal_argocd_admin_password.py
```

스크립트는 새 비밀번호를 두 번 입력받고 암호화한 값만 Application에 씁니다.
변경을 commit하고 병합한 뒤 `apps`를 먼저 sync하고 `argocd`를 sync합니다.

## 확인

```bash
kubectl -n argocd get sealedsecret argocd-secret
```

SealedSecret이 synced 상태여야 합니다. `argocd-secret`에 `admin.password`,
`admin.passwordMtime`, `server.secretkey`가 모두 있는지 확인한 뒤 새
비밀번호로 `admin` 로그인을 합니다.

## 로그인에 실패하면

클러스터 접근은 admin 비밀번호에 의존하지 않습니다. kubeconfig가 있으면:

```bash
argocd app get argocd --core
```

SealedSecret의 event를 확인합니다. 복호화에 실패한다면 비밀번호를 다시 seal해서
수정을 병합하거나, 문제가 된 commit을 revert합니다.
