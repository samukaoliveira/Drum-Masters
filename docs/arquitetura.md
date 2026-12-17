# Arquitetura

## Componentes

| Arquivo | Responsabilidade |
| --- | --- |
| `scripts/midi_file.gd` | Leitura SMF, eventos, fórmulas de compasso e mapa de andamento |
| `scripts/drum_map.gd` | Mapeamento General MIDI e busca temporal na partitura |
| `scripts/backing_renderer.gd` | Síntese da base e do guia em PCM, executada em uma thread |
| `scripts/drummer_model.gd` | Atributos, fadiga e limites de mãos e pé |
| `scripts/score.gd` | Acertos, erros, intensidade, tempo, sequência e pontos |
| `scripts/stage.gd` | Palco, câmera, bateria e animação articulada |
| `scripts/interface.gd` | Menus, HUD, seleção, resultados e diagnóstico |
| `scripts/calibration.gd` | Cliques e estimativa de ajuste por mediana |
| `scripts/main.gd` | Sessão, entrada, áudio, persistência e sincronização |

## Tempo e áudio

O PCM contém dois segundos de contagem antes da música. Durante a sessão, a posição do reprodutor é interpolada pelo tempo desde a última mistura e corrigida pela latência de saída informada pelo Godot. O relógio não retrocede nas fronteiras de mistura. O ajuste de entrada é aplicado à avaliação.

A trilha de acompanhamento é pré-renderizada com posição de amostra. Os sons tocados pelo jogador usam um conjunto de reprodutores reutilizáveis. O modelo determina a intensidade e o instante efetivo da batida. O processamento de entrada e a exibição dependem da frequência de quadros e do backend de áudio.

## MIDI

O port parte de `prototipo-nativo/src/standard-midi-file.cjs` do repositório [sf2Player](https://github.com/samukaoliveira/sf2Player/blob/529bd8afee80057340f322f5ebbe245fe6c184c2/prototipo-nativo/src/standard-midi-file.cjs), na revisão 529bd8afee80057340f322f5ebbe245fe6c184c2. O leitor mantém os campos tick, timeMillis, command, channel, data1 e data2. Os eventos de andamento formam segmentos usados na conversão temporal. A entrada ao vivo recebe eventos MIDI do Godot.

## Limites do MVP

A síntese melódica é aproximada e não reproduz um banco General MIDI completo. O mapeamento da partitura agrupa variações de articulação em sete peças. O jogo aceita MIDI PPQ tipos 0 e 1 e limita duração, quantidade de eventos e custo de síntese. A animação dos membros usa cinemática inversa simples. A medição de latência física e a validação com baterias eletrônicas dependem do hardware do usuário.
