FROM node:22-alpine
WORKDIR /app

COPY package.json tsconfig.base.json ./
COPY shared/package.json ./shared/
COPY workflows-service/package.json ./workflows-service/

RUN npm install --workspace=shared --workspace=workflows-service

COPY shared/ ./shared/
COPY workflows-service/ ./workflows-service/

RUN npm run build --workspace=shared && npm run build --workspace=workflows-service

EXPOSE 3004
CMD ["node", "workflows-service/dist/index.js"]
