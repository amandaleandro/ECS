FROM golang:1.27-alpine AS build
WORKDIR /src
COPY go.mod *.go ./
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /api .

# Sem shell, sem gerenciador de pacotes, sem sistema operacional: só o binário.
FROM scratch
COPY --from=build /api /api
USER 10001
EXPOSE 8080
ENTRYPOINT ["/api"]
