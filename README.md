# go-mtls

Exemplo mínimo de **mTLS (mutual TLS)** em Go com servidor e cliente HTTPS, validação de certificados de ambos os lados e suporte a execução via Docker.

## Estrutura do projeto

```
go-mtls/
├── server.go          # Servidor HTTPS que exige e verifica certificado do cliente
├── client.go          # Cliente HTTPS que apresenta certificado ao servidor
├── cert.pem           # Certificado (CA + servidor/cliente, exemplo autossinado)
├── key.pem            # Chave privada correspondente
├── Dockerfile         # Imagem multi-stage (build em golang, runtime em alpine)
├── docker-compose.yml # Orquestração de server e client
└── README.md          # Este arquivo
```

## Começando localmente (sem Docker)

### Pré-requisitos

- [Go](https://go.dev/doc/install) 1.23+

### 1. Gerar o certificado (exemplo autossinado)

O projeto já inclui `cert.pem` e `key.pem` para testes. Para regenerar:

```shell
openssl req -newkey rsa:2048 \
  -new -nodes -x509 \
  -days 3650 \
  -out cert.pem \
  -keyout key.pem \
  -subj "/C=BR/ST=Sao Paulo/L=Sao Paulo/O=Your Organization/OU=Your Unit/CN=localhost"
```

> **Nota:** este exemplo usa um único certificado autossinado tanto para o servidor quanto para o cliente. Em produção, use uma CA intermediária e certifique/emita certificados separados para cada lado.

### 2. Rodar o servidor

```shell
go run -v server.go
```

O servidor escuta na porta **8443** e exige certificado válido do cliente (`ClientAuth: tls.RequireAndVerifyClientCert`).

### 3. Rodar o cliente

Em outro terminal:

```shell
go run -v client.go
```

O cliente faz `GET https://localhost:8443/hello` e imprime a resposta do servidor (`Hello, world!`).

---

## Executando com Docker

O `Dockerfile` usa **multi-stage build**: compila os binários em `golang:1.23-alpine` e roda em uma imagem `alpine:3.20` mínima.

### 1. Preparar os certificados

Crie a pasta `certs/` e copie (ou gere) os certificados dentro dela:

```shell
mkdir -p certs
cp cert.pem key.pem certs/
```

O `docker-compose.yml` monta `./certs` como volume somente-leitura em `/certs` nos containers.

### 2. Subir o servidor e o cliente

```shell
# Build e inicia ambos os serviços
docker compose up --build

# Apenas o servidor (em primeiro plano)
docker compose up --build server

# Apenas o cliente (depois do servidor estar saudável)
docker compose up --build client

# Em segundo plano (detached)
docker compose up -d --build
```

O cliente depende do servidor (`condition: service_healthy`) e faz a requisição mTLS automaticamente.

### 3. Comandos úteis

```shell
# Ver logs do servidor
docker compose logs -f server

# Ver logs do cliente
docker compose logs -f client

# Parar e remover containers
docker compose down

# Rebuild forçado sem cache
docker compose build --no-cache

# Executa um comando dentro do container do servidor
docker compose exec server /bin/sh
```

### 4. Acessando o servidor diretamente

Como o servidor expõe a porta `8443` no host, você pode testar com `curl` (usando os certificados da pasta `certs/`):

```shell
curl --cert certs/cert.pem --key certs/key.pem --cacert certs/cert.pem \
  https://localhost:8443/hello
# Saída esperada: Hello, world!
```

---

## Como funciona o mTLS

| Componente | Responsabilidade |
|------------|------------------|
| `server.go` | Servidor HTTPS na porta 8443. Cria um `x509.CertPool` com `cert.pem` e configura `ClientAuth: tls.RequireAndVerifyClientCert`, exigindo e validando o certificado apresentado pelo cliente. |
| `client.go` | Cliente HTTPS que carrega o par de chaves (`cert.pem`/`key.pem`) via `tls.LoadX509KeyPair` e adiciona `cert.pem` ao pool de CAs raiz (`RootCAs`), confiando no servidor. |

O fluxo de handshake mTLS:
1. Cliente inicia `TLS handshake` com o servidor.
2. Servidor envia seu certificado e **solicita o certificado do cliente**.
3. Cliente envia seu certificado; servidor o valida contra o pool de CAs.
4. Se ambos validarem, a conexão criptografada é estabelecida e a requisição HTTP segue normalmente.

---

## Variáveis de ambiente (Docker)

| Variável | Padrão | Descrição |
|----------|--------|-----------|
| `CERT_PATH` | `/certs/cert.pem` | Caminho do certificado dentro do container |
| `KEY_PATH` | `/certs/key.pem` | Caminho da chave privada dentro do container |
| `CA_PATH` | `/certs/cert.pem` | Caminho do CA usado para validação |
| `SERVER_URL` | `https://server:8443/hello` | URL de destino do cliente |

> No momento, os caminhos são montados via volume (`./certs:/certs`). As variáveis documentam a convenção usada; ajuste os fontes se quiser torná-los totalmente configuráveis por variável de ambiente.

---

## Troubleshooting

### `x509: certificate signed by unknown authority`

O cliente não confia no certificado do servidor. Confirme que `cert.pem` está no pool de `RootCAs` do cliente e que o CN/SAN corresponde ao host usado (`localhost` ou `server` no Docker).

### `remote error: tls: bad certificate` / `tls: required client certificate`

O servidor não recebeu ou não validou o certificado do cliente. Verifique se o cliente está enviando `Certificates` no `TLSClientConfig` e se o servidor tem `ClientAuth: tls.RequireAndVerifyClientCert`.

### Container do cliente saindo com erro

O cliente depende do servidor estar saudável (`service_healthy`). Se o servidor não iniciar (ex.: certificados ausentes em `./certs`), o cliente não será executado. Confira os logs:

```shell
docker compose logs server
```

---

## Licença

Uso livre para estudo e testes de mTLS. Não use certificados autossinados em produção.
