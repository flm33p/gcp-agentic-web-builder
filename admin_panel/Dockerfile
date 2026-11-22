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
# Stage 2: Runtime (Lightweight unprivileged Nginx SPA for Cloud Run)
# ==============================================================================
FROM nginxinc/nginx-unprivileged:1.27-alpine AS runtime

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=builder --chown=101:101 /app/build/web /usr/share/nginx/html

USER 101

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
    CMD wget -qO- http://127.0.0.1:8080/healthz >/dev/null || exit 1

CMD ["nginx", "-g", "daemon off;"]
