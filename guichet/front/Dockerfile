# --- Build : compile l'application Angular ---
FROM node:24-alpine AS build
WORKDIR /src
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npx ng build

# --- Runtime : nginx non root (port 8080) ---
# La config nginx (SPA + proxy /api) est fournie par Terraform via une ConfigMap.
FROM nginxinc/nginx-unprivileged:1.29-alpine
COPY --from=build /src/dist/front/browser /usr/share/nginx/html
EXPOSE 8080
