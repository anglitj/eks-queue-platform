# One image for web, worker and migrations. Kubernetes picks the command.
# trixie = Debian 13. The default (12) has a critical zlib issue that won't be fixed there.

FROM node:24.24.0-trixie-slim AS base
WORKDIR /app
COPY package.json package-lock.json ./

# Compile. TypeScript and the type packages stay behind in this stage.
FROM base AS build
RUN npm ci
COPY tsconfig.json tsconfig.build.json ./
COPY src ./src
RUN npm run build

# Install only what the app needs at runtime.
FROM base AS deps
RUN npm ci --omit=dev

FROM node:24.24.0-trixie-slim
ENV NODE_ENV=production
WORKDIR /app

# npm isn't used at runtime. Removing it also removes its vulnerabilities from scans.
RUN rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx /opt/yarn*

COPY package.json ./
COPY --from=deps /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
COPY migrations ./migrations
# Amazon's public RDS certificates for Singapore, so the app can check it reached the real
# database. From https://truststore.pki.rds.amazonaws.com
COPY certs ./certs

# The "node" user, as a number: Kubernetes' runAsNonRoot check can't verify a name.
USER 1000

# The [ ] form runs node directly as PID 1, so it receives SIGTERM. "npm start" or a
# plain string would put npm or a shell in between, and the signal could be lost.
CMD ["node", "dist/server.js"]
