# --- Etape 1 : build de l'application React ---
# Images de base epinglees par leur empreinte (@sha256) : le cache de construction du registre GitLab reste valide tant que l'empreinte
# ne change pas. Avec la seule etiquette, chaque mise a jour de l'image sur Docker Hub invalidait tout le cache : les `npm ci` etaient
# refaits et le job `build:images` depassait sa limite de 6 minutes. Mise a jour VOLONTAIRE : `docker buildx imagetools inspect <image>`
# (ligne Digest), puis remplacer l'empreinte dans les Dockerfile de api, moderation-service et frontend.
FROM node:24-alpine@sha256:116b800c3754b440ee0aa3ed2f20f5bf3d99a554bfd9adeea09ea8017f6e85f5 AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci
COPY . .
RUN npm run build

# --- Etape 2 : image finale legere, sans privileges root ---
# Image publiee sous `nginx/` (et non plus `nginxinc/`, restee en 1.30.6 : nginx 1.30.7 corrige 6 failles signalees par Trivy).
# nginx est installe depuis nginx.org, pas depuis Alpine : `apk upgrade` ne le met pas a jour, seule une nouvelle image de base le fait.
FROM nginx/nginx-unprivileged:1.30.7-alpine@sha256:0c53a1f2890c3526bfd201440f0fd3970e5b78f80630f58284aad0d34b5ec7bd
# L'image de base est publiee avec des paquets Alpine en retard sur leurs correctifs de securite (Trivy : brotli, curl, expat,
# musl, zlib...). Mise a jour des paquets installes, puis retour a l'utilisateur sans privileges de l'image (uid 101).
# APK_REFRESH change chaque semaine (voir docker-bake.hcl et build:images) : sans lui, le cache de construction du registre
# reutilise l'ancienne couche `apk upgrade` tant que l'image de base ne change pas, et les correctifs publies depuis ne sont jamais appliques.
ARG APK_REFRESH=""
USER root
RUN : "semaine ${APK_REFRESH}" && apk upgrade --no-cache
USER 101
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /app/dist /usr/share/nginx/html
EXPOSE 8080
