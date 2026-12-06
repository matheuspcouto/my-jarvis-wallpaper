/* My Jarvis Wallpaper — layouts, propriedades por monitor e inicialização. Carregado por último. */
// ── Visibilidade dos cartões ──
// Cada opção do Wallpaper Engine aponta para o ID do elemento que ela controla.
const VISIBILIDADE = {
  showgreeting: 'saudacao',
  showdate: 'data',
  showweather: 'card-clima',
  showmusic: 'card-midia',
  showdisks: 'card-discos',
  shownetwork: 'card-rede',
  showtop: 'card-processos',
  showsysinfo: 'card-sistema',
  showos: 'linha-sistema-operacional',
  showmonitors: 'linha-monitores',
  showcpuusage: 'cpu-uso',
  showcpuname: 'cpu-modelo',
  showcputhreads: 'cpu-threads',
  showcputemperature: 'cpu-temperatura',
  showramusage: 'ram-uso',
  showramcapacity: 'ram-modelo',
  showramdetails: 'ram-detalhes',
  showgpuusage: 'gpu-uso',
  showgpuname: 'gpu-modelo',
  showgpuvram: 'gpu-vram',
  showgputemperature: 'gpu-temperatura',
  showwarning: 'desconectado'
};

const estaVisivel = (id) => {
  const c = $(id).classList;
  return !c.contains('oculto') && !c.contains('off') && !c.contains('idle');
};

function atualizarCardDesempenho() {
  $('bloco-cpu').classList.toggle(
    'oculto',
    !estadoInterface.exibirCPU ||
      !['cpu-uso', 'cpu-modelo', 'cpu-threads', 'cpu-temperatura'].some(estaVisivel)
  );
  $('bloco-ram').classList.toggle(
    'oculto',
    !estadoInterface.exibirRAM || !['ram-uso', 'ram-modelo', 'ram-detalhes'].some(estaVisivel)
  );
  $('bloco-gpu').classList.toggle(
    'oculto',
    !estadoInterface.exibirGPU ||
      !['gpu-uso', 'gpu-modelo', 'gpu-vram', 'gpu-temperatura'].some(estaVisivel)
  );
  $('bloco-fps').classList.toggle('oculto', !estadoInterface.exibirFPS);
  const visibleCount = ['bloco-cpu', 'bloco-ram', 'bloco-gpu', 'bloco-fps'].filter(
    estaVisivel
  ).length;
  const hasGauges =
    (estadoInterface.exibirCPU && estaVisivel('cpu-uso')) ||
    (estadoInterface.exibirRAM && estaVisivel('ram-uso')) ||
    (estadoInterface.exibirGPU && estaVisivel('gpu-uso')) ||
    estadoInterface.exibirFPS;
  const aneis = $('aneis-desempenho');
  const hasTwoRows = visibleCount === 4;
  aneis.style.setProperty('--colunas-aneis', hasTwoRows ? '2' : String(Math.max(1, visibleCount)));
  aneis.style.setProperty('--linhas-aneis', hasTwoRows ? '2' : '1');
  aneis.classList.toggle('oculto', !hasGauges);
  $('card-desempenho').classList.toggle('oculto', !hasGauges);
}

function atualizarCardSistema() {
  const hasDetails =
    estadoInterface.exibirSistema &&
    ['linha-sistema-operacional', 'linha-monitores'].some(estaVisivel);
  $('card-sistema').classList.toggle('oculto', !hasDetails);
}

function atualizarGrupos() {
  const analog = estadoInterface.exibirRelogio && estadoInterface.tipoRelogio !== 'digital',
    digital = estadoInterface.exibirRelogio && estadoInterface.tipoRelogio !== 'analog';
  $('relogio-analogico').classList.toggle('oculto', !analog);
  $('horario-digital').classList.toggle('oculto', !digital);
  $('linha-relogio').classList.toggle('ambos', analog && digital);
  $('linha-relogio').classList.toggle('oculto', !analog && !digital);
  $('nucleo-jarvis').classList.toggle('oculto', !estadoInterface.exibirNucleo);
  document.body.classList.toggle('nucleo-oculto', !estadoInterface.exibirNucleo);
  atualizarCardDesempenho();
  atualizarCardSistema();
  $('linha-superior').classList.toggle('oculto', !['card-clima', 'card-midia'].some(estaVisivel));
  $('linha-intermediaria').classList.toggle(
    'oculto',
    !['card-discos', 'card-sistema'].some(estaVisivel)
  );
  $('linha-rede-processos').classList.toggle(
    'oculto',
    !['card-rede', 'card-processos'].some(estaVisivel)
  );
  dimensoesNucleo = null;
  desenharGraficoRede();
}

