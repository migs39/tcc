//go:build linux && webkit

// Janela no Linux (D-016): a mesma página e as mesmas funções Go da janela do
// Windows, com WebKitGTK no lugar do WebView2 (github.com/webview/webview_go,
// com cgo, compilada com -tags webkit). Como no Windows, a página fica
// embutida, não acessa a rede e não há porta localhost (D-001, D-004, D-014).
//
// O Eval do webview_go procura o WebKit com dlopen("libwebkit2gtk-4.1.so"),
// nome que só existe com o pacote -dev; sem ele, as respostas do Go nunca
// chegam à página. O .deb resolve isso com RUNPATH=$ORIGIN e um link com esse
// nome ao lado do executável (scripts/build_deb.sh).
package janela

import (
	"context"
	"encoding/json"
	"errors"
	"os"
	"os/exec"
	"strconv"

	webview "github.com/webview/webview_go"

	"tcc/programa-local/internal/cliente"
)

// Abrir mostra a janela e bloqueia até ela ser fechada.
func Abrir(c *cliente.Cliente) error {
	if os.Getenv("DISPLAY") == "" && os.Getenv("WAYLAND_DISPLAY") == "" {
		return errors.New("não há interface gráfica nesta sessão; use os comandos de `livraria`")
	}
	w := webview.New(false)
	if w == nil {
		return errors.New("não foi possível abrir a janela: instale o pacote libwebkit2gtk-4.1-0")
	}
	defer w.Destroy()
	w.SetTitle("Livraria OT")
	w.SetSize(1320, 860, webview.HintNone)

	api := &API{c: c}
	var proximo int64
	// O WebKitGTK chama as funções ligadas na thread da interface; trabalho de
	// rede ali congelaria a janela. Cada chamada roda numa goroutine e a
	// resposta volta por Eval na thread da interface.
	w.Bind("_chamar", func(metodo string, args json.RawMessage) int64 {
		proximo++ // só a thread da interface chama esta função
		id := proximo
		go func() {
			res, err := api.Despachar(context.Background(), metodo, args)
			var js string
			if err != nil {
				msg, _ := json.Marshal(err.Error())
				js = "window._resposta(" + strconv.FormatInt(id, 10) + ", null, " + string(msg) + ")"
			} else {
				b, _ := json.Marshal(res)
				js = "window._resposta(" + strconv.FormatInt(id, 10) + ", " + string(b) + ", null)"
			}
			w.Dispatch(func() { w.Eval(js) })
		}()
		return id
	})
	w.SetHtml(Pagina())
	w.Run()
	return nil
}

// abrirNoSistema abre um arquivo ou pasta com o programa padrão da sessão.
func abrirNoSistema(caminho string) error { return exec.Command("xdg-open", caminho).Start() }
