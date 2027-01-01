# Codeplug Studio container

Self-hosting the web app as **one container**: nginx serves the production
bundle (SPA fallback, cache headers) and bridges the app's `/api/*` feed calls
to their public upstreams, so every feature works from a single pod behind a
single route — the same job the hosted site's Cloudflare Pages functions do.
The container holds **no state**: user projects live in browser storage, so no
volumes are needed and restarts/rollouts are free. Built by
`.github/workflows/docker.yml` to
[`ghcr.io/davideshay/codeplug-studio`](https://github.com/davideshay/codeplug-studio/pkgs/container/codeplug-studio).

```bash
docker run -d --name codeplug-studio -p 8080:80 --restart unless-stopped \
  ghcr.io/davideshay/codeplug-studio:latest
# open http://localhost:8080/
```

## Runtime configuration

One env var, and only off Docker's own network:

| Env              | Default      | When to set                                                                                                                           |
| ---------------- | ------------ | ------------------------------------------------------------------------------------------------------------------------------------- |
| `NGINX_RESOLVER` | `127.0.0.11` | Kubernetes / Podman / host networking: your DNS ClusterIP (`kubectl -n kube-system get svc kube-dns -o jsonpath='{.spec.clusterIP}'`) |

Everything else (analytics, Google Drive OAuth id, firmware/meshflow URLs) is
Vite-baked at image build time via the build args below — CI reads them from
repo _Variables_, so set them there, not at runtime.

## What the container bridges

`docker/nginx.conf.template` mirrors `vite.config.ts` + `functions/` — re-check
after upstream merges. Table for reference (also what you'd need if you ever
move the bridges into your gateway instead):

| Path (exact/prefix)            | Upstream                                                       | Notes                                                   |
| ------------------------------ | -------------------------------------------------------------- | ------------------------------------------------------- |
| `/api/celestrak/amateur`       | `celestrak.org/NORAD/elements/gp.php?GROUP=amateur&FORMAT=tle` | fixed URL                                               |
| `/api/amsat/nasabare`          | `www.amsat.org/tle/current/nasabare.txt`                       | fixed URL                                               |
| `/api/irts/repeaters`          | `www.irts.ie/dnloads/repeaters_Anytone578.csv`                 | fixed URL                                               |
| `/api/radioid-static/user.csv` | `radioid.net/static/user.csv`                                  | UA `CodeplugStudio/1.0 (…)`                             |
| `/api/radioid/dmr/user/`       | `database.radioid.net/api/dmr/user/`                           | pass query                                              |
| `/api/satnogs/transmitters`    | `db.satnogs.org/api/transmitters/`                             | pass query, default `format=json`                       |
| `/api/nominatim/search`        | `nominatim.openstreetmap.org/search`                           | only `q`&`limit≤10`, force `format=jsonv2`, UA required |
| `/api/repeaterbook/export`     | —                                                              | 410 — suspended by RepeaterBook; do not proxy directly  |

## Kubernetes

`k8s/codeplug.yaml` + `k8s/codeplug-httproute.yaml` in this package:
Namespace, Deployment (`:latest`, probes on `/healthz`, one env var), Service,
and one HTTPRoute to the Service. If the cluster forbids root containers, the
stock nginx base needs a one-arg rebuild on `nginxinc/nginx-unprivileged`
(listens 8080) — ask before you need it.

## Build args

| Arg                               | Default  | Meaning                                                                  |
| --------------------------------- | -------- | ------------------------------------------------------------------------ |
| `BUILD_ENV`                       | `docker` | Footer tag; anything but `prod`/`main` keeps all gated features visible. |
| `BUILD_VERSION`                   | `docker` | Footer version (CI passes the commit sha).                               |
| `VITE_GOOGLE_CLIENT_ID`           | —        | Web OAuth client id enabling Google Drive save/load.                     |
| `VITE_GA_MEASUREMENT_ID`          | —        | GA4 id; unset keeps analytics off.                                       |
| `VITE_FIRMWARE_RELEASE_INDEX_URL` | upstream | `releases.json` for the flasher.                                         |
| `VITE_MESHFLOW_API_BASE_URL`      | upstream | Meshflow API for Nearby → Meshtastic.                                    |

## Caveats

- **Web Serial radio write needs a secure context** — HTTPS (your gateway's TLS
  is fine) or `localhost`; plain-HTTP LAN IPs make browsers hide the Serial
  API. Chromium-family browsers only.
- **All user data is keyed to the browser origin.** Changing host or scheme
  (http→https) looks like a brand-new empty app; Google Drive save/load is the
  migration path, so pick your hostname before real use.
- Image listens on **80**; `/healthz` is the healthcheck endpoint.
