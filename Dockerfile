# ── Stage 1: Build Flutter Web UI + Compile Dart AOT Server Binary ───────────
FROM ghcr.io/cirruslabs/flutter:stable AS builder

WORKDIR /src

# Cache pub dependencies first
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get

# Copy project source and generate Drift/Freezed/JSON artifacts
COPY . .
RUN dart run build_runner build --delete-conflicting-outputs

# 1. Build production Flutter Web panel via ANTIC unified build engine
RUN bash scripts/build.sh --target web --profile production --skip-install --out /src/dist/web

# 2. Compile standalone native antic-server binary (zero Flutter runtime overhead)
RUN dart compile exe bin/antic_server.dart -o /out/antic-server

# ── Stage 2: Minimal Production Runtime Image ────────────────────────────────
FROM debian:bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl libsqlite3-0 \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

COPY --from=builder /out/antic-server /app/antic-server
COPY --from=builder /src/dist/web /app/web

ENV ANTIC_HOST=0.0.0.0 \
    ANTIC_PORT=8420 \
    ANTIC_DATA_DIR=/data \
    ANTIC_WEB_DIR=/app/web

VOLUME ["/data"]
EXPOSE 8420

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD curl -fsS http://127.0.0.1:8420/api/v1/health || exit 1

ENTRYPOINT ["/app/antic-server"]
