FROM node:22-bookworm-slim
WORKDIR /app
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY pccc-FE/package.json pccc-FE/
RUN corepack enable && pnpm --filter pccc-fe install --frozen-lockfile
WORKDIR /app/pccc-FE
COPY pccc-FE/src/ src/
COPY pccc-FE/public/ public/
COPY pccc-FE/tsconfig.json pccc-FE/next.config.ts pccc-FE/postcss.config.mjs ./
ARG BACKEND_URL=http://backend:4000
ENV NEXT_TELEMETRY_DISABLED=1
RUN BACKEND_URL=$BACKEND_URL ./node_modules/.bin/next build && chown -R node:node .next
ENV NODE_ENV=production
USER node
EXPOSE 3000
CMD ["node", "node_modules/next/dist/bin/next", "start", "-H", "0.0.0.0"]
