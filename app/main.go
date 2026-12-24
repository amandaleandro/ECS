// API mínima, só com a biblioteca padrão. Existe para dar ao ECS algo real para
// publicar, drenar e desfazer.
package main

import (
	"context"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"
)

// FALHA simula as duas formas de um deploy dar errado:
//   - "nao-inicia": o processo morre ao subir. Quem pega é o circuit breaker do ECS.
//   - "erro-500": sobe saudável e falha com o cliente. Só os alarmes pegam.
func rotas(versao, falha string) http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) {
		responder(w, http.StatusOK, map[string]string{"status": "ok"})
	})
	mux.HandleFunc("GET /{$}", func(w http.ResponseWriter, _ *http.Request) {
		if falha == "erro-500" {
			responder(w, http.StatusInternalServerError, map[string]string{"erro": "falha simulada"})
			return
		}
		responder(w, http.StatusOK, map[string]string{"versao": versao})
	})
	return mux
}

func responder(w http.ResponseWriter, status int, corpo any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(corpo)
}

func main() {
	log := slog.New(slog.NewJSONHandler(os.Stdout, nil))
	versao, falha := os.Getenv("VERSAO"), os.Getenv("FALHA")
	if falha == "nao-inicia" {
		log.Error("falha simulada na inicialização")
		os.Exit(1)
	}

	servidor := &http.Server{
		Addr:              ":8080",
		Handler:           rotas(versao, falha),
		ReadHeaderTimeout: 5 * time.Second,
		// Maior que o idle timeout do ALB (60 s). Se fosse menor, a aplicação fecharia
		// conexões que o ALB ainda pretende usar, e o cliente receberia 502.
		IdleTimeout: 75 * time.Second,
	}

	ctx, cancelar := signal.NotifyContext(context.Background(), syscall.SIGTERM, os.Interrupt)
	defer cancelar()

	erro := make(chan error, 1)
	go func() { erro <- servidor.ListenAndServe() }()
	log.Info("no ar", "versao", versao)

	select {
	case err := <-erro:
		log.Error("servidor parou", "erro", err)
		os.Exit(1)
	case <-ctx.Done():
	}

	log.Info("encerrando", "versao", versao)
	prazo, fim := context.WithTimeout(context.Background(), 25*time.Second)
	defer fim()
	if err := servidor.Shutdown(prazo); err != nil && !errors.Is(err, http.ErrServerClosed) {
		log.Error("requisições interrompidas no encerramento", "erro", err)
		os.Exit(1)
	}
}
