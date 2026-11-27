# syntax=docker/dockerfile:1
#   docker build --build-arg APP=web -t web .     (or APP=docs)
#   docker run -p 3000:3000 web

# ── base: Node + pnpm ───────────────────────────────────────────────────────
FROM node:26-alpine AS base
# Keep this version the same as "packageManager" in the root package.json
RUN npm i -g pnpm@12.16.1
WORKDIR /app

# ── prune: keep only APP + the workspace packages it uses ───────────────────
FROM base AS prune
ARG APP
COPY . .
# Keep this version in line with "turbo" in the root package.json
RUN pnpm dlx turbo@2.11.13 prune "${APP}" --docker

# ── install: dependencies ───────────────────────────────────────────────────
FROM base AS install
# Manifests + pruned lockfile only, so this layer stays cached when source changes
COPY --from=prune /app/out/json/ .
COPY --from=prune /app/out/pnpm-lock.yaml ./
# pnpm settings that --frozen-lockfile depends on
COPY --from=prune /app/.npmrc /app/pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile

# ── build ───────────────────────────────────────────────────────────────────
FROM install AS build
ARG APP
COPY --from=prune /app/out/full/ .
RUN pnpm turbo run build --filter="${APP}"

# ── runtime ─────────────────────────────────────────────────────────────────
FROM node:26-alpine AS runtime
ARG APP
ENV NODE_ENV=production \
    HOSTNAME=0.0.0.0
WORKDIR /app
COPY --from=build /app/apps/${APP}/.next/standalone ./
COPY --from=build /app/apps/${APP}/.next/static ./apps/${APP}/.next/static
COPY --from=build /app/apps/${APP}/public ./apps/${APP}/public
WORKDIR /app/apps/${APP}
USER node
CMD ["node", "server.js"]
