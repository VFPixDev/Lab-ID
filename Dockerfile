FROM node:24-alpine AS base
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && mkdir -p /app/data /app/logs && chown node:node /app/data /app/logs
COPY --chown=node:node src ./src
COPY --chown=node:node public ./public
COPY --chown=node:node scripts/check.mjs ./scripts/check.mjs
COPY --chown=node:node scripts/access-password.mjs ./scripts/access-password.mjs

FROM base AS test
COPY --chown=node:node tests ./tests
RUN npm test && npm run check

FROM base AS runtime
USER node
ENV HOST=0.0.0.0 PORT=8787 DATA_DIR=/app/data AUDIT_DIR=/app/logs NPM_CONFIG_CACHE=/tmp/npm
EXPOSE 8787
HEALTHCHECK --interval=30s --timeout=5s CMD node -e "fetch('http://127.0.0.1:8787/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"
CMD ["npm", "start"]
