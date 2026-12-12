# Argo Workflows

[English](argo-workflows.md)

Argo Workflows는 수동 시범 운영 중이며 Application이 두 개입니다.

- [`argo-workflows.yaml`](../../clusters/r4spi/apps/argo-workflows.yaml): control plane
- [`argo-workflows-workflow-01.yaml`](../../clusters/r4spi/apps/argo-workflows-workflow-01.yaml):
  data plane

추적 이슈: [#466](https://github.com/jyje/cluster/issues/466),
[#475](https://github.com/jyje/cluster/issues/475).

## 개요

| 항목 | 값 |
| --- | --- |
| 주소 | <https://workflows.app.jyje.online> |
| control plane 네임스페이스 | `argo-workflows` (controller, server, Ingress, OAuth client) |
| data plane 네임스페이스 | `workflow-01` (workflow Pod, 로그인 규칙, S3 계정, quota) |
| 로그인 | authentik만 사용, `AuthentikAdmin`과 `ClusterAdmin` |
| artifact와 로그 | [S3 게이트웨이](versitygw-ko.md)의 `argo-workflows` bucket |
| workflow ServiceAccount | `argo-workflow` (기본값) |

workflow의 작업 컨테이너에는 기본적으로 ServiceAccount 토큰을 넣지 않습니다.
executor 컨테이너만 `argo-workflow`의 토큰을 마운트합니다. workflow에서 이 기본값을
덮어쓸 수 있으므로 제출하는 내용을 확인합니다.

ClusterWorkflowTemplate CRD는 설치된 상태를 유지해야 합니다
(`controller.clusterWorkflowTemplates.enabled`). 없으면 controller와 server가 준비
상태가 되지 않습니다.

## 네임스페이스

차트는 `singleNamespace: true`로 동작하고, controller와 server에
`--managed-namespace workflow-01`을 줍니다. 다른 네임스페이스의 workflow는 처리하지
않습니다. workflow를 제출할 수 있는 사람은 `workflow-01`의 Secret을 마운트할 수
있으므로, 제출 권한은 관리자에게만 줍니다.

차트는 자기 네임스페이스에만 Role을 만듭니다. `workflow-01`에서 controller, server,
관리자, workflow Pod가 쓰는 Role은 data plane Application에 선언합니다. 차트를 올릴
때마다 차트를 렌더링해 Role을 비교합니다.

`--managed-namespace`를 쓰면 server는 로그인용 ServiceAccount
(`workflows.argoproj.io/rbac-rule`)와 token Secret을 `workflow-01`에서 찾습니다. 그래서
`argo-admin`은 data plane Application에 둡니다.

## 제한

| 제한 | 값 |
| --- | --- |
| 동시에 실행하는 workflow | 4개 |
| workflow당 동시 Pod | 2개 |
| `workflow-01`의 Pod | 10개 |
| workflow 실행 시간 | 1시간 |
| 성공한 Pod | 바로 삭제 |
| 끝난 workflow | 성공 1일, 실패 7일 |
| 컨테이너 기본값 | CPU 50m, 메모리 128Mi, 메모리 limit 512Mi |

자주 실행하거나 양이 많은 workflow는 예약하지 않습니다. workflow마다 클러스터
datastore에 쓰기가 생기고, 저장소는 작은 파일에 느립니다.

## 샘플 실행

UI에서 `workflow-01` 네임스페이스에 제출합니다. artifact와 로그가 하나씩 생깁니다.

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata:
  generateName: sample-
spec:
  entrypoint: main
  templates:
    - name: main
      container:
        image: busybox:1.37.0
        command: [sh, -c]
        args: ["echo hello | tee /tmp/hello.txt"]
      outputs:
        artifacts:
          - name: hello
            path: /tmp/hello.txt
```

## 일시 중지와 재개

일시 중지하려면 [`argo-workflows.yaml`](../../clusters/r4spi/apps/argo-workflows.yaml)의
`controller` 아래에 `replicas: 0`을 넣고 병합합니다. controller만 멈춥니다. server,
저장된 로그와 artifact, data plane은 그대로입니다. controller가 멈춘 동안 실행 중인
workflow는 진행되지 않고, 그사이 기한이 지나면 실패합니다.

재개하려면 그 줄을 지우고 병합합니다. `apps` Application이 새 리비전을 반영한 것을
확인한 뒤 `argo-workflows`를 sync합니다. 그다음
[smoke test](examples/argo-workflows-smoke-test.yaml)를 실행해 두 단계가 모두
성공하는지 봅니다.

중지하려고 Application 파일 전체를 주석 처리하지 않습니다. diff가 파일 전체가 되고
복구할 때도 마찬가지라 실제로 바뀐 내용이 가려집니다. Application을 완전히 제거하려면
[application-removal-ko.md](application-removal-ko.md)를 따릅니다.

## 저장된 객체는 자동 삭제되지 않음

workflow를 직접 지우거나 보관 기간이 지나 지워져도 bucket의 로그와 artifact는 남습니다.
그 뒤에는 UI에서 볼 수 없습니다. workflow archive 데이터베이스는 없습니다. bucket
용량을 가끔 확인하고, bucket 계정으로 S3 클라이언트를 사용해 오래된 prefix를 지웁니다.

## Secret 변경

모든 값은 SealedSecret입니다([introduction.md](../introduction.md#secrets) 참고).

- **OAuth client secret:** `authentik.yaml`의 blueprint
  `authentik-argo-workflows-oidc`와 `argo-workflows.yaml`의 `argo-server-sso`를 같은
  값으로 다시 봉인합니다.
- **S3 secret key:** `argo-workflows-workflow-01.yaml`의 `argo-workflows-s3`와 `versitygw.yaml`의
  `versitygw-argo-workflows`를 같은 값으로 다시 봉인합니다. 그다음
  `versitygw-accounts` Job 로그를 확인합니다. 새 Secret이 반영되기 전에 실행됐다면
  `versitygw` Application을 다시 sync합니다.

## 확인

```bash
kubectl -n argocd get application argo-workflows argo-workflows-workflow-01
```

```bash
kubectl -n argo-workflows get pods,ingress,certificate
```

```bash
kubectl -n workflow-01 get pods,workflows,resourcequota
```

변경 후에는 로그인하고 샘플을 실행한 뒤 로그와 artifact를 열어 봅니다.
[smoke test](examples/argo-workflows-smoke-test.yaml)는 한 단계가 저장한 artifact를
다음 단계가 읽을 수 있는지도 확인합니다.
