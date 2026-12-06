/* My Jarvis Wallpaper — textos, formatação e estado de apresentação. Carregado primeiro. */
const $ = (id) => document.getElementById(id);
// ?demo: dados fictícios para a prévia local
const DEMO = /[?&]demo\b/.test(location.search);

// ── Português do Brasil ──
const I18N = {
  pt: {
    locale: 'pt-BR',
    night: 'Boa noite',
    morning: 'Bom dia',
    afternoon: 'Boa tarde',
    evening: 'Boa noite',
    week: 'Semana',
    day: 'Dia',
    w_greet: 'Saudação',
    w_analog: 'Relógio analógico',
    w_clock: 'Relógio',
    w_date: 'Data',
    w_datesub: 'Semana / dia',
    w_offline: 'Aviso',
    w_music: 'Música',
    offline: 'Dados do sistema indisponíveis: o <b>helper</b> não está ativo.',
    weather: 'Clima',
    loading: 'Carregando…',
    now_playing: 'Tocando agora',
    performance: 'Desempenho',
    disks: 'Discos',
    network: 'Rede',
    processes: 'Processos',
    system: 'Sistema',
    os: 'Sistema operacional',
    monitors: 'Monitores',
    thread: 'thread',
    threads: 'threads',
    free: 'livres',
    read: 'Leitura',
    write: 'Gravação',
    gpu_3d: 'Uso 3D',
    unavailable: 'Indisponível',
    no_track: 'Nada tocando',
    playing: '▶ Tocando',
    paused: '❚❚ Pausado',
    only_we: 'Disponível somente no Wallpaper Engine',
    wx_city: 'Informe sua cidade no painel do Wallpaper Engine (Clima → Cidade).',
    wx_notfound: 'Cidade "{0}" não encontrada.',
    wx_error: 'Clima indisponível. Verificando a conexão e tentando novamente.',
    humidity: 'Umidade',
    feels: 'Sensação térmica',
    minmax: 'Mín. / Máx.'
  }
};
let LANG = 'pt';
const t = (k, ...args) => String(I18N.pt[k] ?? k).replace(/\{(\d)\}/g, (_, i) => args[i]);
function aplicarTextos() {
  document.documentElement.lang = I18N.pt.locale;
  document.querySelectorAll('[data-i18n]').forEach((el) => {
    el.innerHTML = t(el.dataset.i18n);
  });
}
const estadoInterface = {
  formato24Horas: true,
  exibirSegundos: true,
  exibirAno: true,
  exibirSemana: true,
  exibirDiaAno: true,
  exibirSistema: true,
  exibirResolucao: true,
  exibirFrequencia: true,
  exibirNucleo: true,
  exibirCPU: true,
  exibirRAM: true,
  exibirGPU: true,
  exibirFPS: true,
  exibirNome: true,
  nomePersonalizado: '',
  exibirRelogio: true,
  tipoRelogio: 'digital',
  numerosAnalogicos: true,
  exibirTransferenciasDisco: true,
  cidadeClima: '',
  corDestaque: '1 0 0',
  corDestaqueSecundaria: '1 0 0'
};
const pad = (n) => String(n).padStart(2, '0');
const cap = (s) => s.charAt(0).toUpperCase() + s.slice(1);
const css = (name) => getComputedStyle(document.documentElement).getPropertyValue(name).trim();
const root = document.documentElement.style;

// ── Formatação de valores ──

function bytes(b, dec = 1) {
  const u = ['B', 'KB', 'MB', 'GB', 'TB'];
  let i = 0;
  while (b >= 1024 && i < u.length - 1) {
    b /= 1024;
    i++;
  }
  return `${b.toFixed(i < 2 ? 0 : dec)} ${u[i]}`;
}
const rate = (b) => bytes(b) + '/s';
const mmss = (s) => {
  s = Math.max(0, Math.floor(s || 0));
  return `${Math.floor(s / 60)}:${pad(s % 60)}`;
};

// ── Relógio ──

function numeroSemana(d) {
  const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
  const day = t.getUTCDay() || 7;
  t.setUTCDate(t.getUTCDate() + 4 - day);
  return Math.ceil(((t - Date.UTC(t.getUTCFullYear(), 0, 1)) / 864e5 + 1) / 7);
}

