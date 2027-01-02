# LiteLLM 접근: 클러스터 내부 전용

[English](litellm-internal-access.md)

LiteLLM에는 Ingress도 공개 주소도 없습니다. 클러스터 안의 애플리케이션은 CoreDNS가 찾아 주는 Service 이름으로 호출합니다.

| 호출하는 쪽 | Base URL |
| --- | --- |
| 같은 네임스페이스(`ollama-system`) | `http://litellm:4000/v1` |
| 다른 네임스페이스 | `http://litellm.ollama-system.svc.cluster.local:4000/v1` |

대시보드에는 Stack 페이지에만 LiteLLM이 나옵니다. 열 수 있는 화면이 없으므로 애플리케이션 카드는 두지 않습니다.

## 접속할 수 있는 애플리케이션

`clusters/r4spi/apps/litellm.yaml`의 NetworkPolicy `litellm`은 아래 파드만 4000번 포트로 받습니다.

| 애플리케이션 | 네임스페이스 | 파드 라벨 |
| --- | --- | --- |
| Open WebUI | `ollama-system` | `app.kubernetes.io/name: open-webui` |
| Agent Template (Aegra) | `agent` | `app.kubernetes.io/name: agent`, `app.kubernetes.io/component: aegra` |
| Hermes Agent Henry | `hermes-agent-henry` | `app.kubernetes.io/name: hermes-agent` |

새 애플리케이션을 연결하려면 네임스페이스와 파드 라벨을 정책에 추가하고 전용 가상 키를 발급합니다. 정책에 없는 파드는 오류 응답이 아니라 시간 초과를 겪습니다.

## 관리

관리 화면과 API 문서는 꺼져 있습니다(`DISABLE_ADMIN_UI`, `NO_DOCS`, `NO_OPENAPI`). authentik 로그인도 쓰지 않습니다. 모델과 설정은 git에 있습니다. 키와 사용자는 클러스터에 접근할 수 있는 컴퓨터에서 API로 관리합니다.

```bash
kubectl -n ollama-system port-forward svc/litellm 4000:4000
```

그다음 Secret `litellm-creds`의 마스터 키로 `http://127.0.0.1:4000`을 호출합니다.

## 변경 후 점검

1. Argo CD에서 `litellm`이 Synced, Healthy이고 LiteLLM 파드 2개가 Ready입니다.
2. Open WebUI와 Agent Template의 채팅에 답이 옵니다.
3. 위 표에 없는 파드는 4000번 포트에 연결하지 못합니다.
4. Service `litellm`을 가리키는 Ingress나 HTTPRoute가 없습니다.
