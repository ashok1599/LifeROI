FROM node:22-alpine
WORKDIR /app

COPY package.json tsconfig.base.json ./
COPY shared/package.json ./shared/
COPY insights-service/package.json ./insights-service/

RUN npm install --workspace=shared --workspace=insights-service

COPY shared/ ./shared/
COPY insights-service/ ./insights-service/

RUN npm run build --workspace=shared && npm run build --workspace=insights-service

EXPOSE 3003
CMD ["node", "insights-service/dist/index.js"]
