# Hermes Music (Docker)

[![Docker image](https://github.com/gadgetgab3/Hermes-Music/actions/workflows/docker-publish.yml/badge.svg)](https://github.com/gadgetgab3/Hermes-Music/actions/workflows/docker-publish.yml)

A song request page that connects to Sour Player. Anyone on the network or Tailscale types a song,
album or artist, and Hermes identifies it, downloads it with `yt-dlp` and drops it into your music
folder, so Navidrome, Jellyfin and similar servers pick it up.

This repository runs the [Umbrel Hermes Music app](https://github.com/Urmomnumber1/hermes-umbrel-store)
as a plain Docker container — **no umbrelOS required**. The image contains only the app; `ffmpeg`,
`ffprobe`, `yt-dlp` and Claude Code are downloaded once into `/data/tools` on first start.

## Quick start

```bash
git clone https://github.com/gadgetgab3/Hermes-Music.git
cd Hermes-Music

cp .env.example .env      # set MUSIC_DIR to your library
docker compose up -d
docker compose logs -f    # wait for "Hermes Music on 3000"
```

Open <http://localhost:3340>, go to **Config**, pick a model, set a PIN.

> **Ports: 3340 on the host, 3000 inside the container.** The app always listens on 3000 *inside*
> its container; `3340:3000` publishes that as 3340 on your machine, so `http://localhost:3000`
> will not answer. Point your browser and Sour Player at `http://<host-ip>:3340`. To serve it on
> 3000 instead, set `HERMES_PORT=3000` in `.env`.

The clone directory is `Hermes-Music` (repo name), so `cd hermes-music` won't work. `MUSIC_DIR`
defaults to `./music` inside the checkout, so the stack comes up either way — point it at your real
library before requesting songs, or they land in the local folder.

### Without compose

```bash
docker run -d --name hermes-music --restart unless-stopped \
  -p 3340:3000 \
  -v "$PWD/data:/data" \
  -v /path/to/music:/music \
  --add-host host.docker.internal:host-gateway \
  ghcr.io/gadgetgab3/hermes-music:latest
```

`-u 0` is implied (the app must start as root; it drops to uid 1000 by itself).

## Choosing a model

The app needs something to identify songs. Both options are set in **Config**:

- **Claude Code** — on any computer with Claude Code, run `claude setup-token`, paste the token.
  Uses your Claude subscription.
- **Local model** — an OpenAI-compatible server: Ollama, llama.cpp, LM Studio. If Ollama runs on
  the Docker host, use `http://host.docker.internal:11434/v1` (already wired up via `extra_hosts`);
  if it's another container, use its service name.

## Your music library

Set `MUSIC_DIR` in `.env`. Point it at the folder Navidrome/Jellyfin already reads and new downloads
appear there immediately.

`start.sh` runs `chown -R 1000:1000` over `/music` (in the background) so the app can write into
existing artist folders. Don't point `MUSIC_DIR` at a folder where that would be unwelcome, and
give the app write access:

```bash
sudo chown -R 1000:1000 /path/to/music   # once, if existing files are owned by someone else
```

## Configuration

Everything lives in `/data` (`HERMES_DATA_DIR`, default `./data`):

| Path | What |
| --- | --- |
| `config.json` | settings, tokens, PIN (secrets encrypted at rest) |
| `requests.json`, `*.json` | queue and history |
| `tools/` | downloaded ffmpeg, yt-dlp, Claude Code, uv |
| `staging/`, `video-cache/`, `sour-web/` | working space |
| `yt-cookies.txt` | optional cookies if YouTube asks for a login |

Back the folder up; deleting it loses settings, history and forces the tools to be re-downloaded.

| Env | Default | Meaning |
| --- | --- | --- |
| `HERMES_IMAGE` | — | image to run (see below) |
| `HERMES_PORT` | `3340` | **host** port; the app itself always listens on 3000 inside the container |
| `MUSIC_DIR` | `./music` | music library |
| `HERMES_DATA_DIR` | `./data` | state + tools |
| `HM_VERSION` | image version | version string in the UI and User-Agent |
| `NAVIDROME_URL` | — | optional, prefills the Navidrome address |
| `TZ` | `UTC` | container timezone |

## Updating

```bash
docker compose pull
docker compose up -d
```

App state survives updates. A newer app version normally needs nothing from you: the image already
contains the code.

## Releasing a new app version

The code is not vendored. The `Dockerfile` fetches `anjalo-hermes/requests-app` from the app repo at
a pinned commit, so a release is two edits:

1. `Dockerfile`: bump `HERMES_VERSION` and `HERMES_COMMIT` defaults.
2. `.github/workflows/docker-publish.yml`: same two defaults in the `workflow_dispatch` inputs
   (they exist so you can also build an arbitrary version from the Actions tab).

Then tag and push:

```bash
git commit -am "Hermes Music 3.18.0"
git tag v3.18.0
git push origin main --tags
```

Actions builds `ghcr.io/<owner>/hermes-music:3.18.0`, `:3.18` and `:latest`.
For `workflow_dispatch`, fill in the version and commit SHA and run the workflow.

## Building locally

```bash
docker build -t hermes-music:dev .
HERMES_IMAGE=hermes-music:dev docker compose up -d
```

## Security notes

- The request page has **no login by design** — guests are supposed to use it. Only the admin/config
  area is protected, by a PIN you set in Config.
- The app serves plain HTTP on 3000 inside the container (published as `HERMES_PORT`). For
  access outside the LAN, put Caddy/nginx in front with TLS.
- Tokens are stored in `/data/config.json`; treat that folder as sensitive.

## Troubleshooting

- **`http://localhost:3000` doesn't answer, `:3340` does.** Working as designed — 3000 is the
  container's internal port. Use `HERMES_PORT` (default 3340) on the host, or set
  `HERMES_PORT=3000` to publish on 3000.
- **`failed to connect to the docker API at unix:///var/run/docker.sock`.** The Docker daemon isn't
  running or you lack socket access:
  ```bash
  sudo systemctl enable --now docker
  sudo usermod -aG docker "$USER"    # then log out/in, or `newgrp docker`
  ```
- **`permission denied` on the socket after `usermod`.** The group is set but the shell predates it —
  open a new terminal.
- **The Worker line says tools aren't ready yet.** First start downloads ffmpeg, yt-dlp and Claude
  Code into `/data/tools`. `docker compose logs -f` shows progress; no account or apt packages needed.
- **Downloads land in the checkout instead of the library.** `MUSIC_DIR` wasn't set in `.env`.
- **Songs download but the player doesn't see them.** Point Navidrome/Jellyfin at the same
  `MUSIC_DIR`, make it writable by uid 1000, and trigger a library rescan.

## Layout

```
Dockerfile                 # builds the image, app code fetched at build time
docker-compose.yml         # what users run
.env.example               # copy to .env
.github/workflows/         # build & push to GHCR
```

`app_proxy`, the `${APP_DATA_DIR}`/`${UMBREL_ROOT}` paths and the "re-download the code on start"
snippet from the umbrel app store are umbrelOS plumbing and are replaced here by a port mapping,
ordinary bind mounts, and a plain build.

## Credits & license

Hermes Music is by the Hermes authors — see the
[app store repo](https://github.com/Urmomnumber1/hermes-umbrel-store) and
[this fork](https://github.com/Alobinae/hermes-umbrel-store). This packaging is distributed under
the **GNU GPL v3** (see [LICENSE](LICENSE)), matching the app it runs.
