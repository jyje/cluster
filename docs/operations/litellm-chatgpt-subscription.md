# ChatGPT subscription (Codex) in LiteLLM

[한국어](litellm-chatgpt-subscription-ko.md)

LiteLLM serves the models of the owner's ChatGPT plan through its built-in `chatgpt` provider. No OpenAI API key is involved, and usage counts against the limits of the plan.

## How the models are told apart

| Name in LiteLLM | Provider | Paid by |
| --- | --- | --- |
| `chatgpt/gpt-*` | `chatgpt` | ChatGPT plan |
| `nvidia/*` | `nvidia_nim` | NVIDIA NIM key |
| `copilot-*` | `github_copilot` | GitHub Copilot plan |

Clients must send the full name with the prefix. A bare name such as `gpt-6.2-sol` is rejected and never falls back to another provider. In a reply, the `model` field can show the name without the prefix.

## How it works

| Part | Where |
| --- | --- |
| Model entries | `proxy_config.model_list` in `clusters/r4spi/apps/litellm.yaml` |
| Login file `auth.json` | PersistentVolumeClaim `litellm-chatgpt-auth`, mounted at `/chatgpt-auth` in every replica |
| Settings | `CHATGPT_TOKEN_DIR` and `CHATGPT_DEFAULT_INSTRUCTIONS` in `extraEnvVars` |

## Sign in

This step is done by hand and is not in git. OpenAI asks a person to approve the login, and LiteLLM replaces the refresh token each time it is used, so a sealed copy would soon stop working.

1. In the ChatGPT security settings, allow device code login.
2. Run the command below. Open the address it prints, sign in and enter the code. Never share the code.

   ```bash
   kubectl -n ollama-system exec -it deploy/litellm -c litellm -- sh -c 'umask 077; python -c "from litellm.llms.chatgpt.authenticator import Authenticator; Authenticator().get_access_token()"'
   ```

3. Send a short request to `chatgpt/gpt-6-luna`. If LiteLLM answers that there are no healthy deployments, restart the Deployment once.

Use a login made only for LiteLLM. Do not copy `~/.codex/auth.json`, because the Codex CLI and LiteLLM would invalidate each other's refresh token.

Until someone signs in, only the `chatgpt/` models fail. All other models keep working.

## Sign in again

Do this when the log shows `ChatGPT refresh token failed, re-login required`. Remove the old file, then repeat the steps above:

```bash
kubectl -n ollama-system exec deploy/litellm -c litellm -- rm /chatgpt-auth/auth.json
```

To stop using the subscription, remove the file and sign the session out in the ChatGPT security settings.

## Limits

- All callers share one ChatGPT account. A key without a model list can use these models too, so give keys an explicit model list when other people use them.
- The usage limit of the plan is shared with the Codex CLI and app of the same account. When it is used up, all `chatgpt/` models answer `429` with `usage_limit_reached` until the reset time in the message.
- LiteLLM records no cost for these models, so `max_budget` has no effect. Use `rpm_limit` or `tpm_limit`.
- `temperature` and `top_p` are dropped, because these reasoning models do not support them. Output token limits work.
- The models a plan offers change often. Check the [Codex model list](https://learn.chatgpt.com/docs/models) before adding or removing one.
