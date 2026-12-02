# --- Build Stage ---
FROM node:26-alpine AS builder

WORKDIR /app

# Install build dependencies for native modules (pg, etc.)
RUN apk add --no-cache python3 make g++

# Copy package files
COPY package*.json ./

# Install ALL dependencies
RUN npm ci

# Copy source code
COPY . .

# Prune dev dependencies
RUN npm prune --omit=dev

# --- Runner Stage ---
FROM node:26-alpine

WORKDIR /app

# Install runtime utilities.
# postgresql16-client provides pg_dump and psql: the backup-recovery service
# spawns them for backup and restore. Without it createFullBackup dies with
# `spawn pg_dump ENOENT` and no backup is ever written to BACKUP_DIR.
# The version matches the postgres:16-alpine server the backend talks to.
RUN apk add --no-cache curl wget bash postgresql16-client

# Create pistisai user with UID 1001
RUN addgroup -g 1001 -S pistisai && \
    adduser -S -D -H -u 1001 -h /app -s /bin/sh -G pistisai -g pistisai pistisai

# Copy pruned node_modules and app from builder
COPY --from=builder /app /app

# Fix permissions
# /app/backups is the BACKUP_DIR mount point (named volume in the compose files).
RUN mkdir -p /app/logs /app/backups && chown -R pistisai:pistisai /app

USER pistisai

EXPOSE 8080

# Health check - verify API is responding
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
  CMD wget --quiet --tries=1 --spider http://127.0.0.1:8080/health || exit 1

CMD ["npm", "start"]
