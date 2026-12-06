/* My Jarvis Wallpaper — clima opcional, mídia e áudio do Wallpaper Engine. */
// ── Clima (Open-Meteo) ──
// Código meteorológico WMO -> [descrição em português, ícone de dia, ícone de noite]
const WMO = {
  0: ['Céu limpo', '☀️', '🌙'],
  1: ['Predominantemente limpo', '🌤️', '🌙'],
  2: ['Parcialmente nublado', '⛅', '☁️'],
  3: ['Nublado', '☁️'],
  45: ['Nevoeiro', '🌫️'],
  48: ['Nevoeiro com geada', '🌫️'],
  51: ['Garoa fraca', '🌦️'],
  53: ['Garoa', '🌦️'],
  55: ['Garoa intensa', '🌧️'],
  56: ['Garoa congelante', '🌧️'],
  57: ['Garoa congelante intensa', '🌧️'],
  61: ['Chuva fraca', '🌦️'],
  63: ['Chuva', '🌧️'],
  65: ['Chuva forte', '🌧️'],
  66: ['Chuva congelante', '🌧️'],
  67: ['Chuva congelante forte', '🌧️'],
  71: ['Neve fraca', '🌨️'],
  73: ['Neve', '❄️'],
  75: ['Neve forte', '❄️'],
  77: ['Grãos de neve', '🌨️'],
  80: ['Pancadas fracas', '🌦️'],
  81: ['Pancadas de chuva', '🌧️'],
  82: ['Pancadas fortes', '⛈️'],
  85: ['Pancadas de neve', '🌨️'],
  86: ['Pancadas fortes de neve', '❄️'],
  95: ['Trovoada', '⛈️'],
  96: ['Trovoada com granizo', '⛈️'],
  99: ['Trovoada com granizo forte', '⛈️']
};

const wmo = (code, day = 1) => {
  const w = WMO[code] || ['Indisponível', '🌡️'];
  return {
    text: w[0],
    icon: !day && w[2] ? w[2] : w[1]
  };
};

const estadoClima = {
  query: null,
  lat: null,
  lon: null,
  name: ''
};

let temporizadorClima = null;
let requisicaoClima = null;

async function consultarClimaJson(url, signal) {
  const response = await fetch(url, {
    signal,
    credentials: 'omit',
    redirect: 'error',
    referrerPolicy: 'no-referrer'
  });
  if (!response.ok) throw new Error('Serviço de clima indisponível');
  return response.json();
}

function mostrarMensagemClima(msg) {
  $('clima-mensagem').textContent = msg;
  $('clima-mensagem').classList.remove('oculto');
  $('clima-conteudo').classList.add('oculto');
}

