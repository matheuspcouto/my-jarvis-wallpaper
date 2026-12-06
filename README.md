# 🔴 My Jarvis Wallpaper

Wallpaper em português brasileiro para Windows, com núcleo reativo ao áudio, relógio, mídia e métricas locais. Usa o Wallpaper Engine para exibição, personalização e comportamento por monitor.

Paleta inicial vermelha `#FF0000`, com cores e informações configuráveis por tela. Versão e autoria ficam no [package.json](package.json), lido diretamente pelo instalador no PowerShell.

---

## 📑 Sumário

- [✨ Funcionalidades](#funcionalidades)
- [🛠️ Tecnologias e dependências](#dependencias)
- [🚀 Instalação](#instalacao)
- [🎛️ Personalização](#personalizacao)
- [🗑️ Desinstalação](#manutencao)
- [📁 Estrutura e responsabilidades](#estrutura)
- [⚙️ Funcionamento em segundo plano](#processos)
- [🔐 Segurança e privacidade](#seguranca)
- [✅ Validação do repositório](#validacao)
- [🩺 Solução de problemas](#problemas)
- [📜 Licença](#licenca)
- [👨‍💻 Autor](#autor)

---

<a id="funcionalidades"></a>

## ✨ Funcionalidades

- Layouts horizontal e vertical selecionados por monitor.
- Núcleo circular que reage ao áudio capturado pelo Wallpaper Engine.
- Cards de clima, mídia, desempenho, discos, rede, processos e sistema.
- Controles individuais de visibilidade, cores e informações.
- FPS e nome do processo em foco, identificados pela leitura do RTSS.
- Temperatura da CPU pelo serviço local, quando o hardware for suportado.
- Coleta ativa durante jogos. A pausa visual é configurada no Wallpaper Engine.

<a id="dependencias"></a>

## 🛠️ Tecnologias e dependências

| Componente | Papel | Quando é necessário |
| --- | --- | --- |
| Windows x64 e Windows PowerShell 5.1 | Executar instaladores e helper | Instalação e coleta |
| Wallpaper Engine e Steam | Exibir e personalizar o wallpaper | Uso normal |
| HTML, CSS e JavaScript | Estrutura, aparência e comportamento da interface | Incluídos como código |
| C# e compilador .NET Framework do Windows | Acesso nativo e serviço de CPU | Coleta nativa e temperatura |
| RTSS | Medir FPS do aplicativo em foco | Opcional, para o card de FPS |
| LibreHardwareMonitor 0.9.6 e PawnIO 2.2.0 | Consultar sensores de CPU | Etapa opcional de temperatura |
| Driver NVIDIA com `nvidia-smi.exe` | Temperatura da GPU e VRAM | Quando disponível |
| Open-Meteo | Geocodificação e clima pela internet | Quando o clima estiver habilitado |

O RTSS é obtido pela [página oficial do Guru3D](https://www.guru3d.com/download/rtss-rivatuner-statistics-server-download/). As dependências de CPU vêm das publicações oficiais do [LibreHardwareMonitor](https://github.com/LibreHardwareMonitor/LibreHardwareMonitor/releases/tag/v0.9.6) e [PawnIO](https://github.com/namazso/PawnIO.Setup/releases/tag/2.2.0). O instalador verifica os hashes fixados e a assinatura do instalador PawnIO.

<a id="instalacao"></a>

## 🚀 Instalação

### Preparação

1. Instale e abra Steam e Wallpaper Engine.
2. Extraia o projeto em uma pasta local. Execute o instalador principal como usuário comum.
3. Confira se sua conta pode gravar em `projects\myprojects` dentro da instalação do Wallpaper Engine.

### Assistente de instalação

1. Dê dois cliques em [install.vbs](install.vbs) para abrir o assistente gráfico.
2. Na janela do assistente, escolha as opções de **FPS** e **temperatura da CPU** e clique em **Instalar / verificar**.
3. Acompanhe a barra de progresso e as mensagens. Em instalação nova, o assistente detecta o Wallpaper Engine, copia os arquivos e cria o pareamento local. Se o Jarvis já estiver instalado, verifica a conexão e configura as integrações escolhidas sem duplicar a entrada nem alterar suas preferências.
4. Se a opção FPS estiver marcada e o RTSS faltar, o assistente baixa o pacote automaticamente e confere seu SHA-256. Se a obtenção do pacote falhar, você pode abrir a página oficial e selecionar um arquivo manualmente.
5. O Jarvis verifica a assinatura MSI e executa o instalador oficial do RTSS em modo silencioso. Confirme a solicitação de administrador do Windows quando aparecer. O RTSS é iniciado para fornecer a leitura de FPS.
6. Mantenha o RTSS aberto com detecção do jogo habilitada. O MSI Afterburner não é exigido para FPS nem para a temperatura da CPU do Jarvis.
7. Para temperatura da CPU, confirme a elevação do Windows. Se já existir o serviço, ele será reaproveitado.
8. Quando o assistente terminar, feche o Wallpaper Engine pelo ícone da bandeja e abra-o de novo. Na biblioteca, selecione **My Jarvis Wallpaper**, aplique aos monitores e configure cada tela.

Em uma instalação nova, as opções de instalar o RTSS e o coletor de temperatura da CPU vêm marcadas. O wallpaper começa com os indicadores de CPU, RAM, GPU e FPS visíveis. Quando o RTSS fornece FPS para o processo em foco, o card também mostra o nome desse processo. É o nome técnico do processo, não necessariamente o título amigável do jogo. Cada temperatura aparece quando o respectivo sensor fornece uma leitura.

A barra indica etapas concluídas, não uma estimativa de tempo. Enquanto um download, uma verificação de assinatura ou a autorização do Windows estiver pendente, o percentual pode permanecer parado. Aguarde a mensagem final antes de fechar.

Erros e integrações pendentes aparecem na janela. Os registros de cada tentativa ficam na pasta temporária `MyJarvisSetup-<identificador>`, cujo caminho aparece no assistente; não contêm a chave de pareamento. Podem ser removidos depois de encerrar o assistente. A configuração sobre a instalação existente foi validada neste PC; a desinstalação completa e a instalação em outro computador ainda precisam de teste.

Cancelar uma etapa opcional mantém as outras métricas disponíveis. Uma solicitação de reinicialização do driver é informada para execução manual.

### Atualizar uma instalação existente

O botão **Instalar / verificar** não copia versões novas dos arquivos para uma instalação existente; ele verifica a conexão e configura as integrações escolhidas. Para atualizar o wallpaper e o helper, conclua a desinstalação com `uninstall.vbs` e depois execute `install.vbs` a partir da cópia atualizada do projeto. A instalação nova gera outro pareamento local. Ao terminar, abra o Wallpaper Engine, aplique o wallpaper aos monitores e confira as propriedades de cada tela.

### Destinos de instalações novas

| Item | Caminho |
| --- | --- |
| Entrada do Wallpaper Engine | `<Wallpaper Engine>\projects\myprojects\My-Jarvis-Wallpaper` |
| Helper e pareamento | `%LOCALAPPDATA%\MyJarvisWallpaper\Helper` |
| Atalho de inicialização | `My Jarvis Wallpaper helper.lnk` na pasta Inicializar do usuário |
| Serviço de CPU | `%ProgramFiles%\MyJarvisWallpaper\CpuTelemetry` |

O serviço Windows usa o nome `MyJarvisWallpaperCpuTemperature`.

<a id="personalizacao"></a>

## 🎛️ Personalização

Selecione o monitor no Wallpaper Engine e escolha **Horizontal** ou **Vertical** nas propriedades do wallpaper. Use o seletor de cor e os controles de visibilidade para definir o conteúdo.

As propriedades são salvas por monitor. Você pode ajustar:

- Tema e cores de destaque.
- Visibilidade do núcleo, relógio, data e saudação.
- Relógio digital, analógico ou ambos e exibição dos segundos.
- Cards e informações individuais de CPU, RAM, GPU e FPS.
- Informações de resolução e frequência dos monitores.
- Transferências dos discos, clima e cidade.

O card de clima fica ativado por padrão em instalações novas. Informe sua cidade nas propriedades do wallpaper para carregar a previsão.

O tamanho base acompanha as dimensões da tela. A disposição pertence ao layout escolhido. Núcleo, relógio e cards respeitam essa composição. Configure pausa, áudio e regras por monitor no próprio Wallpaper Engine.

Para o núcleo reagir, habilite a captura e escolha a saída de áudio que está tocando, inclusive a caixa Bluetooth. A captura precisa receber áudio do Windows.

<a id="manutencao"></a>

## 🗑️ Desinstalação

1. Execute [uninstall.vbs](uninstall.vbs) na raiz do projeto.
2. Na janela do Jarvis, marque **RTSS** e **PawnIO** se quiser remover também essas dependências. Clique em **Desinstalar** e confirme a autorização do Windows.
3. O assistente desvincula o Jarvis dos monitores e encerra o helper. Depois remove o atalho, o pareamento, o projeto visual e o serviço de CPU. Se o Jarvis ainda estiver selecionado e o Wallpaper Engine estiver fechado, abra-o e repita a etapa.
4. Depois de remover os arquivos do Jarvis, o assistente trata as dependências selecionadas. Ele encerra o RTSS antes de abrir seu desinstalador oficial e, em seguida, trata o driver PawnIO. Se algum desinstalador oferecer reiniciar, escolha **mais tarde** para as outras etapas terminarem.
5. Confira o resultado por componente. Se a janela final indicar reinicialização, reinicie o Windows e abra `uninstall.vbs` novamente para conferir as dependências pendentes. Reabra o Wallpaper Engine para atualizar a biblioteca.

A pasta do código-fonte é independente da instalação. Ela pode ser guardada para desenvolvimento ou apagada pelo usuário após a remoção. Se uma etapa falhar ou for cancelada, o assistente informa que a remoção ficou incompleta. O Windows pode solicitar reinicialização para liberar um driver.

Para reinstalar o wallpaper, conclua a remoção e execute `install.vbs` novamente.

<a id="estrutura"></a>

## 📁 Estrutura e responsabilidades

```text
My Jarvis Wallpaper/
├── install.vbs                           # Entrada de instalação por duplo clique
├── uninstall.vbs                         # Entrada de desinstalação por duplo clique
├── package.json                          # Metadados e ferramentas de desenvolvimento
├── package-lock.json                     # Versões reproduzíveis das ferramentas
├── README.md                             # Documentação do projeto
├── LICENSE                               # Licença e créditos
├── .gitignore                            # Exclusões do versionamento
├── .graphifyignore                       # Exclusões do índice local
├── scripts/
│   ├── install.ps1                       # Instalação e configuração guiada
│   ├── Assistente-Instalacao.ps1          # Janela Windows com progresso e diagnóstico
│   ├── uninstall.ps1                     # Desinstalação dos componentes
│   ├── Install-CpuTemperature.ps1        # Instalação elevada do serviço de CPU
│   └── Key-Gen.ps1                       # Pareamento para desenvolvimento
├── services/
│   └── cpu/
│       └── CpuTemperatureService.cs      # Serviço de temperatura em segundo plano
├── helper/
│   ├── start-helper.vbs                  # Lançador em segundo plano
│   ├── aplicacao/
│   │   └── ColetarMetricas.ps1           # Coordena coleta e payload
│   └── infraestrutura/
│       ├── ProvedoresMetricas.ps1        # Adaptadores de leitura
│       ├── HttpLocal.ps1                 # Endpoint local e pareamento
│       └── TelemetriaNativa.cs           # APIs Windows e RTSS
└── wallpaper/
    ├── index.html                        # Estrutura da interface
    ├── project.json                      # Propriedades do Wallpaper Engine
    ├── preview.jpg                       # Miniatura
    └── assets/
        ├── css/
        │   ├── tokens.css                # Valores visuais e temas
        │   ├── base.css                  # Página e estilos globais
        │   ├── componentes.css           # Cards e utilitários compartilhados
        │   ├── relogio.css               # Relógio e data
        │   ├── nucleo.css                # Núcleo reativo
        │   ├── layouts.css               # Composição por orientação
        │   └── cards/
        │       ├── desempenho.css        # Desempenho e detalhes da GPU
        │       ├── clima.css             # Clima
        │       ├── midia.css             # Tocando agora
        │       ├── discos.css            # Discos
        │       ├── rede.css              # Rede
        │       ├── processos.css         # Processos
        │       └── sistema.css           # Sistema e monitores
        └── js/
            ├── apresentacao.js           # Textos, relógio e formatação
            ├── metricas.js               # Contrato e renderização das métricas
            ├── integracoes.js            # Clima, mídia e áudio
            └── inicializacao.js          # Inicialização e opções por monitor
```

<a id="processos"></a>

## ⚙️ Funcionamento em segundo plano

Ao entrar no Windows, o atalho do usuário inicia `start-helper.vbs`, que usa o Windows PowerShell do sistema para abrir o coletor sem janela. A API local atende com a última amostra enquanto a coleta está em andamento. Se a coleta travar ou o processo encerrar, o lançador tenta iniciar novamente após cinco segundos.

As métricas do PC e os cards são atualizados em ciclos de dois segundos. O tempo de leitura do hardware pode prolongar um ciclo. As informações dos monitores são consultadas ao iniciar o helper e quando uma instância do wallpaper inicia ou recarrega. Relógio e animação têm ciclos próprios para preservar a fluidez. O clima é consultado a cada 15 minutos; em caso de falha, a próxima tentativa ocorre após um minuto.

O helper atende o wallpaper somente neste computador, com uma chave de pareamento criada durante a instalação. Quando uma fonte não fornece dados, a informação correspondente fica indisponível.

O serviço de CPU roda como LocalSystem e grava somente `horário|temperatura`, com uma casa decimal, a cada dois segundos. O helper aceita amostras com até 15 segundos. A pasta permite escrita a administradores e SYSTEM e leitura ao usuário indicado na instalação.

<a id="seguranca"></a>

## 🔐 Segurança e privacidade

As métricas são servidas no endereço local. Os nomes curtos de processos aparecem no endpoint autenticado, sem PID, caminho ou linha de comando. Proteja a chave, que é legível por quem tiver acesso aos arquivos da instalação.

O card de clima começa ativo em instalações novas, com a cidade em branco. Quando você informa uma cidade, o wallpaper envia esse texto à geocodificação e as coordenadas resultantes ao serviço de previsão do Open-Meteo. O provedor também recebe o IP das requisições. Para suspender as consultas, desmarque o card ou apague a cidade. Consulte os [termos e a política do Open-Meteo](https://open-meteo.com/en/terms).

O instalador gera um par de chaves por máquina. O script de desenvolvimento `Key-Gen.ps1` grava arquivos na pasta do projeto. Evite usá-lo dentro de uma pasta sincronizada, já que o OneDrive pode copiar os arquivos que o Git ignora.

Drivers de kernel e serviços elevados ampliam o acesso ao hardware. A etapa de CPU é opcional, verifica os arquivos distribuídos e precisa de confirmação do Windows. Compatibilidade depende do hardware e das políticas de segurança da máquina.

Antes de compartilhar um ZIP, exclua chaves, logs, índices, binários baixados e metadados de instalação. O `.gitignore` afeta o Git e não filtra arquivos ao compactar pelo Explorador. A conformidade com a LGPD depende do contexto e do tratamento efetivo dos dados.

<a id="validacao"></a>

## ✅ Validação do repositório

O GitHub Actions roda o [Code Check](.github/workflows/check.yml) em pushes, pull requests e execuções manuais. O **Repository Check** consolida três verificações: segredos e arquivos privados no histórico, sintaxe e conteúdo do pacote, e testes de regressão com dados fictícios.

Para contribuir, instale Node.js 24.13.0 ou superior e rode `npm ci` na raiz após clonar o repositório. O Husky verifica os arquivos preparados e valida mensagens no padrão Conventional Commits, por exemplo `fix(instalador): corrigir detecção do RTSS`. Rode `npm run check` para rodar o lint e os testes JavaScript. O GitHub repete essas verificações, valida os commits do pull request e confere os scripts pelo Windows PowerShell 5.1.

No Windows, `npm run reset-project` reinstala as dependências de desenvolvimento pelo lockfile, configura os hooks do Git e executa lint, testes, verificações do pacote e auditoria de dependências. O comando substitui a pasta local `node_modules` e precisa de acesso ao registro npm.

O Node.js é usado nas ferramentas de desenvolvimento. Quem instala o wallpaper só precisa dos requisitos do Windows e do Wallpaper Engine descritos acima.

Antes de publicar uma versão, faça também o teste em um Windows com Wallpaper Engine. Confira a instalação, o pareamento, o FPS com um jogo em foco e a remoção das dependências selecionadas, incluindo a verificação após reiniciar quando necessário.

<a id="problemas"></a>

## 🩺 Solução de problemas

| Sintoma | Verificação |
| --- | --- |
| FPS indisponível | RTSS aberto, jogo em foco e detecção do jogo habilitada |
| Temperatura CPU indisponível | Serviço `MyJarvisWallpaperCpuTemperature`, driver e suporte do hardware |
| Núcleo sem reação | Saída de captura e regra de execução durante áudio no Wallpaper Engine |
| Métricas sem atualização | Helper ativo, porta local e pareamento entre as duas partes |
| Destino já existe | Execute `uninstall.vbs` e depois instale novamente |
| Pasta do código em uso | Encerre prévias e confira se processos usam a raiz como diretório de trabalho |

<a id="licenca"></a>

## 📜 Licença

O My Jarvis Wallpaper é desenvolvido e mantido por Matheus Pimentel do Couto. A licença contém os avisos de copyright aplicáveis e uma tradução informativa em português brasileiro.

A [licença MIT](LICENSE) permite uso, modificação e distribuição gratuitos e exige preservar o aviso de licença e copyright. Seu uso não exige cadastro ou pagamento. Ela também informa a ausência de garantia. Dependências de terceiros seguem suas respectivas licenças, e o RTSS tem condições próprias de distribuição. Consulte o [texto MIT da Open Source Initiative](https://opensource.org/license/mit).

<a id="autor"></a>

## 👨‍💻 Autor

**Matheus Pimentel do Couto**  
GitHub [@matheuspcouto](https://github.com/matheuspcouto)  
LinkedIn [Matheus Pimentel do Couto](https://www.linkedin.com/in/matheuspcouto/)

---

🔴 **My Jarvis Wallpaper** · Wallpaper Engine · PowerShell · C# · HTML, CSS e JavaScript
