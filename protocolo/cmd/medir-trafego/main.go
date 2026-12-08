// Command medir-trafego mede o tráfego de dados de uma compra (Cap. 5 da
// monografia, tabela de tráfego): gera as mensagens reais do protocolo com o
// ot-helper (libOTe, MR19; D-002) e as funções deste módulo, e conta os bytes
// do corpo de cada mensagem, sem cabeçalhos HTTP nem TLS.
//
// Uso (dentro de protocolo/):
//
//	OT_HELPER=../bin/ot-helper.exe go run ./cmd/medir-trafego
//
// O e-mail é montado no mesmo formato de site/internal/compra (CaixaDeSaida e
// mensagemResposta); se aquele formato mudar, atualize eml abaixo.
package main

import (
	"bytes"
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"log"
	"math/rand/v2"
	"os"
	"strings"

	"tcc/protocolo"
)

func eml(para, id string, anexo []byte) int {
	texto := "Compra " + id + ".\r\n\r\n" +
		"Em anexo está a resposta do protocolo de transferência inconsciente. Ela não\r\n" +
		"contém a chave dos livros: só o programa local, com o segredo guardado no seu\r\n" +
		"computador, consegue extraí-la.\r\n\r\n" +
		"Se a compra foi interrompida, salve o anexo e, no mesmo computador da compra:\r\n" +
		"  - na janela Livraria OT: aba Compras > Recuperar uma compra pelo e-mail;\r\n" +
		"  - na linha de comando: livraria recuperar <arquivo resposta-ot.json>\r\n\r\n" +
		"Sem o segredo guardado no computador da compra, este anexo não abre os livros.\r\n"
	limite := "limite-0123456789abcdef"
	var s strings.Builder
	fmt.Fprintf(&s, "To: %s\r\nSubject: %s\r\nMIME-Version: 1.0\r\n", para, "Sua compra na Livraria OT")
	fmt.Fprintf(&s, "Content-Type: multipart/mixed; boundary=%q\r\n\r\n", limite)
	fmt.Fprintf(&s, "--%s\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n%s\r\n", limite, texto)
	fmt.Fprintf(&s, "--%s\r\nContent-Type: application/json\r\nContent-Disposition: attachment; filename=\"resposta-ot.json\"\r\nContent-Transfer-Encoding: base64\r\n\r\n", limite)
	enc := base64.StdEncoding.EncodeToString(anexo)
	for len(enc) > 76 {
		s.WriteString(enc[:76] + "\r\n")
		enc = enc[76:]
	}
	s.WriteString(enc + "\r\n--" + limite + "--\r\n")
	return s.Len()
}

func must[T any](v T, err error) T {
	if err != nil {
		log.Fatal(err)
	}
	return v
}

func main() {
	ctx := context.Background()
	ot := protocolo.OTHelper{Caminho: os.Getenv("OT_HELPER")}
	sk := must(protocolo.GerarChaveToken())
	pk := must(protocolo.LerPublica(must(protocolo.CodificarPublica(&sk.PublicKey))))
	email := "cliente@exemplo.com.br"
	cenarios := [][2]int{{6, 2}, {100, 1}, {100, 5}, {1000, 5}, {100, 50}}

	fmt.Println("n\tN\tOTs\treqOT\tpedido\tresposta\temail\ttokens")
	var umToken string
	for _, c := range cenarios {
		n, N := c[0], c[1]
		l := protocolo.BitsIndice(n)
		indices := rand.Perm(n)[:N]
		sem := must(protocolo.NovaSemente())
		esc := must(protocolo.EscolhasOT(indices, n))
		req := must(ot.Requisicao(ctx, sem.SementeOT(), esc))
		tp := must(protocolo.CegarTokens(pk, sem.Fluxo("tokens"), N))
		pedido := protocolo.PedidoCompra{Email: email, VersaoGrupoID: 1, Quantidade: N,
			RequisicaoOT: req, Cegados: tp.Cegados, Pagamento: "aprovar"}
		corpoPedido := must(json.Marshal(pedido))

		respSender, pares, err := ot.Sender(ctx, req, N*l)
		if err != nil {
			log.Fatal(err)
		}
		chaves := make([][protocolo.TamChave]byte, n)
		for i := range chaves {
			chaves[i] = must(protocolo.NovaChaveLivro())
		}
		cifras := must(protocolo.CifrarGrupo(chaves, pares, N))
		assin := make([][]byte, N)
		for i, cg := range tp.Cegados {
			assin[i] = must(protocolo.AssinarCego(sk, cg))
		}
		resp := &protocolo.RespostaOT{Formato: protocolo.FormatoResposta,
			CompraID: "0123456789abcdef0123456789abcdef", VersaoGrupoID: 1, Quantidade: N,
			RespostaSender: respSender, Cifras: cifras, AssinaturasCegas: assin}
		corpoResp := must(json.Marshal(resp))
		var http bytes.Buffer // como o handler do site: json.NewEncoder(w).Encode
		if err := json.NewEncoder(&http).Encode(protocolo.ResultadoCompra{Status: "aprovada", Resposta: resp}); err != nil {
			log.Fatal(err)
		}

		// Conferência: o cliente abre exatamente as chaves escolhidas.
		rec := must(ot.Extrair(ctx, sem.SementeOT(), esc, respSender))
		abertas := must(protocolo.AbrirGrupo(cifras, rec, indices, n))
		for k, i := range indices {
			if abertas[k] != chaves[i] {
				log.Fatalf("chave do livro %d não confere", i)
			}
		}
		toks := must(tp.Finalizar(assin))
		bytesTokens := 0
		for _, t := range toks {
			bytesTokens += len(t.String())
		}
		umToken = toks[0].String()
		fmt.Printf("%d\t%d\t%d\t%d\t%d\t%d\t%d\t%d\n", n, N, N*l, len(req), len(corpoPedido),
			http.Len(), eml(email, resp.CompraID, corpoResp), bytesTokens)
	}

	// Requisição por quantidade de OTs base, com escolhas opostas (canal lateral).
	sem := must(protocolo.NovaSemente())
	for _, m := range []int{1, 10, 19, 100} {
		uns := must(ot.Requisicao(ctx, sem.SementeOT(), strings.Repeat("1", m)))
		zeros := must(ot.Requisicao(ctx, sem.SementeOT(), strings.Repeat("0", m)))
		rs, _, err := ot.Sender(ctx, uns, m)
		if err != nil {
			log.Fatal(err)
		}
		fmt.Printf("OTs=%d\trequisição %d (escolhas opostas: %d)\tresposta do sender %d\n", m, len(uns), len(zeros), len(rs))
	}

	tk := make([]string, 50)
	for i := range tk {
		tk[i] = umToken
	}
	rep := must(json.Marshal(protocolo.ReporteCDN{Tokens: tk, Quantidade: len(tk)}))
	fmt.Printf("reporte da CDN, lote de 50 tokens\t%d\n", len(rep))
	k := must(protocolo.NovaChaveLivro())
	cif := must(protocolo.CifrarLivro(k, 1, make([]byte, 1000)))
	fmt.Printf("sobrecarga do livro cifrado\t%d\n", len(cif)-1000)
}
