//go:build !windows && !(linux && webkit)

package janela

import (
	"errors"
	"os/exec"

	"tcc/programa-local/internal/cliente"
)

// Abrir: a janela gráfica existe no Windows (WebView2) e no Linux compilado
// com -tags webkit (WebKitGTK, janela_linux.go). Nos outros casos, use a
// linha de comando.
func Abrir(*cliente.Cliente) error {
	return errors.New("a janela gráfica não está disponível nesta compilação; use os comandos de `livraria`")
}

func abrirNoSistema(caminho string) error { return exec.Command("xdg-open", caminho).Start() }
