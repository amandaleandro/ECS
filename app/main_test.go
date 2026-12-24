package main

import (
	"net/http/httptest"
	"strings"
	"testing"
)

func TestRotas(t *testing.T) {
	casos := []struct {
		nome, falha, caminho string
		status               int
		contem               string
	}{
		{"versão no ar", "", "/", 200, `"versao":"v1"`},
		{"saúde", "", "/healthz", 200, "ok"},
		{"caminho inexistente", "", "/admin", 404, ""},
		{"falha não aparece na saúde", "erro-500", "/healthz", 200, "ok"},
		{"falha aparece para o cliente", "erro-500", "/", 500, "falha simulada"},
	}
	for _, c := range casos {
		t.Run(c.nome, func(t *testing.T) {
			w := httptest.NewRecorder()
			rotas("v1", c.falha).ServeHTTP(w, httptest.NewRequest("GET", c.caminho, nil))
			if w.Code != c.status || !strings.Contains(w.Body.String(), c.contem) {
				t.Fatalf("veio %d %q", w.Code, w.Body)
			}
		})
	}
}
