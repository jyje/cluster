# VersityGW 운영 문서

[English](versitygw.md)

[VersityGW](https://github.com/versity/versitygw)는 POSIX 볼륨을 S3 API로 제공합니다. bucket은 디렉터리, object는 일반 파일로 저장하며 별도 데이터베이스가 필요 없습니다. 배포 이슈: #462.

## 개요

| 항목 | 선택 |
| :-- | :-- |
| 네임스페이스, Argo CD project | `versitygw`, `ai` |
| 차트 | `helm/versity/versitygw-0.4.13` (공식 차트, 표준 `extraResources` 키만 패치) |
| 이미지 | `ghcr.io/versity/versitygw:v1.11.0` (차트 기본값이 `latest`라서 Application에서 고정) |
| 복제본 | 1개, `Recreate` 전략 |
| 저장소 | `subdir-usb` 볼륨 `versitygw-data`, 50Gi 요청 (NFS는 용량을 강제하지 않음) |
| 접속 주소 | `http://versitygw.versitygw.svc:7070`, 클러스터 내부 전용 |
| 리전, 주소 방식 | `us-east-1`, path style |
| 인증 정보 | Application의 SealedSecret으로 만드는 Secret `versitygw-root` |
| 계정 | 내장 IAM, 데이터 볼륨의 `iam` 디렉터리에 저장. [계정](#계정) 참고 (#466) |

Ingress, 관리 API, 웹 UI는 꺼 둡니다.

## 사용 방법

S3 클라이언트의 endpoint를 위 주소로 지정하고 path-style 주소 방식을 켭니다. root 키는 Secret `versitygw-root`에 있습니다(`rootAccessKeyId`, `rootSecretAccessKey`). root 키는 관리용으로만 쓰고, 애플리케이션을 연결하기 전에 전용 계정과 bucket을 만듭니다.

## 계정

`PostSync` Job `versitygw-accounts`가 애플리케이션 계정과 bucket을 만들므로 손으로 만들지 않습니다. 관리 API는 S3 포트를 함께 씁니다.

| 계정 | 권한 | bucket | 비밀 키 |
| :-- | :-- | :-- | :-- |
| `argo-workflows` | `user` (bucket 생성 불가) | `argo-workflows` | Secret `versitygw-argo-workflows`의 `secretKey` |

계정을 추가하려면 Application에 비밀 키를 봉인해 넣고, Job에 `ensure` 줄과 환경 변수를 추가해 병합한 뒤 Application을 수동으로 sync합니다. Job만 바뀌면 Argo CD가 hook을 실행하지 않습니다.

## 확인 절차

1. Application이 Synced, Healthy이고 Pod가 Ready인지 확인합니다. 게이트웨이는 시작할 때 확장 속성(xattr) 지원을 검사하며, 볼륨에 메타데이터를 저장할 수 없으면 종료합니다.
2. bucket을 만들고 작은 object와 큰 object(multipart)를 올린 뒤, 내려받아 checksum을 비교하고 삭제합니다.
3. Argo CD로 Pod를 재시작하고 데이터가 남아 있는지 확인합니다.

## 운영

- **업그레이드:** 새 차트를 벤더링한 뒤 `path`와 `image.tag`를 함께 바꿉니다. 이미지 태그는 차트를 따라가지 않습니다.
- **root 키 교체:** 네임스페이스 `versitygw`의 `versitygw-root` 이름으로 새 값을 봉인해 병합한 뒤 Pod를 재시작합니다. Pod는 바뀐 Secret을 스스로 다시 읽지 않습니다.
- **확장 속성 검사 실패:** `gateway.backend.sidecarDir`를 지정해 메타데이터를 영구 저장소의 별도 디렉터리에 둡니다. 볼륨 마운트가 하나 더 필요합니다.

## 한계

디스크 하나에 복제본 하나입니다. 백업 대상으로 쓰면 안 됩니다. 디스크나 디스크를 export하는 노드가 고장 나면 게이트웨이와 데이터를 사용할 수 없습니다.