// ── Propriedades recebidas do Wallpaper Engine ──
let temporizadorCidade = null;
window.wallpaperPropertyListener = {
  applyUserProperties(p) {
    for (const key in VISIBILIDADE) {
      if (p[key]) {
        $(VISIBILIDADE[key]).classList.toggle('oculto', !p[key].value);
      }
    }

    const set = (key, prop, fn = (v) => v) => {
      if (p[key]) estadoInterface[prop] = fn(p[key].value);
    };

    set('use24h', 'formato24Horas');
    set('showseconds', 'exibirSegundos');
    set('showyear', 'exibirAno');
    set('showweek', 'exibirSemana');
    set('showdayofyear', 'exibirDiaAno');
    set('showsysinfo', 'exibirSistema');
    set('showcpu', 'exibirCPU');
    set('showram', 'exibirRAM');
    set('showgpu', 'exibirGPU');
    set('showfps', 'exibirFPS');
    set('showresolution', 'exibirResolucao');
    set('showrefresh', 'exibirFrequencia');
    set('showname', 'exibirNome');
    set('customname', 'nomePersonalizado', (v) => (v || '').trim());
    set('showclock', 'exibirRelogio');
    set('clockstyle', 'tipoRelogio');
    set('showcore', 'exibirNucleo');
    set('showdiskio', 'exibirTransferenciasDisco');
    set('accentcolor', 'corDestaque');
    set('accentcolor2', 'corDestaqueSecundaria');

    if (p.layoutmode) aplicarOrientacao(p.layoutmode.value);

    if (p.analognumbers) {
      estadoInterface.numerosAnalogicos = p.analognumbers.value;
      criarRelogioAnalogico();
    }

    if (p.theme) {
      document.documentElement.dataset.theme = p.theme.value;
      coresNucleo = null;
    }

    if (p.weathercity) {
      estadoInterface.cidadeClima = (p.weathercity.value || '').trim();
    }

    // O Wallpaper Engine pode emitir um evento por tecla digitada no campo Cidade.
    if (p.weathercity || p.showweather) {
      clearTimeout(temporizadorCidade);
      temporizadorCidade = setTimeout(carregarClima, 1200);
    }

    if (p.accentcolor || p.accentcolor2) aplicarCoresDestaque();

    if (ultimaAmostra) renderizarMonitores(ultimaAmostra.displays);
    atualizarSaudacao();
    atualizarData(new Date());
    renderizarDiscos();
    renderizarProcessos();
    atualizarGrupos();
  }
};

// ── Layout por monitor ──
let LAYOUT_VERTICAL = false;

function aplicarOrientacao(mode) {
  LAYOUT_VERTICAL = mode === 'portrait';
  document.body.classList.toggle('layout-vertical', LAYOUT_VERTICAL);
  document.body.classList.toggle('layout-horizontal', !LAYOUT_VERTICAL);
  desenharGraficoRede();
}

// ── Demonstração (?demo): dados fictícios para prévia local ──

function metricasDemonstracao() {
  const w = (a, b) => a + Math.random() * (b - a);
  return {
    ts: Date.now(),
    name: 'Alex',
    os: 'Windows 11 Pro',
    cpuName: 'AMD Ryzen 7 7800X3D',
    cpuTemperature: 54,
    gpuName: 'NVIDIA GeForce RTX 4070',
    cores: 16,
    cpu: w(14, 22),
    gpu: w(30, 40),
    gpuMemoryUsed: 4.2 * 1024 ** 3,
    gpuMemoryTotal: 12 * 1024 ** 3,
    gpuTemperature: 61,
    fps: 75,
    ramInstalled: 32 * 1024 ** 3,
    ramType: 'DDR4',
    ramTot: 32 * 1024 ** 3,
    ramUsed: 13.6 * 1024 ** 3,
    disks: [
      {
        n: 'C:',
        l: '',
        t: 1000e9,
        f: 412e9,
        r: w(1e6, 6e6),
        w: w(2e5, 2e6)
      },
      {
        n: 'D:',
        l: 'Jogos',
        t: 2000e9,
        f: 845e9,
        r: 0,
        w: 0
      }
    ],
    down: w(2e5, 9e5),
    up: w(4e4, 2e5),
    displays: [
      {
        n: 'Tela 1',
        primary: true,
        width: 1920,
        height: 1080,
        hz: 75
      },
      {
        n: 'Tela 2',
        primary: false,
        width: 1080,
        height: 1920,
        hz: 165
      }
    ],
    topCpu: [
      ['Game', 6.2],
      ['Browser', 3.1],
      ['Discord', 1.2],
      ['Spotify', 0.8],
      ['Explorer', 0.4]
    ].map(([n, v]) => ({
      n,
      v
    })),
    topRam: [
      ['Browser', 3.1e9],
      ['Game', 2.6e9],
      ['Discord', 6.4e8],
      ['Spotify', 4.1e8],
      ['Explorer', 2.2e8]
    ].map(([n, v]) => ({
      n,
      v
    }))
  };
}

function climaDemonstracao() {
  return {
    current: {
      temperature_2m: 14,
      apparent_temperature: 13,
      relative_humidity_2m: 62,
      weather_code: 1,
      is_day: 1
    },
    daily: {
      temperature_2m_min: [7],
      temperature_2m_max: [17]
    }
  };
}
if (DEMO) {
  estadoMidia.title = 'Starlight';
  estadoMidia.state = integracaoMidia.PLAYBACK_PLAYING;
  estadoMidia.pos = 83;
  estadoMidia.dur = 241;
  estadoMidia.at = performance.now();
  $('midia-artista').textContent = 'Night Drive';
  $('midia-album').textContent = 'Midnight Roads';
}

// ── Inicialização ──
aplicarOrientacao('landscape');
aplicarTextos();
criarRelogioAnalogico();
aplicarCoresDestaque();
atualizarRelogio();
atualizarGrupos();
carregarMetricas();
setInterval(carregarMetricas, 2000);
carregarClima();
atualizarMidia();
requestAnimationFrame(animarQuadro);
addEventListener('resize', desenharGraficoRede);

// Na demonstração, as opções podem ser passadas na URL, por exemplo: ?demo&theme=light&clockstyle=both
if (DEMO) {
  const props = {};
  for (const [k, v] of new URLSearchParams(location.search)) {
    if (k === 'demo') continue;
    props[k] = {
      value: v === 'true' ? true : v === 'false' ? false : v !== '' && !isNaN(v) ? Number(v) : v
    };
  }
  if (Object.keys(props).length) window.wallpaperPropertyListener.applyUserProperties(props);
}
