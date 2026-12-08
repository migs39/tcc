//go:build !windows

package main

import (
	"fmt"
	"os"
	"os/exec"
)

// mostrarErro escreve no stderr e, se houver o zenity (GNOME), também mostra
// uma caixa de mensagem: aberto pelo menu, o programa não tem terminal.
func mostrarErro(msg string) {
	fmt.Fprintln(os.Stderr, "erro:", msg)
	if z, err := exec.LookPath("zenity"); err == nil {
		exec.Command(z, "--error", "--title=Livraria OT", "--text="+msg).Run()
	}
}
