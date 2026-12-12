# syntax=docker/dockerfile:1

# shelf and its web app in one container: the Native AOT executable (with vec0.so, sqlite-vec, next to it) and the
# Phoenix release that talks to it (`shelf rpc` for the interactive calls, `shelf <command>` for the long runs).
#
#   docker build --build-arg VERSION=$(git describe --tags) -t shelf .
#   docker run --rm --entrypoint /app/shelf -v "$PWD/books:/library" shelf init /library   # once
#   docker run -d -p 127.0.0.1:4000:4000 \
#     -e SHELF_WEB_TOKEN=secret -e SECRET_KEY_BASE=$(openssl rand -base64 48) \
#     -v "$PWD/books:/library" shelf
#
# The library (books, index.db, installed models) lives in the volume /library; the config files in /config
# (shelf: /config/shelf/config.toml, web app: /config/shelf-web/config.toml). The container listens on 0.0.0.0, so the
# web app needs a token: SHELF_WEB_TOKEN, or server.token in its config file.
#
# rclone is in the image for "Upload to Drive" (docs/web.md) and `shelf import --from rclone:`. It reads
# /config/rclone/rclone.conf, which must be writable for UID 10001: rclone stores renewed tokens there.

# ---- 1. shelf: Native AOT, no Node.js ----
FROM mcr.microsoft.com/dotnet/sdk:10.0 AS shelf
ARG TARGETARCH
# Version of shelf, e.g. v0.5.2 or 0.5.2 (leading "v" is dropped). .git is not in the build context, so pass it in.
ARG VERSION=

# Native AOT needs clang and zlib.
RUN apt-get update \
    && apt-get install -y --no-install-recommends clang zlib1g-dev curl xz-utils ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /src
COPY . .

RUN case "$TARGETARCH" in arm64) RID=linux-arm64 ;; *) RID=linux-x64 ;; esac \
    && tools/fetch-sqlite-vec.sh "$RID" \
    && dotnet publish src/Shelf.Cli/Shelf.Cli.csproj -c Release -r "$RID" -p:PublishAot=true \
       ${VERSION:+-p:Version="${VERSION#v}"} -o /out

# ---- 2. the web app: Elixir release; Node.js only runs `npm ci` for the libraries of the reader ----
FROM hexpm/elixir:1.20.4-erlang-29.1.2-debian-trixie-20261027-slim AS web

RUN apt-get update \
    && apt-get install -y --no-install-recommends build-essential git curl ca-certificates nodejs npm \
    && rm -rf /var/lib/apt/lists/*

ENV MIX_ENV=prod
WORKDIR /web
RUN mix local.hex --force && mix local.rebar --force

COPY web/mix.exs web/mix.lock ./
COPY web/config config
RUN mix deps.get --only prod && mix deps.compile

COPY web/assets assets
COPY web/priv priv
COPY web/lib lib
# The data of pdf.js is copied by assets.setup; the compilers of tailwind and esbuild are downloaded.
RUN mix assets.setup && mix compile && mix assets.deploy && mix release

# ---- 3. runtime ----
FROM debian:trixie-slim AS runtime

# rclone (MIT): copies files to and from a cloud folder. libfontconfig1: SkiaSharp (PDF covers) loads it at runtime. libicu76 and tzdata: the .NET runtime of shelf. The others: Erlang.
RUN apt-get update \
    && apt-get install -y --no-install-recommends libfontconfig1 libicu76 libstdc++6 openssl libncurses6 ca-certificates curl tzdata rclone \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --uid 10001 shelf \
    && mkdir /library /config \
    && chown shelf /library /config

COPY --from=shelf /out/ /app/
COPY --from=web --chown=shelf /web/_build/prod/rel/shelf_web /app/web

ENV LANG=C.UTF-8 \
    XDG_CONFIG_HOME=/config \
    SHELF_BINARY=/app/shelf \
    SHELF_LIBRARY=/library \
    SHELF_WEB_BIND=0.0.0.0 \
    SHELF_WEB_PORT=4000 \
    PHX_SERVER=true

USER shelf
WORKDIR /library
VOLUME ["/library", "/config"]
EXPOSE 4000
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s CMD curl -fsS http://127.0.0.1:4000/healthz || exit 1
ENTRYPOINT ["/app/web/bin/shelf_web", "start"]
