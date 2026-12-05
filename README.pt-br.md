[Read in English](README.md)

# perf-lab

Desenho de experimento, análise de logs e estatística pareada (bootstrap, permutação) em Python só com biblioteca padrão, sobre dados próprios e bagunçados, relatados com o resultado nulo e a retratação.

Dá para decidir ajustes de uma carga gráfica em tempo real com dados, e não no olho, num único PC de mesa limitado?

O resultado principal é nulo. Um overclock automático do fabricante, que mostrava "+62 MHz", mediu **+0,3% de tempo de GPU por quadro, com intervalo de 95% por bootstrap de -6% a +6,5% em 22 áreas pareadas**. O número é relatado no caderno de laboratório, com uma rodada por braço. O intervalo reflete a variação entre áreas, não entre rodadas, e não há controle de comparações múltiplas. A leitura honesta é "sem ganho mensurável".

Este repositório é a bancada de medição por trás dessa resposta: um harness de experimentos, análise de logs, uma comparação pareada com intervalo por bootstrap e teste de permutação, e quatro textos curtos: um resultado nulo, um incidente causado pelo próprio harness, uma retratação publicada e uma decisão que escolheu o número menor.

Rótulos dos números nesta página: **medido** (contado por uma execução deste repositório, com data), **relatado** (está no caderno de laboratório privado e não foi refeito aqui), **sintético** (saiu dos dados de demonstração).

## Leia antes: limites

- É um laboratório de um caso só: uma aplicação, um PC de mesa (seis núcleos, 16 GB de RAM e placa de vídeo de 6 GB, trocada no último dia do laboratório; relatado), cerca de três semanas e meia (09/11 a 04/12/2026). O achado 01 vale só para a placa antiga.
- Os analisadores estão presos ao formato de log de uma aplicação. Isto não é uma ferramenta geral de benchmark.
- Os scripts de Windows pedem PowerShell 5.1 e a ferramenta de linha de comando de um fabricante de GPU. Fora a sincronização de arquivos e o teste dela, não foram executados depois de portados.
- As decisões se apoiam em 1 a 6 rodadas por braço (relatado).
- Os logs trazem janelas de 5 segundos e nenhum tempo por quadro. Por isso não há "1% low" nem p99 de tempo de quadro aqui.
- Os logs reais são privados. Os dados de `examples/` são sintéticos e não reproduzem os números relatados.

## Como rodar

Python 3.11, só biblioteca padrão. Nada para instalar.

```
git clone https://github.com/BrunoMaia23/perf-lab
cd perf-lab
python -m perflab.compare examples/soak_a examples/soak_b
python -m unittest discover -s tests -t .
```

O primeiro comando compara duas rodadas sintéticas, área por área. Negativo = B gasta menos tempo de GPU por quadro. O gerador planta um ganho de 1% sob uns 4% de ruído entre áreas, e com 11 áreas o intervalo (-2,0% a +1,5%) não separa esse ganho do zero. É a resposta esperada, com a mesma forma do resultado real acima (sintético):

```
paired areas: 11
GPU ms/frame: A median 10.05 ms, B 10.25 ms | mean difference per area -0.3% (95% interval -2.0% to +1.5%), median -0.8% | lower in 6 of 11 areas | p(permutation) 0.7492
```

