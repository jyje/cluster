# LiteLLM에서 ChatGPT 구독(Codex) 사용

[English](litellm-chatgpt-subscription.md)

LiteLLM은 내장 `chatgpt` 프로바이더로 소유자의 ChatGPT 요금제 모델을 제공합니다. OpenAI API 키는 쓰지 않으며, 사용량은 요금제 한도에서 차감됩니다.

## 모델 구분

| LiteLLM 이름 | 프로바이더 | 비용 부담 |
| --- | --- | --- |
| `chatgpt/gpt-*` | `chatgpt` | ChatGPT 요금제 |
| `nvidia/*` | `nvidia_nim` | NVIDIA NIM 키 |
| `copilot-*` | `github_copilot` | GitHub Copilot 요금제 |

클라이언트는 접두사를 포함한 전체 이름을 보내야 합니다. `gpt-6.2-sol`처럼 접두사가 없는 이름은 거부되며, 다른 프로바이더로 넘어가지 않습니다. 응답의 `model` 필드에는 접두사 없는 이름이 표시될 수 있습니다.

## 구성

| 항목 | 위치 |
| --- | --- |
| 모델 항목 | `clusters/r4spi/apps/litellm.yaml`의 `proxy_config.model_list` |
| 로그인 파일 `auth.json` | PersistentVolumeClaim `litellm-chatgpt-auth`, 모든 복제본의 `/chatgpt-auth`에 마운트 |
| 설정 | `extraEnvVars`의 `CHATGPT_TOKEN_DIR`, `CHATGPT_DEFAULT_INSTRUCTIONS` |

## 로그인

이 단계는 직접 수행하며 git에 남지 않습니다. OpenAI가 사람의 승인을 요구하고, LiteLLM이 refresh token을 쓸 때마다 새것으로 바꾸므로 봉인해 둔 사본은 곧 쓸 수 없게 됩니다.

1. ChatGPT 보안 설정에서 기기 코드 로그인을 허용합니다.
2. 아래 명령을 실행합니다. 출력된 주소를 열어 로그인하고 코드를 입력합니다. 코드는 절대 공유하지 않습니다.

   ```bash
   kubectl -n ollama-system exec -it deploy/litellm -c litellm -- sh -c 'umask 077; python -c "from litellm.llms.chatgpt.authenticator import Authenticator; Authenticator().get_access_token()"'
   ```

3. `chatgpt/gpt-6-luna`로 짧은 요청을 보냅니다. 정상 배포가 없다는 응답이 오면 Deployment를 한 번 재시작합니다.

LiteLLM 전용으로 새로 로그인합니다. `~/.codex/auth.json`을 복사하면 Codex CLI와 LiteLLM이 서로의 refresh token을 무효로 만듭니다.

로그인 전에는 `chatgpt/` 모델만 실패하고 다른 모델은 그대로 동작합니다.

## 다시 로그인

로그에 `ChatGPT refresh token failed, re-login required`가 보이면 기존 파일을 지우고 위 단계를 반복합니다.

```bash
kubectl -n ollama-system exec deploy/litellm -c litellm -- rm /chatgpt-auth/auth.json
```

구독 사용을 중단하려면 파일을 지우고 ChatGPT 보안 설정에서 해당 세션을 로그아웃합니다.

## 제한

- 모든 호출자가 하나의 ChatGPT 계정을 함께 씁니다. 모델 목록을 지정하지 않은 키도 이 모델을 쓸 수 있으므로, 다른 사람이 쓰는 키에는 모델 목록을 지정합니다.
- 요금제 사용 한도는 같은 계정의 Codex CLI, 앱과 함께 씁니다. 한도를 다 쓰면 메시지에 적힌 초기화 시각까지 모든 `chatgpt/` 모델이 `usage_limit_reached`와 함께 `429`로 응답합니다.
- LiteLLM은 이 모델의 비용을 기록하지 않아 `max_budget`이 동작하지 않습니다. `rpm_limit`이나 `tpm_limit`을 사용합니다.
- 이 추론 모델들이 지원하지 않는 `temperature`와 `top_p`는 제거됩니다. 출력 토큰 제한은 정상 동작합니다.
- 요금제에서 제공하는 모델은 자주 바뀝니다. 추가하거나 제거하기 전에 [Codex 모델 목록](https://learn.chatgpt.com/docs/models)을 확인합니다.