async function carregarClima() {
  clearTimeout(temporizadorClima);
  // Cancela a consulta anterior ao trocar a cidade ou ocultar o cartão.
  requisicaoClima?.abort();
  if ($('card-clima').classList.contains('oculto')) return;
  if (DEMO) {
    estadoClima.name = 'Bolzano';
    renderizarClima(climaDemonstracao());
    return;
  }
  const city = estadoInterface.cidadeClima;
  if (!city) {
    $('clima-titulo').textContent = t('weather');
    mostrarMensagemClima(t('wx_city'));
    return;
  }
  const request = new AbortController();
  requisicaoClima = request;
  const timeout = setTimeout(() => request.abort(), 10000);
  try {
    if (estadoClima.query !== city) {
      const url = `https://geocoding-api.open-meteo.com/v1/search?name=${encodeURIComponent(city)}&count=1&language=${LANG}&format=json`;
      const g = await consultarClimaJson(url, request.signal);
      if (request.signal.aborted || estadoInterface.cidadeClima !== city) return;
      if (!g.results?.length) {
        mostrarMensagemClima(t('wx_notfound', city));
        return;
      }
      const r = g.results[0];
      if (!Number.isFinite(r.latitude) || !Number.isFinite(r.longitude))
        throw new Error('Coordenadas inválidas');
      const locationParts = [r.name, r.admin1, r.country_code === 'BR' ? 'Brasil' : r.country]
        .filter((part) => typeof part === 'string' && part)
        .filter(
          (part, index, parts) =>
            parts.findIndex((value) => value.toLocaleLowerCase() === part.toLocaleLowerCase()) ===
            index
        );
      Object.assign(estadoClima, {
        query: city,
        lat: r.latitude,
        lon: r.longitude,
        name: locationParts.join(', ')
      });
    }
    const url =
      `https://api.open-meteo.com/v1/forecast?latitude=${estadoClima.lat}&longitude=${estadoClima.lon}` +
      '&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,is_day' +
      '&daily=temperature_2m_min,temperature_2m_max&forecast_days=1' +
      '&timezone=auto';
    const weather = await consultarClimaJson(url, request.signal);
    if (request.signal.aborted || estadoInterface.cidadeClima !== city) return;
    if (!Number.isFinite(weather.current?.temperature_2m)) throw new Error('Temperatura inválida');
    renderizarClima(weather);
  } catch {
    if (
      requisicaoClima !== request ||
      estadoInterface.cidadeClima !== city ||
      $('card-clima').classList.contains('oculto')
    )
      return;
    mostrarMensagemClima(t('wx_error'));
    clearTimeout(temporizadorClima);
    temporizadorClima = setTimeout(carregarClima, 60000);
  } finally {
    clearTimeout(timeout);
  }
}

function renderizarClima(w) {
  if (!w) return;
  const c = w.current;
  const now = wmo(c.weather_code, c.is_day);
  $('clima-titulo').textContent = t('weather');
  $('clima-icone').textContent = now.icon;
  $('clima-temperatura').textContent = `${Math.round(c.temperature_2m)}°`;
  $('clima-cidade').textContent = estadoClima.name;
  $('clima-umidade').textContent = Number.isFinite(c.relative_humidity_2m)
    ? `${c.relative_humidity_2m}% - ${now.text}`
    : now.text;
  const feels = Number.isFinite(c.apparent_temperature) ? c.apparent_temperature : c.temperature_2m;
  const min = w.daily && w.daily.temperature_2m_min ? w.daily.temperature_2m_min[0] : NaN;
  const max = w.daily && w.daily.temperature_2m_max ? w.daily.temperature_2m_max[0] : NaN;
  $('clima-sensacao-termica').textContent = `${t('feels')}: ${Math.round(feels)}°`;
  $('clima-minima-maxima').textContent =
    `${t('minmax')}: ${Number.isFinite(min) && Number.isFinite(max) ? `${Math.round(min)}° / ${Math.round(max)}°` : '–'}`;
  $('clima-mensagem').classList.add('oculto');
  $('clima-conteudo').classList.remove('oculto');
  clearTimeout(temporizadorClima);
  temporizadorClima = setTimeout(carregarClima, 15 * 60000);
}

// ── Música (integração multimídia do Wallpaper Engine) ──
const estadoMidia = {
  state: 0,
  pos: 0,
  dur: 0,
  at: 0,
  title: ''
};

const integracaoMidia = window.wallpaperMediaIntegration || {
  PLAYBACK_STOPPED: 0,
  PLAYBACK_PLAYING: 1,
  PLAYBACK_PAUSED: 2
};

function atualizarMidia() {
  $('midia-titulo').textContent = estadoMidia.title || t('no_track');
  $('midia-estado').textContent =
    estadoMidia.state === integracaoMidia.PLAYBACK_PLAYING
      ? t('playing')
      : estadoMidia.state === integracaoMidia.PLAYBACK_PAUSED
        ? t('paused')
        : '';
  aplicarCoresDestaque();
  atualizarGrupos();
}

