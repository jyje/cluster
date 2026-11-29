# authentik으로 Grafana 로그인

[English](grafana-sso.md)

`https://grafana.app.jyje.online`의 Grafana는 로컬 로그인 폼과 함께 authentik 로그인을 제공합니다. 바탕이 되는 규칙은 [authentik-access-ko.md](authentik-access-ko.md)에 있습니다.

## 동작 방식

| 항목 | 위치 |
| --- | --- |
| authentik 제공자와 애플리케이션 `grafana` | `authentik.yaml`의 봉인된 블루프린트 `authentik-grafana-oidc`, `AuthentikAdmin`에 바인딩 |
| Grafana의 클라이언트 시크릿 | `lgtm-grafana.yaml`의 SealedSecret `grafana-oidc`, 블루프린트와 같은 값 |
| Grafana 설정 | `lgtm-grafana.yaml`의 `grafana.ini` 섹션 `auth.generic_oauth` |
| 리디렉션 URI | `https://grafana.app.jyje.online/login/generic_oauth` |

역할은 `groups` 클레임에서 옵니다.

| authentik 그룹 | Grafana 역할 |
| --- | --- |
| `AuthentikAdmin` | `GrafanaAdmin`(서버 관리자) |
| `ClusterAdmin` | `GrafanaAdmin`(서버 관리자) |
| 그 밖의 사람 | `Viewer`(애플리케이션 바인딩이 이미 들어오지 못하게 막음) |

역할은 로그인할 때마다 다시 적용되므로 그룹에서 빼면 다음 로그인부터 역할이 사라집니다. 누군가를 Grafana 관리자로 만들려면 그 사람의 authentik 계정을 `AuthentikAdmin`에 넣습니다. git에는 이름이 없습니다.

## 로컬 admin 계정

로컬 `admin` 계정은 남아 있고 계속 동작해야 합니다. grafana-operator가 대시보드를 관리할 때 이 계정으로 로그인합니다. 이름과 비밀번호는 Secret `grafana-admin-creds`에 있습니다.

```bash
kubectl -n observability get secret grafana-admin-creds -o jsonpath='{.data.admin-password}' | base64 -d
```

operator에 다른 자격 증명을 먼저 주지 않은 채 로그인 폼이나 basic 인증을 끄지 마세요.

## 클라이언트 시크릿 교체

같은 새 값을 `authentik-grafana-oidc`와 `grafana-oidc` 양쪽에 봉인하고, 한 번의 변경으로 둘 다 바꿉니다.

## 변경 후 확인

Grafana는 `Recreate` 전략을 쓰므로 새 파드가 시작하는 동안 접속할 수 없습니다.

1. Argo CD에서 `authentik`과 `grafana`가 Synced, Healthy이고 Grafana 파드가 Ready입니다.
2. 로그인 화면에 **Sign in with authentik**이 보입니다. 소유자 계정으로 로그인하고 **Administration** 메뉴가 있는지 확인합니다.
3. grafana-operator의 `Grafana` 리소스가 계속 `success`입니다: `kubectl -n observability get grafana`.