Onde isso foi verificado (medido): 40 testes, todos passando, em Windows 11 com Python 3.11.3, em 05/12/2026, executados pelo agente de IA que preparou esta cópia. Um dos testes chama o mesmo ponto de entrada do primeiro comando e compara a saída com `examples/expected_compare.txt`. A mesma suíte passou no GitHub Actions, em Windows e Ubuntu, no commit de importação ([workflow de testes](https://github.com/BrunoMaia23/perf-lab/actions/workflows/tests.yml)).

## Como uma rodada funciona

```mermaid
flowchart LR
    A["Rodada isolada<br/>cópia do estado salvo,<br/>arquivo de ambiente próprio"] --> B["Log de texto<br/>um grupo de linhas de relatório<br/>a cada 5 segundos"]
    B --> C["Janelas de 5 segundos<br/>só enquanto a aplicação desenha<br/>um mundo (300+ desenhos por quadro)"]
    C --> D["Tabela por área<br/>mediana, p10, pior janela,<br/>parcela abaixo de um limiar"]
    D --> E["Comparação pareada<br/>intervalo por bootstrap,<br/>p de permutação"]
```

Um detalhe que o diagrama esconde: a comparação pareada lê o trecho de cada área inteiro e deixa a mediana da área absorver as leituras da tela de carregamento. O filtro por número de desenhos é aplicado pelas tabelas de sessão (`summary`, `audit`, `per_phase`, `pacing`).

## Método

- **Uma cópia do estado por rodada.** As rodadas de teste usam uma cópia do estado salvo e um arquivo de ambiente próprio. O arquivo de opções de quem usa a aplicação é guardado à parte, com um marcador que registra o caminho original, e devolvido no fim.
- **Só se fecha o que o harness abriu.** Os processos de teste são reconhecidos por um marcador na linha de comando. Uma sessão que o harness não abriu fica intocada, e o plano para se ela aparecer.
- **A/A antes de A/B.** Rodadas idênticas são repetidas para dizer o que cada rota de teste consegue distinguir, antes de acreditar em qualquer diferença.
- **Aquecimento descartado.** O primeiro passeio depois de uma sessão real sai mais lento, então é jogado fora.
- **Bases intercaladas.** A B C A B C A: a deriva ao longo da noite aparece entre as bases antes de qualquer variante ser comparada com elas.
- **Regra escrita antes.** Menos de 2 fps na média entre áreas conta como "sem diferença" (a regra de decisão por rodada; dentro de cada área as tabelas usam os resumos robustos abaixo).
- **Resumos robustos por área.** Mediana, p10, pior janela e parcela de janelas abaixo de um limiar, em vez da média das janelas.

## Achados

Os quatro são **relatados**: vêm do caderno de laboratório e não foram refeitos para este repositório. Os textos completos estão em inglês.

**[01. Um overclock estatisticamente nulo](docs/01-null-overclock.md).** O "+62 MHz" do fabricante era a média de uma curva inclinada. Na tensão em que a placa trabalha nesta carga o deslocamento era de +16 MHz, menos de 1%. A comparação pareada concordou: +0,3% de tempo de GPU por quadro, intervalo de -6% a +6,5%.

**[02. Quando o benchmark mudou o sistema](docs/02-benchmark-changed-the-system.md).** Uma queda por falta de memória virtual foi rastreada até um marcador de inicialização deixado por uma rodada de teste do próprio harness, que passou a abrir a aplicação, em silêncio, num modo de carga mais pesado (a perda de GPU teve outra causa, corrigida na origem). Tirar o marcador levou a memória reservada de 26,2 para 20,2 GB, o tempo até a tela de título de 82 para 58 s e o tempo de GPU por quadro de 13,2 para 9,5 ms. O harness agora fixa o modo e apaga o marcador.

**[03. Conheça o seu ruído primeiro](docs/03-know-your-noise.md).** Uma auditoria independente refez as contas dos primeiros resultados pelos arquivos brutos. A variação entre rodadas iguais era de ±6 fps, não ±3, e uma "sessão" do começo era a tela de título. Ganhos anteriores foram reclassificados como ruído, e o caderno manteve as correções.

**[04. Menos fps, imagem mais estável](docs/04-cap-that-plays-better.md).** Com geração de quadros 2x, sem limite a aplicação renderizava uns 35 fps e mandava uns 72 quadros por segundo para um stream de 60 fps; de 35 a 45% deles chegavam a menos de 12 ms um do outro, e o stream descartava alguns, de forma desigual. Com limite de 30 fps, 96% chegavam entre 12 e 25 ms. O número menor foi adotado para o stream.

## O que aprendi

- Achar o ponto de operação antes de confiar num número do fabricante.
- Medir o ruído (A/A) antes de acreditar num A/B.
- Otimizar a métrica que quem assiste sente.

## Confiabilidade em miniatura

`safety/sync.ps1` leva uma pasta de estado salvo de um lugar para outro sem nunca deixá-la pela metade: o destino é copiado para um backup antes, a cópia nova é gravada ao lado, descarregada no disco e conferida por listagem com SHA-256, e só então entra no lugar por renomeação, com volta atrás se a renomeação for recusada e um reparo para a troca interrompida no meio. Se os dois lados mudaram desde a última sincronização, o lado substituído fica num backup que a limpeza nunca apaga. `safety/sync_test.ps1` exercita isso com 29 verificações em pastas temporárias.

Situação: 29 de 29 na cópia privada (relatado) e 29 de 29 nesta cópia pública (medido: Windows 11, Windows PowerShell 5.1, 05/12/2026).

## O que há no repositório

| Caminho | O que é | Executado depois de portado? |
|---|---|---|
| `perflab/` | Analisador de log, estatística, resumo de sessão, tabela de auditoria, tabela por fase, cadência de quadros, comparação pareada | Sim, pelos testes unitários, só com dados sintéticos |
| `tools/`, `examples/` | Gerador com semente fixa e os logs sintéticos que ele escreve | Sim |
| `tests/` | 40 testes unitários: analisador, filtro por número de desenhos, percentis, determinismo com a semente, comparação de ponta a ponta | Sim (medido, 05/12/2026) |
| `safety/` | Sincronização de arquivos conferida e o teste de 29 verificações (PowerShell) | Sim, pelo próprio teste (medido, 05/12/2026) |
| `harness/` | Camada opcional: abrir e fechar rodada, guarda de estado, executor de planos com um arquivo de exemplo, reprodução de queda (PowerShell) | Não |
| `observability/` | Camada opcional: amostrador de contadores de desempenho do Windows, amostrador da GPU (PowerShell) | Não |
| `docs/` | Os quatro textos e o [PORTING.md](docs/PORTING.md): arquivo de origem, arquivo portado, cada edição, executado ou não | n/a |

O que rodou onde: os scripts de onde estes arquivos foram portados (os analisadores, a comparação pareada, a sincronização, o harness e os amostradores) foram usados no PC de mesa do próprio autor, em sessões reais. Os testes unitários, o gerador de logs de exemplo, os exemplos sintéticos e o módulo único de análise foram escritos para esta cópia. Nesta cópia pública a parte em Python foi executada pelos testes unitários, e a sincronização pelo próprio teste de 29 verificações. Os arquivos PowerShell são portes de diferença mínima, oferecidos como código para ler. Três deles (`plan_runner.ps1`, `crash_repro.ps1`, `counters_sampler.ps1`) não rodam como estão, porque chamam dois scripts que não foram incluídos.

**Não incluído:** as listas de cenários e de áreas e o passeio por teleporte, o script de ensaio, scripts de driver que usam chamadas não documentadas, scripts de ajuste do sistema e de dispositivos, verificações dos lançadores, scripts de log de stream, scripts de compilar, baixar e preparar, logs brutos, saves e capturas de tela.

## Sobre o objeto de teste

A carga é uma versão de PC, feita pela comunidade, de um jogo comercial. Este repositório não traz recursos do jogo, saves, capturas de tela nem binários, e não traz instruções de compilação ou de download. Não há vínculo com a editora do jogo nem com o projeto da comunidade.

O nome do projeto da comunidade aparece literalmente no código: no banner do log que `perflab/audit.py` procura (e por isso em `tools/make_sample_logs.py` e nos dois logs de exemplo), e nos nomes de processo, de arquivos e de opções em `harness/` e `observability/`. As pastas de teste de `safety/` usam as iniciais dele. O código também mantém os nomes da ferramenta de linha de comando e do evento de driver do fabricante da GPU. Ele não está escondido; só não é o assunto.

## Como isto foi feito

Esta bancada foi construída em par com uma IA, sob a direção de Bruno Maia, com Claude Code e fluxos de vários agentes. Os scripts foram escritos em par com o assistente, o caderno de laboratório foi escrito pelo assistente (está na primeira pessoa dele), um agente independente auditou a primeira análise, e esta cópia pública também foi selecionada e portada por um agente. Ele aprovou as ações privilegiadas e as demoradas, e forneceu as sessões reais contra as quais a análise foi conferida. Bruno definiu as perguntas e a regra de aceite de cada teste, pediu evidência antes de aceitar um resultado e tomou as decisões.

Mais sobre quem faz o quê: [como eu trabalho com IA](https://github.com/BrunoMaia23/BrunoMaia23/tree/main/how-i-work-with-ai).

## Procedência

Importado de uma pasta de trabalho privada em 5 de dezembro de 2026. A pasta de trabalho não é um repositório git, então não existe histórico anterior; o trabalho aparece só nas seções datadas do caderno, que os textos resumem. Da importação em diante, as mudanças entram em commits pequenos e de escopo fechado.

## Licença

MIT. Veja [LICENSE](LICENSE).