if (window.wallpaperRegisterMediaPropertiesListener) {
  window.wallpaperRegisterMediaPropertiesListener((e) => {
    estadoMidia.title = e.title || '';
    $('midia-artista').textContent = e.artist || e.albumArtist || '';
    $('midia-album').textContent = e.albumTitle || '';
    atualizarMidia();
  });
  window.wallpaperRegisterMediaThumbnailListener((e) => {
    const thumbnail = typeof e.thumbnail === 'string' ? e.thumbnail : '';
    const art = /^data:image\/(?:png|jpeg|webp|gif|bmp);base64,[A-Za-z0-9+/=]+$/i.test(thumbnail)
      ? thumbnail
      : '';
    $('midia-capa').style.backgroundImage = art ? `url("${art}")` : '';
    $('midia-capa').classList.toggle('com-capa', !!art);
    aplicarCoresDestaque();
  });
  window.wallpaperRegisterMediaPlaybackListener((e) => {
    estadoMidia.state = e.state;
    estadoMidia.at = performance.now();
    atualizarMidia();
  });
  if (window.wallpaperRegisterMediaTimelineListener) {
    window.wallpaperRegisterMediaTimelineListener((e) => {
      estadoMidia.pos = e.position;
      estadoMidia.dur = e.duration;
      estadoMidia.at = performance.now();
    });
  }
} else if (!DEMO) {
  $('midia-album').dataset.i18n = 'only_we';
}

function atualizarProgressoMidia() {
  if (!estadoMidia.dur) {
    $('midia-progresso').style.width = '0';
    $('midia-posicao').textContent = '';
    $('midia-duracao').textContent = '';
    return;
  }
  const pos = Math.min(
    estadoMidia.dur,
    estadoMidia.pos +
      (estadoMidia.state === integracaoMidia.PLAYBACK_PLAYING
        ? (performance.now() - estadoMidia.at) / 1000
        : 0)
  );
  $('midia-progresso').style.width = ((pos / estadoMidia.dur) * 100).toFixed(2) + '%';
  $('midia-posicao').textContent = mmss(pos);
  $('midia-duracao').textContent = mmss(estadoMidia.dur);
}

// ── Cores da interface ──
const converterRgb = (v) =>
  'rgb(' +
  v
    .split(' ')
    .map((c) => Math.round(parseFloat(c) * 255))
    .join(',') +
  ')';

function aplicarTransparencia(color, a) {
  // Os temas usam cores em formato RGB ou hexadecimal.
  let r, g, b;
  const m = color.match(/\d+(\.\d+)?/g);
  if (color[0] === '#') {
    const h = color.slice(1);
    [r, g, b] = [0, 2, 4].map((i) => parseInt(h.substr(i, 2), 16));
  } else if (m) [r, g, b] = m;
  return `rgba(${r},${g},${b},${a})`;
}

function aplicarCoresDestaque() {
  coresNucleo = null;
  const a1 = converterRgb(estadoInterface.corDestaque),
    a2 = converterRgb(estadoInterface.corDestaqueSecundaria);
  root.setProperty('--accent', a1);
  root.setProperty('--accent2', a2);
  root.setProperty('--glow1', aplicarTransparencia(a1, 0.22));
  root.setProperty('--glow2', aplicarTransparencia(a2, 0.2));
  $('g1').setAttribute('stop-color', a1);
  $('g2').setAttribute('stop-color', a2);
}

// ── Núcleo reativo ao áudio do desktop ──
const audio = {
  cur: new Float32Array(64),
  target: new Float32Array(64),
  level: 0,
  targetLevel: 0
};
// As primeiras 64 bandas são do canal esquerdo e as seguintes, do direito.
if (window.wallpaperRegisterAudioListener) {
  window.wallpaperRegisterAudioListener((a) => {
    let power = 0;
    for (let i = 0; i < 64; i++) {
      const left = Number(a[i]) || 0,
        right = Number(a[i + 64]) || 0;
      const sample = Math.min(1, Math.max(0, (left + right) / 2));
      audio.target[i] = sample;
      power += sample * sample;
    }
    audio.targetLevel = Math.min(1, Math.sqrt(power / 64) * 3.2);
  });
}

