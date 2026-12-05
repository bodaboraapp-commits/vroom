# Virtual Stage — production container.
#
# Multi-stage build: compile the Phoenix release (assets + digested static files)
# in the builder, then ship only the release into a slim runtime image.
#
#   docker build -t virtual-stage .
#   docker run -p 4000:4000 \
#     -e SECRET_KEY_BASE=$(mix phx.gen.secret) \
#     -e DATABASE_URL=ecto://postgres:postgres@db:5432/virtual_stage_prod \
#     -e PHX_HOST=localhost \
#     virtual-stage
#
# The container runs pending migrations on boot (RUN_MIGRATIONS=1) and exposes
# an unauthenticated GET /health endpoint for load balancers.

ARG ELIXIR_IMAGE=elixir:1.20.3-otp-29-slim

FROM ${ELIXIR_IMAGE} AS build

ENV MIX_ENV=prod \
    LANG=C.UTF-8

RUN apt-get update && \
    apt-get install -y --no-install-recommends build-essential git ca-certificates curl nodejs npm && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /app

RUN mix local.hex --force && mix local.rebar --force

COPY mix.exs mix.lock ./
RUN mix deps.get --only prod

COPY config config
COPY lib lib
COPY priv priv
COPY assets assets
COPY rel rel

RUN npm ci --prefix assets

RUN mix deps.compile
RUN mix compile
RUN mix assets.deploy
RUN mix release

FROM debian:bookworm-slim AS app

ENV LANG=en_US.UTF-8 \
    LANGUAGE=en_US:en \
    LC_ALL=en_US.UTF-8 \
    PHX_SERVER=true \
    PORT=4000 \
    RUN_MIGRATIONS=1

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      ca-certificates \
      curl \
      libncurses6 \
      libstdc++6 \
      libtinfo6 \
      locales \
      openssl && \
    sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && \
    locale-gen && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /app

RUN useradd --create-home --shell /bin/sh app && chown -R app:app /app

COPY --from=build --chown=app:app /app/_build/prod/rel/virtual_stage ./

RUN chmod +x /app/bin/server /app/bin/migrate /app/bin/seed /app/bin/virtual_stage

USER app

EXPOSE 4000

HEALTHCHECK --interval=30s --timeout=5s --start-period=25s --retries=3 \
  CMD curl -fsS "http://127.0.0.1:${PORT}/health" || exit 1

CMD ["/app/bin/server"]
