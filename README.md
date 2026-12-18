# Drum Masters

MVP de jogo de ritmo para PC e Android, feito em Godot 4.8 com GDScript. Toque bateria acompanhando uma partitura MIDI em um palco 3D. O baterista escolhido influencia a precisão, a velocidade, a dinâmica e a resistência da execução.

![Menu e palco](docs/images/menu.webp)

## Executar

1. Instale o **Godot 4.8 Standard** para Windows ou Linux.
2. Importe `project.godot` no editor e pressione **F5**.
3. Escolha a música e o baterista e inicie a sessão. A música **Neon Circuit** e os sons de bateria já estão incluídos.

Também é possível executar pelo terminal com `godot --path .`. Use `godot --path . -- --demo` para assistir à demonstração automática.

![Sessão de demonstração](docs/images/session.webp)

## Controles

| Entrada | Ação |
| --- | --- |
| A / S / D | Bumbo / caixa / chimbal |
| F / G / H / J | Tom alto / tom grave / crash / ride |
| Shift + tecla | Batida suave |
| Ctrl + tecla | Batida acentuada |
| Q / E | Girar a câmera |
| C | Alternar câmera automática |
| Esc | Pausar ou continuar |
| F3 | Mostrar diagnóstico de desempenho |

Um controlador MIDI pode enviar Note On com a velocidade real. Em **Ajustes**, atualize os dispositivos e associe cada pad a uma peça. O mapa General MIDI funciona por padrão. O jogo aceita entradas de todos os dispositivos abertos pelo Godot. No Linux, o sequenciador ALSA precisa estar disponível.

Em **Ajustes**, a calibração toca oito cliques. Pressione Espaço ou um pad junto aos cliques para estimar o ajuste de entrada. O valor também pode ser alterado manualmente. A medição inclui a reação do músico e depende do dispositivo de áudio.

## Arquivos MIDI

Importe arquivos `.mid` ou `.midi` pelo menu. São aceitos Standard MIDI File tipos 0 e 1, com divisão PPQ e até três minutos. As notas de bateria devem estar no canal 10 (índice 9) e usar notas General MIDI reconhecidas. O menu guarda o caminho dos arquivos importados.

A trilha melódica é sintetizada localmente com timbres simples por família de programa. O guia de bateria é opcional. O sintetizador inicial cobre notas, programas, volume de canal e sustain. Não implementa SoundFonts, pitch bend, todos os controladores ou bancos GM completos.

## Funcionamento

- O leitor MIDI converte ticks em milissegundos com mapa de andamento, mantém a ordem dos eventos e reconhece running status.
- A trilha de acompanhamento é renderizada em PCM em uma tarefa de fundo antes da sessão. O relógio do áudio orienta a partitura e a animação.
- O modelo do baterista aplica limites de repetição por membro, variação determinística de precisão, dinâmica e fadiga.
- A avaliação compara a batida executada à nota mais próxima da mesma peça dentro de 180 ms. O peso é de 72% para tempo e 28% para intensidade. Sequências aumentam o multiplicador até 4×.
- Os modelos 3D, sons e a música de demonstração são gerados pelo próprio projeto.

A estrutura de leitura MIDI foi adaptada de [sf2Player, branch bari-metal](https://github.com/samukaoliveira/sf2Player/blob/529bd8afee80057340f322f5ebbe245fe6c184c2/prototipo-nativo/src/standard-midi-file.cjs). O port para GDScript preserva o modelo de eventos, canais e conversão temporal. Veja [arquitetura](docs/arquitetura.md).

## Testes

~~~bash
godot --headless --editor --import --quit
godot --headless --script res://tests/run_tests.gd
godot --headless --script res://tests/benchmark.gd
godot --headless --script res://tests/full_session.gd
~~~

O último teste reproduz a sessão completa em tempo real. O diagnóstico F3 mostra FPS, tempo de quadro, latência de saída informada pelo sistema e tempo de processamento do toque. A latência física deve ser medida no computador e na interface de áudio utilizados.

## Exportar para PC

Instale os **Export Templates** correspondentes à versão do Godot. No editor, use **Project → Export** e selecione Windows Desktop ou Linux/X11. Pelo terminal

~~~bash
mkdir -p build/windows build/linux
godot --headless --export-release "Windows Desktop" build/windows/DrumMasters.exe
godot --headless --export-release "Linux/X11" build/linux/DrumMasters.x86_64
~~~

Os presets incluem os arquivos MIDI no pacote. Os executáveis e templates não são versionados. O workflow **Build PC downloads** também gera artefatos para Windows e Linux na aba Actions após cada envio à branch main, quando o GitHub Actions estiver habilitado. No Linux, se necessário, execute `chmod +x DrumMasters.x86_64` após extrair o artefato.

## Regerar recursos

~~~bash
python3 tools/generate_assets.py
~~~

O gerador usa apenas a biblioteca padrão do Python.

## Android (versão de teste 0.2.0)

A edição Android usa a mesma cena, os mesmos sons originais, leitor MIDI e pontuação da versão para PC.
Jogue em orientação horizontal. Toque nos sete pads coloridos quando as notas alcançarem a linha.
Vários dedos podem atuar simultaneamente; a posição vertical do toque controla a intensidade simulada
(zona próxima da linha = leve, zona inferior = forte). Não se trata de pressão medida pelo touchscreen.
A câmera e a pausa têm botões de toque. A sessão pausa quando o aplicativo sai do primeiro plano.
A calibração usa o botão grande para tocar junto aos cliques.

O seletor de arquivos do Android permite importar arquivos MIDI; a música é copiada para o armazenamento
privado do aplicativo. Mantêm-se as restrições de duração e canal 10 da versão PC. O Godot não disponibiliza
nativamente a entrada MIDI de dispositivos externos no Android: esta edição ainda não suporta USB/Bluetooth MIDI.
A renderização usa OpenGL Compatibility e geometria simplificada, sem sombras dinâmicas no Android.

### Baixar APK

Na aba **Actions** do repositório, abra o último workflow bem-sucedido **Build Android APK** da branch
`android` e baixe o artefato **DrumMasters-Android**. Extraia o ZIP, abra `DrumMasters-Android.apk` no
celular e autorize a instalação por essa fonte, se solicitado. Não precisa publicar na Play Store.
O APK é assinado para testes; se uma compilação posterior tiver outra chave de depuração, pode ser necessário
desinstalar a versão anterior (isso apaga os dados locais). Guarde os arquivos MIDI originais.

### Compilar localmente

Instale Godot 4.8 Standard e templates da mesma versão, OpenJDK 17, Android SDK com platform-tools,
build-tools 36.1.0 e plataforma Android 36. Configure as localizações do SDK e da chave de depuração em
Editor Settings → Export → Android. Depois:

~~~bash
godot --headless --editor --import --quit
godot --headless --script res://tests/run_tests.gd
godot --headless --script res://tests/mobile_session.gd
mkdir -p build/android
godot --headless --export-debug Android build/android/DrumMasters-Android.apk
~~~

No PC, `godot --path . -- --mobile-ui` exibe o layout móvel para inspeção.
O teste de regressão cobre mapeamento dos pads em múltiplas proporções, dinâmica, dois toques
independentes, pontuação, pausa, câmera, calibração e cópia privada de MIDI. O teste de latência
real, seletor Android e desempenho 3D ainda devem ser executados em dispositivo físico.
