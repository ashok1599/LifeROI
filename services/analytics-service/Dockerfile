FROM node:22-alpine
WORKDIR /app

COPY package.json tsconfig.base.json ./
COPY shared/package.json ./shared/
COPY analytics-service/package.json ./analytics-service/

RUN npm install --workspace=shared --workspace=analytics-service

COPY shared/ ./shared/
COPY analytics-service/ ./analytics-service/

RUN npm run build --workspace=shared && npm run build --workspace=analytics-service

EXPOSE 3002
CMD ["node", "analytics-service/dist/index.js"]
