# syntax=docker/dockerfile:1
# Codeplug Studio — self-hosted container.
#
# Two stages: a Node production build, then nginx serving the static bundle —
# a plain static app behind your ingress, like any other. The /api/* feed
# bridges the hosted Cloudflare Pages deployment provides are opt-in
# (--build-arg API_BRIDGES=true) for single-container hosts. See docker/README.md.

FROM node:22-alpine AS build
WORKDIR /app

# Dependencies first, so source edits don't invalidate the npm install layer.
COPY package.json package-lock.json .npmrc ./
RUN npm ci --no-audit --no-fund

# App source. `npm run build` regenerates src/**/dictionary.generated.ts from
# data/dictionaries, so data/, scripts/, src/ and public/ must all be in context
# (see .dockerignore).
COPY . .

# Everything below is baked into the bundle at build time (Vite inlines import.meta.env).
# Empty VITE_* values fall back to the app's own public defaults — set them only to
# override (docker/README.md lists the flags). BUILD_ENV other than 'prod'/'main'
# leaves every gated feature visible (src/app/services/prodFeatureGate.ts).
ARG BUILD_ENV=docker
ARG BUILD_VERSION=docker
ARG VITE_GOOGLE_CLIENT_ID=
ARG VITE_GA_MEASUREMENT_ID=
ARG VITE_FIRMWARE_RELEASE_INDEX_URL=
ARG VITE_MESHFLOW_API_BASE_URL=
ENV BUILD_ENV=$BUILD_ENV \
    BUILD_VERSION=$BUILD_VERSION \
    VITE_GOOGLE_CLIENT_ID=$VITE_GOOGLE_CLIENT_ID \
    VITE_GA_MEASUREMENT_ID=$VITE_GA_MEASUREMENT_ID \
    VITE_FIRMWARE_RELEASE_INDEX_URL=$VITE_FIRMWARE_RELEASE_INDEX_URL \
    VITE_MESHFLOW_API_BASE_URL=$VITE_MESHFLOW_API_BASE_URL

RUN npm run build

FROM nginx:1.27-alpine

# Default: static-only nginx — plain server blocks, no resolver, no proxying.
# Set API_BRIDGES=true to instead ship the /api/* feed bridges (rendered by the
# official image's NGINX_* template mechanism; override NGINX_RESOLVER for the
# DNS of the network it runs on — Docker embedded DNS is 127.0.0.11).
ARG API_BRIDGES=false
ENV NGINX_RESOLVER=127.0.0.11
COPY docker/nginx.conf /etc/nginx/conf.d/10-codeplug.conf
COPY docker/nginx.conf.template /etc/nginx/templates/20-codeplug-bridges.conf.template
RUN rm /etc/nginx/conf.d/default.conf \
 && if [ "$(printf '%s' "$API_BRIDGES" | tr '[:upper:]' '[:lower:]')" = "true" ]; then \
        rm /etc/nginx/conf.d/10-codeplug.conf; \
    else \
        rm /etc/nginx/templates/20-codeplug-bridges.conf.template; \
    fi
COPY --from=build /app/dist /usr/share/nginx/html
EXPOSE 80
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
    CMD wget -qO /dev/null http://127.0.0.1/healthz || exit 1
