# syntax=docker/dockerfile:1

# Build da aplicação Go (multi-stage build)
FROM golang:1.23-alpine AS builder

# Instala ferramentas de build e openssl para geração de certificados
RUN apk add --no-cache ca-certificates openssl git

WORKDIR /app

# Copia os módulos primeiro (melhor cache de layers)
COPY go.mod go.sum* ./
RUN go mod download

# Copia o restante do código
COPY . .

# Compila o servidor e o cliente (binários estáticos, sem CGO)
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -o /bin/server server.go
RUN CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -o /bin/client client.go

# Imagem final mínima (apenas os binários e certificados)
FROM alpine:3.20

# Certificados CA raiz para validação TLS
RUN apk add --no-cache ca-certificates

WORKDIR /app

# Diretório para guardar os certificados (montado via volume no compose)
VOLUME ["/certs"]

# Copia os binários compilados
COPY --from=builder /bin/server /bin/server
COPY --from=builder /bin/client /bin/client

# Porta exposta pelo servidor mTLS
EXPOSE 8443

# Por padrão não inicia nada: o compose define o comando (server ou client)
ENTRYPOINT []
