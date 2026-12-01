# Homer 대시보드

`https://app.jyje.online`의 시작 페이지는 Homer 대시보드입니다. homer-operator가 `Dashboard` 리소스 하나로 만들며, 카드는 두 곳에서 옵니다. 자동으로 발견하는 Ingress와 HTTPRoute, 그리고 그 리소스에 직접 적은 카드입니다.

## 위치

| 항목 | 위치 |
| :-- | :-- |
| 오퍼레이터 | Application `homer-operator` |
| Dashboard 리소스와 카드 | `clusters/r4spi/apps/homer-instance.yaml`의 `Dashboard`(이름 `homer`), `homerConfig.services` |
| 네임스페이스 | `homer-instance` |

## 카드 추가와 수정

`homer-instance.yaml`의 `homerConfig.services`를 고칩니다. 카드는 그룹 안의 항목 하나입니다.

```yaml
- parameters:
    name: "Airflow"
    logo: "https://example.com/logo.svg"
    subtitle: "Workflow scheduler"
    tag: "airflow #workflow #dag"
    url: "https://airflow.app.jyje.online"
    type: "Ping"
```

- `type: "Ping"`은 상태 표시를 보여 줍니다. `endpoint`가 없으면 `url`로 요청합니다. 루트 페이지가 404를 돌려주거나 로그인이 필요해서 상태 신호로 부적절하면 `endpoint`(필요하면 `method: "GET"`도)를 지정합니다. 이 점검은 브라우저에서 실행되므로 엔드포인트가 대시보드 출처를 허용해야 합니다.
- 태그는 하나의 규칙을 따릅니다. 앱 이름이 먼저 오고, 뒤에 성격을 설명하는 단어 2~4개가 옵니다. 예: `litellm #llm #proxy #gateway #openai`.
- 한 그룹 안에서는 이름순으로 정렬됩니다. `order: "-1"`은 카드를 맨 아래로 보내며, homer-operator 1.2.4가 필요합니다.
- 그룹 이름에는 번호가 붙습니다(`1. Applications`, `2. Dashboards`, `3. Management`, `4. External Links`). 오퍼레이터가 그룹을 이름순으로 정렬하므로 번호가 순서를 정하는 유일한 방법입니다. 카드를 어느 그룹에 넣으려면 정확히 그 이름을 씁니다.

Helm 값은 Application 안에 있으므로, 변경을 병합한 뒤 `apps`를 먼저 동기화하고 그다음에 `homer-instance`를 동기화합니다.

## 자동 발견

오퍼레이터가 Ingress와 HTTPRoute로 카드를 만듭니다. `ingressSelector`와 `httpRouteSelector`를 비워 두면 "전부 매칭"이므로, 새 앱을 추가할 때 `homer-instance.yaml`을 고칠 필요가 없습니다.

| 규칙 | 효과 |
| :-- | :-- |
| `domainFilters: [app.jyje.online]` | 그 도메인 아래의 호스트만 카드가 됩니다. 개발, 스테이징 호스트는 빠집니다. |
| `serviceSelector` 없음 | Service는 발견하지 않습니다. |
| `item.homer.rajsingh.info/hide: "true"` | 그 Ingress는 카드가 생기지 않습니다. |

새 Ingress에는 아래 어노테이션을 붙입니다. 없으면 카드 이름은 객체 이름이 되고, 네임스페이스 이름의 그룹에 들어갑니다.

```yaml
item.homer.rajsingh.info/name: "Airflow"
item.homer.rajsingh.info/subtitle: "Workflow scheduler"
item.homer.rajsingh.info/logo: "https://example.com/logo.svg"
item.homer.rajsingh.info/tag: "airflow #workflow #dag"
item.homer.rajsingh.info/type: "Ping"
service.homer.rajsingh.info/name: "1. Applications"
service.homer.rajsingh.info/icon: "fas fa-rocket"
```

발견된 카드는 그룹 이름과 카드 이름이 모두 같을 때 수동 카드에 합쳐집니다. `url`과 `subtitle`은 Ingress에서 오고, 나머지는 수동 값이 우선합니다. 이름이나 그룹이 다르면 카드가 하나 더 생깁니다.

현재 숨긴 대상은 `error-pages`(앱이 아님)와 `gameplane`(카드를 직접 관리하며 맞는 어노테이션이 없음)입니다.

다음 두 경우에는 카드가 잠시 더 보일 수 있습니다.

- 네임스페이스를 옮기는 중처럼, 같은 호스트의 Ingress가 서로 다른 네임스페이스에 둘 있는 경우. 옛 것을 지웁니다.
- 인증서를 발급하는 동안 대상 도메인에 생기는 임시 챌린지 Ingress.

## 변경 후 확인

- Argo CD에서 `homer-instance`가 Synced, Healthy입니다.
- 렌더링된 설정에 기대한 카드가 들어 있습니다.

  ```bash
  kubectl -n homer-instance get cm homer-homer -o jsonpath='{.data.config\.yml}'
  ```

- 대시보드를 열어 새 카드와 링크, 상태 표시를 확인합니다.
