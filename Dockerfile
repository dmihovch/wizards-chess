FROM node:24-bookworm-slim AS frontend
WORKDIR /src/frontend
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci
COPY frontend/ ./
RUN npm run build

FROM golang:1.26-bookworm AS backend
WORKDIR /src/backend
COPY backend/go.mod backend/go.sum ./
RUN go mod download
COPY backend/cmd/ ./cmd/
COPY backend/internal/ ./internal/
RUN CGO_ENABLED=0 go build -trimpath -o /out/wizards-chess ./cmd/server

FROM debian:bookworm-slim
WORKDIR /app
RUN mkdir /data && chown 65532:65532 /data
COPY --from=backend /out/wizards-chess /app/wizards-chess
COPY --from=frontend /src/frontend/dist /app/web
ENV WIZARDS_CHESS_LISTEN=0.0.0.0:10000 \
    WIZARDS_CHESS_DATABASE=/data/wizards-chess.sqlite \
    WIZARDS_CHESS_WEB=/app/web \
    WIZARDS_CHESS_SECURE_COOKIES=true
EXPOSE 10000
USER 65532:65532
CMD ["/app/wizards-chess"]
