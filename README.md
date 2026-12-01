<img src="opencode_docker.svg" alt="opencode_docker" width="120">

## ![Docker Opencode](pages/public/img/icon_512x512.png) 

Docker Opencode

## How to use 
1. Run this command in a OSC52-compatible terminal like Kitty, Wezterm or Alacritty
```
docker run -it --privileged myridia/opencode bash
```

2. Type into the Terminal: 
```
opencode
```

### Local Colibri server

Setup guide: [`colibri.md`](colibri.md). The image ships the Colibri provider plugin pointed at a `coli serve`:

- base URL `http://192.168.43.2:8765/v1`
- model `colibri/qwen3.6-colibri`, set as the default
- a fallback model entry, so Colibri stays in the picker when the server is down
- agent `local` — short prompt, shell only, for the slower CPU model

`192.168.43.2` is the host address reachable from the container; the gateway must
bind `0.0.0.0`. Running with `--network host` works too.

The LAN instance is configured as a second provider, `chat/qwen3.6-colibri`
(`https://chat.salamander-jewelry.net/v1`). It is a local plugin
(`config/plugins/chat`) that registers provider id `chat` over the plain
`openai-compatible` package, because the bundled plugin fixes its provider id to
`colibri` — a second entry of that package would collide with the first rather
than add a provider. The local plugin reads `/v1/models` at the LAN URL and
falls back to `qwen3.6-colibri` when the server is unreachable.

The minica root of `*.salamander-jewelry.net` is baked in from
`certs/minica.pem`, so both `curl` and opencode (Bun/Node via
`NODE_EXTRA_CA_CERTS`) trust that endpoint. To serve your own `coli serve`
instead, bind it to the LAN and override the URL in
`~/.config/opencode/opencode.json`:

```
cd colibri/c && COLI_API_KEY=<key> ./coli serve --host 0.0.0.0 --model <dir> --kv-slots 3
```

`coli serve` refuses a non-loopback bind without `COLI_API_KEY`
(`COLI_ALLOW_INSECURE_BIND=1` overrides). Set `COLIBRI_API_KEY` to the same
value in the opencode environment; the plugin sends it as `Authorization:
Bearer`.

### Docker-in-Docker

The image ships `docker.io` + `docker-cli`; the entrypoint starts its own
`dockerd`, so with `--privileged` you can build and run nested containers
right inside the shell:

```
docker ps
docker build -t foo .
```

### Example with kitty and mount my folder ai to the docker home root directory 
```
kitty docker run -it --privileged -v /home/veto/ai:/root/ai  myridia/opencode bash
```

### Example on Mac 
```
docker run -it --privileged -v /Users/veto/webs:/home/veto/webs  myridia/opencode bash
```

## Enter into the Terminal
```
opencode
```


## Extra Repository ##
```
 git remote add codeberg ssh://git@codeberg.org/veto/opencode_docker
 git push codeberg -f

```
