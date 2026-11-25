# ==============================================================================
# Stage 1: Builder (Flutter Web SPA --no-web-resources-cdn)
# ==============================================================================
FROM ghcr.io/cirruslabs/flutter:stable AS builder

ARG PANEL_MODE=private
ARG BACKEND_API_URL=""

WORKDIR /app

COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get

COPY analysis_options.yaml ./
COPY lib ./lib
COPY web ./web

RUN flutter build web --release --no-web-resources-cdn \
    --dart-define=PANEL_MODE=${PANEL_MODE} \
    --dart-define=BACKEND_API_URL=${BACKEND_API_URL}

# ==============================================================================
# Stage 2: Runtime (Lightweight unprivileged Node.js OIDC Proxy + SPA for Cloud Run)
# ==============================================================================
FROM node:22-alpine AS runtime

ENV NODE_ENV=production \
    PORT=8080 \
    STATIC_DIR=/usr/share/awb/html

WORKDIR /app

COPY proxy/server.mjs /app/proxy/server.mjs
COPY --from=builder --chown=node:node /app/build/web /usr/share/awb/html

USER node

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
    CMD node -e "fetch('http://127.0.0.1:' + (process.env.PORT || '8080') + '/healthz').then(r => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"

CMD ["node", "/app/proxy/server.mjs"]