// Geometria e cores só são relidas quando o tamanho ou o tema mudam.
const canvasNucleo = $('nucleo-jarvis');
const contextoNucleo = canvasNucleo.getContext('2d');
let dimensoesNucleo = null;
let coresNucleo = null;
const direcoesBarras = Array.from({ length: 56 }, (_, indice) => {
  const angulo = (indice / 56) * Math.PI * 2 - Math.PI / 2;
  return { x: Math.cos(angulo), y: Math.sin(angulo) };
});
if (typeof ResizeObserver === 'function') {
  new ResizeObserver(() => {
    dimensoesNucleo = null;
  }).observe(canvasNucleo);
}
addEventListener('resize', () => {
  dimensoesNucleo = null;
});

function desenharNucleoJarvis() {
  const cv = canvasNucleo;
  const dpr = devicePixelRatio || 1;
  if (!dimensoesNucleo) {
    const largura = cv.clientWidth;
    const altura = cv.clientHeight;
    if (!largura || !altura) return;
    dimensoesNucleo = { largura, altura };
  }
  const { largura: w, altura: h } = dimensoesNucleo;
  const larguraPixels = Math.round(w * dpr);
  const alturaPixels = Math.round(h * dpr);
  if (cv.width !== larguraPixels || cv.height !== alturaPixels) {
    cv.width = larguraPixels;
    cv.height = alturaPixels;
  }
  const ctx = contextoNucleo;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, w, h);
  let bass = 0,
    mids = 0,
    highs = 0;
  for (let i = 0; i < audio.cur.length; i++) {
    const target = audio.target[i];
    audio.cur[i] += (target - audio.cur[i]) * (target > audio.cur[i] ? 0.4 : 0.16);
    if (i < 8) bass += audio.cur[i];
    else if (i < 28) mids += audio.cur[i];
    else highs += audio.cur[i];
  }
  bass /= 8;
  mids /= 20;
  highs /= 36;
  audio.level += (audio.targetLevel - audio.level) * (audio.targetLevel > audio.level ? 0.3 : 0.12);
  const now = performance.now() / 1000;
  const cx = w / 2,
    cy = h / 2,
    base = Math.min(w, h) * 0.27;
  const response = Math.min(1, Math.max(audio.level * 0.95, bass * 3, mids * 2.2, highs * 1.8));
  const beat = Math.pow(response, 0.78);
  const pulse = 0.5 + 0.5 * Math.sin(now * 2.6);
  if (!coresNucleo) {
    coresNucleo = { destaque: css('--accent'), secundario: css('--accent2'), texto: css('--text') };
  }
  const accent = coresNucleo.destaque;
  const accent2 = coresNucleo.secundario;

  // Anéis finos dão movimento de repouso sem mudar a perspectiva do núcleo.
  ctx.globalAlpha = 0.12 + pulse * 0.05 + beat * 0.14;
  ctx.strokeStyle = accent2;
  ctx.lineWidth = Math.max(1, base * 0.012);
  ctx.beginPath();
  ctx.arc(cx, cy, base * (1.62 + beat * 0.025), 0, Math.PI * 2);
  ctx.stroke();
  ctx.globalAlpha = 0.3 + beat * 0.28;
  ctx.strokeStyle = accent;
  ctx.lineWidth = Math.max(1, base * 0.012);
  ctx.setLineDash([base * 0.075, base * 0.055]);
  ctx.lineDashOffset = -now * base * (0.48 + beat * 0.38);
  ctx.beginPath();
  ctx.arc(cx, cy, base * (1.72 + beat * 0.035), now * 0.12, now * 0.12 + Math.PI * 1.55);
  ctx.stroke();
  ctx.setLineDash([]);

  // Barras radiais usam as bandas de áudio, com uma base discreta em repouso.
  const barCount = 56;
  const portrait = LAYOUT_VERTICAL;
  const bandGain = portrait ? 4.2 : 2.8;
  const barResponse = portrait ? 0.48 : 0.38;
  const innerRadius = base * (0.98 + beat * 0.018);
  for (let i = 0; i < barCount; i++) {
    const band = Math.min(63, Math.floor((i * 64) / barCount));
    const level = Math.min(1, audio.cur[band] * bandGain + beat * 0.08);
    const idle = 0.022 + 0.022 * (0.5 + 0.5 * Math.sin(now * 2.2 + i * 0.19));
    const length = base * (0.045 + idle + level * barResponse);
    const direcao = direcoesBarras[i];
    const inner = innerRadius,
      outer = inner + length;
    ctx.globalAlpha = 0.36 + level * 0.58;
    ctx.strokeStyle = i % 7 === 0 ? accent2 : accent;
    ctx.lineWidth = Math.max(1.2, base * (0.023 + level * 0.006));
    ctx.lineCap = 'round';
    ctx.beginPath();
    ctx.moveTo(cx + direcao.x * inner, cy + direcao.y * inner);
    ctx.lineTo(cx + direcao.x * outer, cy + direcao.y * outer);
    ctx.stroke();
  }

  // O centro luminoso permanece fixo; arcos e brilho acompanham a energia do som.
  const ringRadius = base * (0.72 + beat * 0.035);
  ctx.globalAlpha = 0.34 + beat * 0.34;
  ctx.strokeStyle = accent2;
  ctx.lineWidth = Math.max(1.2, base * 0.018);
  ctx.beginPath();
  ctx.arc(cx, cy, ringRadius, now * 0.28, now * 0.28 + Math.PI * (1.05 + beat * 0.28));
  ctx.stroke();
  ctx.globalAlpha = 0.26 + beat * 0.3;
  ctx.strokeStyle = accent;
  ctx.beginPath();
  ctx.arc(cx, cy, ringRadius * 0.88, -now * 0.2 + Math.PI, -now * 0.2 + Math.PI * 1.72);
  ctx.stroke();
  const coreRadius = base * (0.32 + pulse * 0.012 + beat * 0.045);
  const glowRadius = coreRadius * (2.6 + beat * 0.55);
  const glow = ctx.createRadialGradient(cx, cy, coreRadius * 0.12, cx, cy, glowRadius);
  glow.addColorStop(0, accent);
  glow.addColorStop(0.42, accent2);
  glow.addColorStop(1, 'transparent');
  ctx.globalAlpha = 0.38 + beat * 0.34;
  ctx.fillStyle = glow;
  ctx.beginPath();
  ctx.arc(cx, cy, glowRadius, 0, Math.PI * 2);
  ctx.fill();
  const core = ctx.createRadialGradient(
    cx - coreRadius * 0.28,
    cy - coreRadius * 0.3,
    coreRadius * 0.04,
    cx,
    cy,
    coreRadius
  );
  core.addColorStop(0, coresNucleo.texto);
  core.addColorStop(0.32, accent);
  core.addColorStop(0.76, accent2);
  core.addColorStop(1, accent);
  ctx.globalAlpha = 0.92 + beat * 0.08;
  ctx.fillStyle = core;
  ctx.beginPath();
  ctx.arc(cx, cy, coreRadius, 0, Math.PI * 2);
  ctx.fill();
  ctx.globalAlpha = 0.9;
  ctx.fillStyle = coresNucleo.texto;
  ctx.beginPath();
  ctx.arc(cx, cy, coreRadius * 0.12, 0, Math.PI * 2);
  ctx.fill();
  ctx.globalAlpha = 1;
  ctx.lineCap = 'butt';
}
let ultimoQuadroMidia = -Infinity;

function animarQuadro(timestamp) {
  if (estadoInterface.exibirNucleo) desenharNucleoJarvis();
  atualizarRelogioAnalogico();
  if (timestamp - ultimoQuadroMidia >= 250 && !$('card-midia').classList.contains('oculto')) {
    atualizarProgressoMidia();
    ultimoQuadroMidia = timestamp;
  }
  requestAnimationFrame(animarQuadro);
}
