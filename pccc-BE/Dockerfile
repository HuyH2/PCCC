FROM node:22-bookworm-slim
WORKDIR /app
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY pccc-BE/package.json pccc-BE/
RUN corepack enable && pnpm --filter pccc-be install --frozen-lockfile --prod
WORKDIR /app/pccc-BE
COPY pccc-BE/src/ src/
COPY pccc-BE/migrations/ migrations/
COPY pccc-BE/assets/ assets/
COPY pccc-BE/scripts/seed.js scripts/seed.js
RUN mkdir -p src/private && chown node:node src/private
ENV NODE_ENV=production HOST=0.0.0.0
USER node
EXPOSE 4000
CMD ["node", "src/server.js"]
