# Colibri setup

How to put a local [Colibri](https://github.com/JustVugg/colibri) server behind
opencode in this image. The image already carries the client side; this page is
about the server side and the URLs that connect the two.

## What Colibri is here

A local OpenAI-compatible gateway (`coli serve`) that runs a quantized model on
the host CPU/GPU. opencode talks to it over `/v1`. The image uses the
`@khalilgharbaoui/opencode-colibri` plugin, which reads `/v1/models` and
`/health` so the model list and context size come from the server itself.

## 1. Get Colibri and a model

```sh
git clone https://github.com/JustVugg/colibri
cd colibri
python3 c/coli setup --list          # models against this machine
python3 c/coli setup --yes           # downloads the recommendation
```

Weights go to `~/colibri-models` by default and are 19 GB to 1.6 TB. Never put
them under `/mnt/c` on WSL.

A setup already on disk looks like `~/.local/share/colibri` (state, logs, run
configuration).

## 2. Configure the listen address

`coli setup` writes the run configuration; `coli start` starts it. The port
matters: use **8765**, not the default 8000.

```sh
cd colibri
COLI_API_KEY=change-me \
python3 c/coli setup --host 0.0.0.0 --port 8765 --ctx 262144 --no-start
python3 c/coli start --background --no-browser
```

- 8765 keeps clear of opencode's vLLM discovery, which polls
  `127.0.0.1:8000` and can fill Colibri's limit of 8 connections per address.
- A bind beyond `127.0.0.1` is refused without `COLI_API_KEY`. For a LAN-only
  box you can set `COLI_ALLOW_INSECURE_BIND=1` instead, but then anyone on the
  LAN can use the model.
- `--host 0.0.0.0` is only needed for other machines (including containers).
  A same-host opencode is fine with the default `127.0.0.1`.
- `--ctx` sets the context the engine holds. The plugin reads the served value
  from `/health` and `/v1/models`.
- `--kv-slots N` with `N > 1` gives each opencode session its own cache slot;
  without it sessions evict each other's cached prompt.
- Behind a reverse proxy, add its name with `--allowed-host` (or
  `COLI_ALLOWED_HOSTS`) so the DNS-rebinding guard accepts the `Host` header.

Without `coli setup` (a model directory you already have):

```sh
cd colibri/c
./coli serve --model /nvme/qwen36 --model-id qwen3.6 --kv-slots 3 \
  --ctx 65536 --host 0.0.0.0 --port 8765
```

`COLI_API_KEY` in the environment is picked up by `serve`; set `COLIBRI_API_KEY`
to the same value for opencode, and the plugin sends it as `Authorization:
Bearer`.

## 3. Check it

```sh
curl -s http://127.0.0.1:8765/v1/models | jq '.data[].id'
curl -s http://127.0.0.1:8765/health
curl -s http://127.0.0.1:8765/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{"model":"qwen3.6","max_tokens":16,"messages":[{"role":"user","content":"say ok"}]}'
```

The model id printed by `/v1/models` is what goes after the provider prefix in
opencode (`colibri/<model-id>`). The browser chat UI is at
`http://<host>:8765/`.

## 4. opencode side

The image bakes `/root/.config/opencode/opencode.json`:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "model": "colibri/qwen3.6-colibri",
  "plugins": [
    {
      "package": "@khalilgharbaoui/opencode-colibri",
      "options": {
        "baseURL": "http://192.168.43.2:8765/v1",
        "models": {
          "qwen3.6-colibri": { "context": 262144, "output": 8192 }
        }
      }
    }
  ],
  "providers": {
    "chat": {
      "name": "chat.salamander-jewelry.net",
      "env": ["CHAT_API_KEY"],
      "package": "@opencode/ai/providers/openai-compatible",
      "settings": { "baseURL": "https://chat.salamander-jewelry.net/v1" },
      "models": {
        "qwen3.6-colibri": {
          "name": "qwen3.6-colibri (LAN)",
          "limit": { "context": 262144, "output": 8192 }
        }
      }
    }
  }
}
```

The `models` plugin option is a fallback: the plugin registers the provider from
it when the server is down, and replaces it with the live `/v1/models` list when
the server answers. Without it, Colibri disappears from the model picker.

Two endpoints, one plugin and one native provider:

| Provider | Endpoint | How |
|---|---|---|
| `colibri` | `http://192.168.43.2:8765/v1` | `@khalilgharbaoui/opencode-colibri` plugin, model list from the server |
| `chat` | `https://chat.salamander-jewelry.net/v1` | native `providers.chat`, model listed explicitly |

The bundled plugin hard-codes its provider id to `colibri`, so the LAN endpoint
uses the separate `chat` id from OpenCode's native `providers` map. Add more ids
under `providers.chat.models` if the gateway serves them. `CHAT_API_KEY` is read
from the opencode environment; never place it in `opencode.json`.

`/root/.config/opencode/agents/local.md` is a short-prompt, shell-only agent for
the CPU model, where a full `build` prompt can take many minutes on the first
turn.

## 5. Networking from the container

`127.0.0.1` inside the container is the container, not the host, so the baked
config uses `192.168.43.2:8765`. The gateway must bind `0.0.0.0`. Two options:

- Run with `docker run -it --privileged --network host myridia/opencode bash`;
  the host address still resolves, and `127.0.0.1:8765` reaches the server too.
- Leave the default bridge network — the baked host address reaches the server
  at `192.168.43.2:8765`. The `chat/qwen3.6-colibri` provider points at the LAN
  address `192.168.80.241`.

For any other host, publish the port (`-p 8765:8765` is not enough by itself —
the server must bind `0.0.0.0`) and set the reachable host IP in the config.

## 6. TLS for the LAN instance

`*.salamander-jewelry.net` is signed by the local `minica` root
(`CN=minica root ca 5f23cb`). The image installs the public root from
`certs/minica.pem` and sets `NODE_EXTRA_CA_CERTS`, so Bun/Node and `curl` trust
it. Outside this image, do the same on the machine running opencode:

```sh
export NODE_EXTRA_CA_CERTS=/path/to/minica.pem
```

Never copy `minica-key.pem`; only the root certificate belongs with the client.

## 7. Problems

| Symptom | Cause |
|---|---|
| `connection refused` on 8765 | server not started, or started on 8000 — check `--port` in the setup configuration |
| `Colibri is not answering at ...` | the plugin's baseURL does not match the running port |
| certificate error | `NODE_EXTRA_CA_CERTS` missing the minica root |
| empty `/v1/models` | no model loaded, or `setup` did not finish |
| requests stall or fail after a while | another client (opencode's vLLM poll on 8000) filled the connection limit; move Colibri to 8765 |
| very slow first answer | CPU inference; prefill of a long prompt, use the `local` agent |
| `refusing to bind 0.0.0.0 …` | set `COLI_API_KEY` or `COLI_ALLOW_INSECURE_BIND=1` |

The image ships no model and never starts the server. Start it on the host; the
container only carries the client configuration.
