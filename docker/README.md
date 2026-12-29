# Codeplug Studio container

Self-hosting the web app: nginx serves the production bundle and the same-origin
`/api/*` bridges the app expects, so one container is all you need. Built by
`.github/workflows/docker.yml` and published to
[`ghcr.io/davideshay/codeplug-studio`](https://github.com/davideshay/codeplug-studio/pkgs/container/codeplug-studio).

## Run

```bash
docker run -d --name codeplug-studio -p 8080:80 --restart unless-stopped \
  ghcr.io/davideshay/codeplug-studio:latest
# open http://localhost:8080/
```

Compose:

```yaml
services:
  codeplug-studio:
    image: ghcr.io/davideshay/codeplug-studio:latest
    ports:
      - '8080:80'
    restart: unless-stopped
```

To update, `docker compose pull && docker compose up -d` (tags: `latest`, `main`,
`sha-<commit>`).

## What's in the box

- Static SPA from `npm run build`, served with an SPA fallback.
- Reverse-proxy bridges for the public directory/feed endpoints the UI calls —
  repeater directories (IRTS), DMR contacts (RadioID), satellite TLEs (CelesTrak,
  AMSAT, SatNOGS), and Nominatim address search. These mirror the dev proxy in
  `vite.config.ts` and the Cloudflare functions in `functions/`; when merging
  upstream, check those and keep `docker/nginx.conf` in sync.
- RepeaterBook is **not** proxied: its hosted use is suspended upstream (see the
  comment in `docker/nginx.conf.template`), and the container answers with the same
  “paused” response the hosted site uses.
- Your projects stay in browser storage — the container holds no data, so it is
  stateless and safe to recreate.

## Caveats

- **Web Serial radio write needs a secure context.** `http://localhost:…` is fine;
  a LAN IP over plain HTTP makes browsers hide the Serial API. For LAN use, put
  the container behind a TLS proxy or use a locally trusted cert.
- **Google Drive save/load** only appears if a client id is baked at build time:
  `--build-arg VITE_GOOGLE_CLIENT_ID=…apps.googleusercontent.com` (build args are
  inlined into the bundle, not read at runtime).
- **Analytics / firmware index / Meshflow** default to the upstream public
  services; override with build args below (empty = upstream default; analytics
  stays off unless you set a measurement id).

## Build args

| Arg                               | Default  | Meaning                                                                                   |
| --------------------------------- | -------- | ----------------------------------------------------------------------------------------- |
| `BUILD_ENV`                       | `docker` | Shown in the footer; any value other than `prod`/`main` keeps all gated features visible. |
| `BUILD_VERSION`                   | `docker` | Footer version string (CI passes the commit sha).                                         |
| `VITE_GOOGLE_CLIENT_ID`           | —        | Web OAuth client id for Google Drive.                                                     |
| `VITE_GA_MEASUREMENT_ID`          | —        | GA4 id; leave unset to keep analytics off.                                                |
| `VITE_FIRMWARE_RELEASE_INDEX_URL` | upstream | `releases.json` for the flasher.                                                          |
| `VITE_MESHFLOW_API_BASE_URL`      | upstream | Meshflow API for Nearby → Meshtastic.                                                     |

Build locally (needs Docker with BuildKit):

```bash
docker build -t codeplug-studio .
```

The image listens on **80** and has a `/healthz` healthcheck. The `/api/*` bridges
resolve their upstreams through the resolver in `docker/nginx.conf.template`
(`-e NGINX_RESOLVER=…`, default `127.0.0.11` — Docker's embedded DNS). Use a
different value on `--network host` or Podman, e.g. `-e NGINX_RESOLVER=1.1.1.1`.
