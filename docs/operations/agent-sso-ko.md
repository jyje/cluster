# authentik으로 Agent Template 로그인

[English](agent-sso.md)

`https://agent.app.jyje.online`의 Agent Template은 접근 토큰과 함께 authentik 로그인을 제공합니다. 바탕이 되는 규칙은 [authentik-access-ko.md](authentik-access-ko.md)에 있습니다.

## 동작 방식

| 항목 | 위치 |
| --- | --- |
| authentik 제공자와 애플리케이션 `agent` | `authentik.yaml`의 봉인된 블루프린트 `authentik-agent-oidc`, `AuthentikAdmin`에 바인딩. 시크릿을 뺀 [읽기용 사본](examples/agent-blueprint.yaml) |
| Agent Template의 클라이언트 시크릿 | `agent-secrets.yaml`의 SealedSecret `agent-auth`에 있는 `AGENT_OIDC_CLIENT_SECRET`, 블루프린트와 같은 값 |
| Agent Template 설정 | `agent.yaml`의 `oidc` 값 |
| 리디렉션 URI | `https://agent.app.jyje.online/api/auth/oidc/callback` |

- Agent Template에는 역할이 없습니다. 들어온 사람은 모두 같은 권한을 가지며 자기 세션만 봅니다. 다른 사람도 들어오게 하려면 블루프린트에 그 그룹의 바인딩을 추가합니다.
- `oidc.allowedUsers`는 비워 둡니다. authentik은 기본으로 `email_verified: false`를 보내므로 값을 하나라도 넣으면 모두 거부됩니다.
- `AGENT_USER_TOKENS`는 스크립트용으로, 그리고 authentik이 멈췄을 때의 대비책으로 계속 쓸 수 있습니다. 토큰으로 만든 세션은 authentik 계정으로 옮겨지지 않습니다.
- 로그인은 12시간 유지됩니다. 그룹에서 뺀 사람은 세션이 끝난 뒤부터 들어오지 못합니다. 로그아웃해도 authentik 세션은 끝나지 않습니다.

## 클라이언트 시크릿 교체

같은 새 값을 `authentik-agent-oidc`와 `agent-auth` 양쪽에 봉인하고, 한 번의 변경으로 둘 다 바꿉니다. 블루프린트는 읽기용 사본에 값을 채워 다시 만들고, 채운 파일은 커밋하지 않습니다. API는 시작할 때만 시크릿을 읽으므로 다시 시작합니다.

```bash
kubectl -n agent rollout restart deployment/agent-api
```

## 블루프린트 이름 바꾸기

git 변경으로 제공자와 애플리케이션의 이름은 바뀝니다. authentik의 Blueprints 목록 이름은 바뀌지 않는데, 파일을 처음 발견했을 때의 이름을 계속 쓰기 때문입니다. 이 부분만 운영 데이터베이스에서 직접 고칩니다.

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

새 이름을 적용하는 데 재시작이 필요하지는 않습니다. 다시 발견한 뒤에도 이름이 유지되는지 확인하려는 것입니다.

## 변경 후 확인

1. Argo CD에서 `authentik`, `agent-secrets`, `agent`가 Synced, Healthy이고 파드가 Ready입니다.
2. `https://authentik.app.jyje.online/application/o/agent/.well-known/openid-configuration`이 200으로 응답합니다. 새 블루프린트를 찾기까지 한 시간쯤 걸릴 수 있습니다. 그동안 버튼을 누르면 로그인 실패 메시지가 나오며, 접근 토큰은 계속 쓸 수 있습니다.
3. **authentik 계정으로 계속하기**로 소유자 계정이 로그인되고 Agent Template으로 돌아옵니다.
4. 접근 토큰으로도 로그인됩니다.

로그인이 실패하면 `kubectl -n agent logs deployment/agent-api`에 이유가 남습니다. 변경 직후의 `token/ returned HTTP 400`은 대개 새 시크릿이 도착하기 전에 API가 시작됐다는 뜻입니다. 위의 명령으로 다시 시작합니다.
