FROM node:22-alpine
WORKDIR /app

COPY package.json tsconfig.base.json ./
COPY shared/package.json ./shared/
COPY location-service/package.json ./location-service/

RUN npm install --workspace=shared --workspace=location-service

COPY shared/ ./shared/
COPY location-service/ ./location-service/

RUN npm run build --workspace=shared && npm run build --workspace=location-service

EXPOSE 3001
CMD ["node", "location-service/dist/index.js"]
