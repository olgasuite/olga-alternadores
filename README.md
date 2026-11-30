# olga-alternadores

<!-- aviso-ia -->
> **Feito com IA.** O código deste repositório foi escrito pelo **Claude Code** (inteligência artificial da Anthropic), a partir das especificações, dos testes e da revisão do autor. Leia antes de usar, como faria com qualquer código.

Icones de bandeja para Windows: alternar tela (duplicar/estender), saida de audio (com mudo), ejetar disco, taxa de atualizacao (Hz), tela scope (2a tela 1920x804/1920x1080 para o DCP-o-matic Player), Lixeira e esconder/mostrar os icones da Area de Trabalho; e, no instalador, ajustes sem icone: menu classico no clique direito do Windows 11, todas as pastas em Detalhes e barra de tarefas sem distracoes.

| Icone | O que faz |
|---|---|
| AlternarTela | Clique alterna a 2a tela entre Duplicar e Estender. |
| AlternarAudio | Clique vai para a proxima saida de audio; depois da ultima, mudo. Icone: corneta azul com seta circular laranja (X vermelho no mudo). Botao direito lista todas e tem o item Mudo. |
| VUMeter | O icone e um mini VU ao vivo da saida de audio padrao (uma barrinha por canal). Clique mostra/esconde a janela: uma barra de LEDs por canal (L R C LFE Ls Rs...), escala em dBFS, pico segurado, aviso de CLIP e nome do canal em vermelho quando ele fica mudo enquanto os outros tocam (falso 5.1). Le o medidor de pico do proprio Windows (nao captura o audio). Botao "-" no topo recolhe a janela. |
| Monitor | O icone mostra a temperatura da CPU (46 graus, fundo verde/amarelo/vermelho). Clique abre: CPU (uso, por nucleo, temperatura, consumo, clock, ventoinha), RAM, placa de video (uso, VRAM, temperatura, consumo, decodificacao/codificacao de video), discos (atividade, leitura/gravacao, espaco livre, temperatura; HDs USB incluidos), rede com os dados do ipconfig e velocimetro da internet (botao "Medir agora", servidor do Cloudflare), e os programas que mais usam CPU. Usa a LibreHardwareMonitorLib + driver PawnIO e roda como administrador por uma tarefa agendada no logon (instalar pede um UAC). |
| EjetarDisco | Menu com os discos externos para ejetar; mostra qual programa segura o disco. Tambem pode ficar no clique direito do HD no Explorador ("Ejetar disco (OLGA)"; no Windows 11 sem o MenuClassico, fica em "Mostrar mais opcoes"). |
| BarraOLGA | Para quando a bandeja esconde os icones atras da setinha ^: clique no icone e uma barra desce no topo da tela com todos os icones OLGA abertos, vivos (temperatura, VU, Hz...). Na barra, clique esquerdo e menu do botao direito funcionam como na bandeja. Ela sobe sozinha 2,5 s depois que o mouse sai, ou com um clique numa parte vazia. Cada icone se liga a barra pelo `BarraCliente.ps1`. |
| IconesVisiveis | Nao e icone: opcao do instalador para os icones ficarem sempre a mostra na bandeja. Windows 11: so os icones OLGA (PowerShell). Windows 10: liga "mostrar sempre todos os icones". RetroBar: desliga o recolher icones. Guarda os valores anteriores; desmarcar devolve. |
| TaxaTela | O icone mostra a taxa atual (Hz). Cada clique passa para a proxima taxa disponivel na resolucao atual, com um aviso grande; a troca so acontece 2,5 s depois do ultimo clique, para a tela nao piscar a cada opcao. Botao direito: taxas para trocar na hora e qual tela o clique muda. So muda a frequencia (nao mexe na resolucao, nao desfaz o scope do TelaScope). |
| TelaScope | Clique alterna a 2a tela entre scope (1920x804) e padrao (1920x1080). Tambem corrige o DCP-o-matic Player 2.18 em modo duas telas, que abre a janela de imagem com 1920x1080 numa tela scope e faz o flat vazar para a tela principal. |
| MenuClassico | Nao e icone: opcao do instalador que deixa o clique direito do Explorador no Windows 11 igual ao menu classico (completo, sem "Mostrar mais opcoes"). Grava uma chave em HKCU e reinicia o Explorador; desmarcar volta ao menu do Windows 11. Sem efeito no Windows 10. |
| Lixeira | Icone da Lixeira na bandeja (vazia/cheia, com numero de itens e tamanho). Clique abre; botao direito esvazia. Ao instalar, a Lixeira sai da Area de Trabalho (volta ao desinstalar). |
| IconesDesktop | Clique esconde ou mostra os icones da Area de Trabalho, na hora e sem reiniciar o Explorador. E a opcao do Windows "Exibir > Mostrar icones da area de trabalho": nenhum arquivo e ocultado. O icone muda (azul = visiveis, cinza com risco = escondidos) e acompanha a troca feita pelo menu do Windows. Ao desinstalar, os icones voltam se estiverem escondidos. |
| DetalhesPastas | Nao e icone: todas as pastas abrem em Detalhes com as mesmas colunas e larguras (Nome, Tipo, datas, Tamanho, Duracao, Altura, Largura, taxas de bits e de quadros). Faz backup .reg das vistas antigas e reinicia o Explorador; desmarcar devolve os padroes anteriores. |
| BarraLimpa | Nao e icone: tira distracoes da barra de tarefas. Windows 10 e 11: Pesquisar e Visao de Tarefas. Windows 10: Cortana, Noticias e Interesses, Reunir Agora, Pessoas. Windows 11: Widgets, Chat e Copilot. Guarda os valores anteriores; desmarcar devolve. Se o Windows bloquear o botao de Widgets/Noticias, aplica pela politica da maquina (pede administrador). |

**Requisito do TelaScope:** a resolucao personalizada 1920x804 precisa existir para a 2a tela no painel da placa de video (NVIDIA: Painel de Controle > Alterar resolucao > Personalizar; AMD: Adrenalin > Resolucoes personalizadas; Intel: Graphics Command Center). Funciona com qualquer placa; sem essa resolucao o icone avisa ao tentar trocar.

**Instalar:** botao direito em `instalar.ps1` > Executar com o PowerShell. Abre uma janela para escolher quais icones instalar (o que ja esta instalado vem marcado; desmarcar desinstala). Copia para `C:\Scripts`, cria atalhos na Inicializacao do Windows e abre os icones.

Sem janela: `instalar.ps1 -Itens AlternarAudio,TaxaTela` (instala/atualiza so esses), `-Todos`, `-Remover TelaScope`. Nomes: AlternarTela, AlternarAudio, EjetarDisco, EjetarMenu, Lixeira, IconesDesktop, VUMeter, Monitor, TaxaTela, TelaScope, MenuClassico, DetalhesPastas, BarraLimpa, BarraOLGA, IconesVisiveis.

**Monitor - dependencias:** a pasta `MonitorLib` (dlls da [LibreHardwareMonitorLib](https://github.com/LibreHardwareMonitor/LibreHardwareMonitor) 0.9.6, licenca MPL-2.0, e o instalador do driver [PawnIO](https://github.com/namazso/PawnIO.Setup) 2.2.0) nao vai no repositorio. O `instalar.ps1` roda o `baixar_monitorlib.ps1` sozinho quando ela falta (baixa das paginas oficiais e confere a assinatura do PawnIO). O PawnIO e instalado se ainda nao existir; desinstalar o Monitor nao o remove.

Espelho da pasta `OLGA_SOFTWARE\ALTERNADORES`. Instaladores (.exe) e dependencias grandes ficam nos Releases.
