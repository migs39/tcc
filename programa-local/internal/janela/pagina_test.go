package janela

import (
	"context"
	"regexp"
	"strings"
	"testing"
)

// D-004/D-014: a página da janela não carrega nada de fora e traz o tema com
// as fontes embutidas.
func TestPaginaSemRecursosExternos(t *testing.T) {
	p := Pagina()
	if strings.Contains(p, "/*TEMA*/") || !strings.Contains(p, "data:font/woff2;base64,") {
		t.Fatal("tema não embutido")
	}
	if regexp.MustCompile(`(src|href)=["']?https?:`).MatchString(p) || strings.Contains(p, `url("http`) || strings.Contains(p, `url("fontes/`) {
		t.Fatal("a página referencia recurso externo")
	}
	if !strings.Contains(p, "connect-src 'none'") {
		t.Fatal("CSP da página não bloqueia a rede")
	}
}

// O leitor mostra só a obra: sem o cabeçalho e o rodapé do Project Gutenberg.
func TestTextoLeitura(t *testing.T) {
	g := "\ufeffThe Project Gutenberg eBook of X\r\nlicença\r\n*** START OF THE PROJECT GUTENBERG EBOOK X ***\r\n\r\nCapítulo I\r\n\r\nEra uma vez.\r\n*** END OF THE PROJECT GUTENBERG EBOOK X ***\r\nmais licença\r\n"
	if got := TextoLeitura(g); got != "Capítulo I\n\nEra uma vez." {
		t.Fatalf("texto: %q", got)
	}
	if got := TextoLeitura("Senhora\n\nTexto livre.\n"); got != "Senhora\n\nTexto livre." {
		t.Fatalf("texto sem marcas: %q", got)
	}
}

func TestDespacharValida(t *testing.T) {
	a := &API{}
	if _, err := a.Despachar(context.Background(), "naoexiste", nil); err == nil {
		t.Fatal("método desconhecido aceito")
	}
	if _, err := a.Despachar(context.Background(), "baixar", []byte(`[]`)); err == nil {
		t.Fatal("argumento faltando aceito")
	}
	if _, err := a.Despachar(context.Background(), "comprar", []byte(`{`)); err == nil {
		t.Fatal("JSON inválido aceito")
	}
}
