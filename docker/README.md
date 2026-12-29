# Codeplug Studio container

Self-hosting the web app as a plain **static** image: nginx serves the
production bundle with an SPA fallback. The container holds no state — user
projects live in browser storage, so no volumes, safe to restart, scale, and
roll-update. Published by `.github/workflows/docker.yml` to
[`ghcr.io/davideshay/codeplug-studio`](https://github.com/davideshay/codeplug-studio/pkgs/container/codeplug-studio).

```bash
docker run -d --name codeplug-studio -p 8080:80 --restart unless-stopped \
  ghcr.io/davideshay/codeplug-studio:latest
# open http://localhost:8080/
```

## Feeding the /api/* routes (optional)

Studio's repeater-directory, satellite, and geocoding features fetch relative
`/api/*` URLs. The third parties behind them block cross-origin browser calls
(no CORS headers, some require a User-Agent), so the hosted site bridges them
with Cloudflare Pages functions — in any other deployment _your edge_ does it.
The endpoints, all public GETs, if you want to route them in Envoy Gateway or
whatever fronts the app:

| Path (exact/prefix)            | Upstream                                                       | Notes                                                        |
| ------------------------------ | -------------------------------------------------------------- | ------------------------------------------------------------ |
| `/api/celestrak/amateur`       | `celestrak.org/NORAD/elements/gp.php?GROUP=amateur&FORMAT=tle` | fixed URL                                                    |
| `/api/amsat/nasabare`          | `www.amsat.org/tle/current/nasabare.txt`                       | fixed URL                                                    |
| `/api/irts/repeaters`          | `www.irts.ie/dnloads/repeaters_Anytone578.csv`                 | fixed URL                                                    |
| `/api/radioid-static/user.csv` | `radioid.net/static/user.csv`                                  | UA `CodeplugStudio/1.0 (…)`                                  |
| `/api/radioid/dmr/user/`       | `database.radioid.net/api/dmr/user/`                           | pass query                                                   |
| `/api/satnogs/transmitters`    | `db.satnogs.org/api/transmitters/`                             | pass query, default `format=json`                            |
| `/api/nominatim/search`        | `nominatim.openstreetmap.org/search`                           | only `q`&`limit≤10`, force `format=jsonv2`, UA required      |
| `/api/repeaterbook/export`     | —                                                              | return 410 — suspended by RepeaterBook; see template comment |

Without bridges the app is fully usable; those features just show fetch errors.

### Single-container alternative

Build with `--build-arg API_BRIDGES=true` to bake the bridges into nginx
instead (mirrors `vite.config.ts` + `functions/` exactly, incl. the RepeaterBook
410). This is the option for compose/plain-docker hosts without an API gateway;
it re-adds the resolver requirement — point `-e NGINX_RESOLVER=` at a DNS that
can resolve the upstreams (Docker embedded DNS: `127.0.0.11`).

## Kubernetes

The default image is an ordinary static app: port 80, `GET /healthz` for
liveness/readiness, no env, no PVC, no ServiceAccount. TLS and any `/api/*`
routing belong to your ingress (Envoy Gateway), like every other service.
If the cluster forbids root containers, rebuild with
`--build-arg BASE_IMAGE=nginxinc/nginx-unprivileged:1.27-alpine` and listen on
8080 — say so and I'll parameterize it.

## Build args

| Arg                               | Default  | Meaning                                                                  |
| --------------------------------- | -------- | ------------------------------------------------------------------------ |
| `API_BRIDGES`                     | `false`  | `true` = nginx also proxies the `/api/*` feeds (single-container mode).  |
| `BUILD_ENV`                       | `docker` | Footer tag; anything but `prod`/`main` keeps all gated features visible. |
| `BUILD_VERSION`                   | `docker` | Footer version (CI passes the commit sha).                               |
| `VITE_GOOGLE_CLIENT_ID`           | —        | Web OAuth client id enabling Google Drive save/load.                     |
| `VITE_GA_MEASUREMENT_ID`          | —        | GA4 id; unset keeps analytics off.                                       |
| `VITE_FIRMWARE_RELEASE_INDEX_URL` | upstream | `releases.json` for the flasher.                                         |
| `VITE_MESHFLOW_API_BASE_URL`      | upstream | Meshflow API for Nearby → Meshtastic.                                    |

## Caveats

- **Web Serial radio write needs a secure context** — HTTPS (Envoy TLS is
  fine) or `localhost`; plain-HTTP LAN IPs make browsers hide the Serial API.
  Chromium-family browsers only.
- **All user data is keyed to the browser origin.** Changing host or scheme
  (http→https) looks like a brand-new empty app; Google Drive save/load is the
  migration path, so decide your hostname before real use.
- Build args are inlined at image build time, not read at runtime.
