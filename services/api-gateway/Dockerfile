FROM node:22-alpine
WORKDIR /app

COPY package.json tsconfig.base.json ./
COPY shared/package.json ./shared/
COPY api-gateway/package.json ./api-gateway/

RUN npm install --workspace=shared --workspace=api-gateway

COPY shared/ ./shared/
COPY api-gateway/ ./api-gateway/

RUN npm run build --workspace=shared && npm run build --workspace=api-gateway

EXPOSE 8080
CMD ["node", "api-gateway/dist/index.js"]
