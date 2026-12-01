# 애플리케이션 삭제

데이터 볼륨은 남기고 배포를 내리는 방법입니다.

## 수동 단계가 필요한 이유

루트 Application `apps`는 자동 동기화하지만 prune하지 않고, 일부 자식 Application에는 resources finalizer가 없습니다. 그래서 Git에서 매니페스트를 지워도 자식 Application과 워크로드는 계속 실행됩니다. `apps`에 prune sync를 실행하지 마세요. 관련 없는 drift까지 함께 정리됩니다.

## 절차

1. 애플리케이션이 쓰는 모든 볼륨의 reclaim policy를 확인합니다. `Retain`일 때만 진행합니다. 아니라면 백업 볼륨이 남도록 계획부터 바꿉니다.

   ```bash
   kubectl get pv -o custom-columns=NAME:.metadata.name,POLICY:.spec.persistentVolumeReclaimPolicy,NS:.spec.claimRef.namespace,CLAIM:.spec.claimRef.name
   ```

2. Application 매니페스트와 모든 참조(ignore 규칙, 게이트웨이 패치, 대시보드 카드, 차트 카탈로그 항목)를 지우는 PR을 병합합니다.
3. `apps`가 병합된 리비전을 반영할 때까지 기다립니다.
4. 자식 Application을 하나씩 삭제합니다. finalizer가 없으면 Argo CD 객체만 지워집니다.

   ```bash
   kubectl -n argocd delete application <name>
   ```

5. 애플리케이션 네임스페이스 밖의 객체를 삭제합니다. 예: `argocd`의 `ImageUpdater`.
6. 애플리케이션 네임스페이스를 삭제합니다. 워크로드, claim, Secret, 인증서가 지워집니다. `Retain` 볼륨은 `Released` 상태로 남습니다.

   ```bash
   kubectl delete namespace <namespace>
   ```

7. 볼륨이 남아 있고 `apps`가 정상인지 확인합니다.

`Released` 상태의 PersistentVolume 객체는 지우지 마세요. 데이터 위치를 기록하고 있습니다.

## 남긴 볼륨 다시 쓰기

`Released` 볼륨은 이전 claim 참조를 비우기 전까지 바인딩되지 않습니다. 라이브 객체를 손으로 바꾸는 일이므로 먼저 합의하고 기록합니다. 그다음 `spec.volumeName`으로 그 볼륨을 지정한 claim을 만듭니다. Git 이력의 SealedSecret은 sealed-secrets 컨트롤러가 같은 키를 유지하는 동안에만 동작합니다.

## 기록

| 날짜 | Application | 남긴 볼륨 (claim) |
| :-- | :-- | :-- |
| 2026-12-01 | `open-attendee-dev`, `open-attendee-stg`, `open-attendee-prd` | `open-attendee-dev-data`, `open-attendee-stg-data`, `open-attendee-prd-data` |
| 2026-12-01 | `n8n` | `n8n`, `n8n-backup`, `n8n-rehearsal-data` (이미 released) |

`n8n`의 데이터베이스와 암호화 키는 모두 claim `n8n`의 볼륨에 있습니다.