function atualizarSaudacao() {
  const hr = new Date().getHours();
  const greeting = t(hr < 5 ? 'night' : hr < 13 ? 'morning' : hr < 18 ? 'afternoon' : 'evening');
  const name = estadoInterface.exibirNome ? estadoInterface.nomePersonalizado : '';
  $('saudacao').textContent = name ? `${greeting}, ${name}` : greeting;
}

function atualizarData(d) {
  $('data').textContent =
    cap(
      d.toLocaleDateString(t('locale'), {
        weekday: 'long',
        day: 'numeric',
        month: 'long'
      })
    ) + (estadoInterface.exibirAno ? ' ' + d.getFullYear() : '');
  const doy = Math.floor((d - new Date(d.getFullYear(), 0, 1)) / 864e5) + 1;
  const sub = [];
  if (estadoInterface.exibirSemana) sub.push(`${t('week')} ${numeroSemana(d)}`);
  if (estadoInterface.exibirDiaAno) sub.push(`${t('day')} ${doy}`);
  $('data-complementar').textContent = sub.join(' · ');
  $('data-complementar').classList.toggle('oculto', !sub.length);
}

function atualizarRelogio() {
  const d = new Date();
  let h = d.getHours(),
    suffix = '';
  if (!estadoInterface.formato24Horas) {
    suffix = h < 12 ? ' AM' : ' PM';
    h = h % 12 || 12;
  }
  $('horas').textContent = estadoInterface.formato24Horas ? pad(h) : h;
  $('minutos').textContent = pad(d.getMinutes());
  $('segundos').textContent = (estadoInterface.exibirSegundos ? pad(d.getSeconds()) : '') + suffix;
  atualizarSaudacao();
  atualizarData(d);
  setTimeout(atualizarRelogio, 1000 - d.getMilliseconds() + 5);
}

// ── Relógio analógico ──

function criarRelogioAnalogico() {
  let s = '<svg viewBox="0 0 200 200"><circle class="a-face" cx="100" cy="100" r="97"/>';
  for (let i = 0; i < 60; i++) {
    const a = (i * Math.PI) / 30,
      long = i % 5 === 0,
      r1 = long ? 80 : 87,
      r2 = 92;
    s += `<line class="${long ? 'a-tick5' : 'a-tick'}" x1="${100 + r1 * Math.sin(a)}" y1="${100 - r1 * Math.cos(a)}" x2="${100 + r2 * Math.sin(a)}" y2="${100 - r2 * Math.cos(a)}"/>`;
  }

  if (estadoInterface.numerosAnalogicos) {
    for (let h = 1; h <= 12; h++) {
      const a = (h * Math.PI) / 6;
      s += `<text class="a-num" x="${100 + 67 * Math.sin(a)}" y="${100 - 67 * Math.cos(a)}">${h}</text>`;
    }
  }

  s +=
    '<line id="a-h" class="a-hour" x1="100" y1="100" x2="100" y2="50"/>' +
    '<line id="a-m" class="a-min" x1="100" y1="100" x2="100" y2="26"/>' +
    '<line id="a-s" class="a-sec" x1="100" y1="118" x2="100" y2="16"/>' +
    '<circle class="a-dot" cx="100" cy="100" r="5"/></svg>';
  $('relogio-analogico').innerHTML = s;
}

function atualizarRelogioAnalogico() {
  if ($('relogio-analogico').classList.contains('oculto')) return;

  const d = new Date();
  const sec = d.getSeconds() + d.getMilliseconds() / 1000;
  const min = d.getMinutes() + sec / 60;
  const hr = (d.getHours() % 12) + min / 60;

  $('a-h').setAttribute('transform', `rotate(${hr * 30} 100 100)`);
  $('a-m').setAttribute('transform', `rotate(${min * 6} 100 100)`);
  $('a-s').setAttribute('transform', `rotate(${sec * 6} 100 100)`);
  $('a-s').style.display = estadoInterface.exibirSegundos ? '' : 'none';
}
