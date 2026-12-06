/* My Jarvis Wallpaper — contrato local e renderização de métricas. Depende de apresentacao.js. */
// ── Indicadores circulares ──
const R = 52,
  C = 2 * Math.PI * R,
  FPS_RING_REFERENCE = 120;
const aneis = {};
for (const k of ['cpu', 'ram', 'gpu', 'fps']) {
  const el = $('anel-' + k);
  el.innerHTML = `<svg viewBox="0 0 120 120"><circle class="trilha" cx="60" cy="60" r="${R}" fill="none" stroke-width="9"/>
    <circle class="barra" cx="60" cy="60" r="${R}" fill="none" stroke-width="9" stroke-dasharray="${C}" stroke-dashoffset="${C}"/></svg>
    <div class="valor">–</div>`;
  const numero = document.createTextNode('–');
  const unidade = document.createElement('span');
  const leitura = document.createElement('b');
  leitura.style.fontWeight = 'inherit';
  leitura.append(numero, unidade);
  el.querySelector('.valor').replaceChildren(leitura);
  aneis[k] = {
    numero,
    unidade,
    bar: el.querySelector('.barra')
  };
}
function atualizarTexto(elemento, texto) {
  const valor = String(texto);
  if (elemento.textContent !== valor) elemento.textContent = valor;
}
function atualizarAnel(k, pct, readout = null, unit = '%') {
  const anel = aneis[k];
  const disponivel = pct !== null && pct !== undefined && !isNaN(pct);
  const percentual = disponivel ? Math.max(0, Math.min(100, pct)) : 0;
  const deslocamento = String(C * (1 - percentual / 100));
  if (anel.bar.style.strokeDashoffset !== deslocamento) {
    anel.bar.style.strokeDashoffset = deslocamento;
  }
  const numero = disponivel ? String(readout ?? Math.round(percentual)) : '–';
  if (anel.numero.nodeValue !== numero) anel.numero.nodeValue = numero;
  atualizarTexto(anel.unidade, disponivel ? unit : '');
}

// ── Gráfico de rede ──
const historicoRede = {
  down: Array(60).fill(0),
  up: Array(60).fill(0)
};
function desenharGraficoRede() {
  const cv = $('grafico-rede'),
    dpr = devicePixelRatio || 1;
  const w = cv.clientWidth,
    h = cv.clientHeight;
  if (!w || !h) return;
  const largura = Math.round(w * dpr);
  const altura = Math.round(h * dpr);
  if (cv.width !== largura || cv.height !== altura) {
    cv.width = largura;
    cv.height = altura;
  }
  const ctx = cv.getContext('2d');
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, w, h);
  const max = Math.max(1024, ...historicoRede.down, ...historicoRede.up);
  const line = (arr, color) => {
    ctx.beginPath();
    arr.forEach((v, i) => {
      const x = (i / (arr.length - 1)) * w,
        y = h - (v / max) * (h - 4) - 2;
      i ? ctx.lineTo(x, y) : ctx.moveTo(x, y);
    });
    ctx.strokeStyle = color;
    ctx.lineWidth = 2;
    ctx.lineJoin = 'round';
    ctx.stroke();
    ctx.lineTo(w, h);
    ctx.lineTo(0, h);
    ctx.closePath();
    ctx.globalAlpha = 0.12;
    ctx.fillStyle = color;
    ctx.fill();
    ctx.globalAlpha = 1;
  };
  line(historicoRede.up, css('--accent2'));
  line(historicoRede.down, css('--accent'));
}

// ── Renderização das métricas ──
let ultimaAmostra = null;
function atualizarConexao(on) {
  document.body.classList.toggle('desconectado', !on);
}
function atualizarModeloHardware(id, value) {
  const model = $(id);
  if (model.title === value) return;
  model.textContent = value || '–';
  model.title = value;
}
function renderizarMetricas(d) {
  ultimaAmostra = d;
  atualizarAnel('cpu', d.cpu);
  atualizarModeloHardware('cpu-modelo', d.cpuName || '');
  atualizarTexto(
    $('cpu-threads'),
    d.cores > 0 ? `${d.cores} ${t(d.cores === 1 ? 'thread' : 'threads')}` : t('unavailable')
  );
  const cpuTemperature = $('cpu-temperatura');
  cpuTemperature.classList.toggle('indisponivel', !Number.isFinite(d.cpuTemperature));
  atualizarTexto(
    cpuTemperature,
    Number.isFinite(d.cpuTemperature) ? `${Math.round(d.cpuTemperature)} °C` : '–'
  );
  cpuTemperature.title = `Temperatura da CPU${d.cpuTemperatureSource ? ` · ${d.cpuTemperatureSource}` : ''}`;
  const ramCapacity = d.ramInstalled || d.ramTot;
  const ramCapacityLabel =
    ramCapacity > 0 ? bytes(ramCapacity, ramCapacity % 1024 ** 3 === 0 ? 0 : 1) : '';
  const ramName = [ramCapacityLabel, d.ramType].filter(Boolean).join(' ');
  atualizarModeloHardware('ram-modelo', ramName);
  const ramKnown = d.ramTot > 0 && Number.isFinite(d.ramUsed);
  atualizarAnel('ram', ramKnown ? (d.ramUsed / d.ramTot) * 100 : null);
  atualizarTexto($('ram-detalhes'), ramKnown ? `${bytes(d.ramUsed)} / ${bytes(d.ramTot, 0)}` : '–');
  atualizarAnel('gpu', d.gpu);
  atualizarModeloHardware('gpu-modelo', d.gpuName || '');
  atualizarTexto(
    $('gpu-vram'),
    Number.isFinite(d.gpuMemoryUsed)
      ? `${bytes(d.gpuMemoryUsed)}${Number.isFinite(d.gpuMemoryTotal) ? ` / ${bytes(d.gpuMemoryTotal, 0)}` : ''}`
      : t('unavailable')
  );
  atualizarTexto(
    $('gpu-temperatura'),
    Number.isFinite(d.gpuTemperature) ? `${Math.round(d.gpuTemperature)} °C` : t('unavailable')
  );
  atualizarTexto($('sistema-operacional'), d.os || '–');
  renderizarMonitores(d.displays);
  atualizarAnel(
    'fps',
    Number.isFinite(d.fps) ? (d.fps / FPS_RING_REFERENCE) * 100 : null,
    Number.isFinite(d.fps) ? Math.round(d.fps) : null,
    ''
  );
  $('bloco-fps').title = Number.isFinite(d.fps)
    ? `${Math.round(d.fps)} FPS em ${d.foregroundProcessName || 'aplicativo em foco'}${d.fpsSource ? ` · ${d.fpsSource}` : ''}.`
    : 'O RTSS precisa detectar e medir o aplicativo em foco.';
  atualizarTexto($('fps-processo'), d.foregroundProcessName || 'Aguardando RTSS');
  renderizarDiscos();
  atualizarTexto($('download'), rate(d.down || 0));
  atualizarTexto($('upload'), rate(d.up || 0));
  historicoRede.down.push(d.down || 0);
  historicoRede.down.shift();
  historicoRede.up.push(d.up || 0);
  historicoRede.up.shift();
  desenharGraficoRede();
  renderizarProcessos();
  atualizarCardSistema();
  atualizarCardDesempenho();
}
let assinaturaMonitores = '';
function renderizarMonitores(displays) {
  const assinatura = JSON.stringify([
    displays,
    estadoInterface.exibirResolucao,
    estadoInterface.exibirFrequencia
  ]);
  if (assinatura === assinaturaMonitores) return;
  const target = $('monitores');
  target.textContent = '';
  (Array.isArray(displays) ? displays : []).forEach((display, index) => {
    const hasResolution =
      estadoInterface.exibirResolucao &&
      Number.isFinite(display.width) &&
      Number.isFinite(display.height);
    const hasRefresh =
      estadoInterface.exibirFrequencia && Number.isFinite(display.hz) && display.hz > 1;
    if (!hasResolution && !hasRefresh) return;
    const line = document.createElement('div');
    line.className = 'monitor-linha';
    const mark = document.createElement('span');
    mark.className = `monitor-indicador${display.primary ? '' : ' secundario'}`;
    mark.setAttribute('aria-hidden', 'true');
    const info = document.createElement('span');
    info.className = 'monitor-informacoes';
    const name = document.createElement('b');
    name.textContent = display.primary ? 'Principal' : `Tela ${index + 1}`;
    info.appendChild(name);
    if (hasResolution) {
      const resolution = document.createElement('span');
      resolution.textContent = `${display.width} × ${display.height}`;
      info.appendChild(resolution);
    }
    const lineParts = [mark, info];
    if (hasRefresh) {
      const refresh = document.createElement('strong');
      refresh.className = 'monitor-frequencia';
      refresh.textContent = `${display.hz} Hz`;
      lineParts.push(refresh);
    }
    lineParts.forEach((part) => line.appendChild(part));
    target.appendChild(line);
  });
  $('linha-monitores').classList.toggle('indisponivel', target.childElementCount === 0);
  assinaturaMonitores = assinatura;
}
function criarElemento(tag, className, text) {
  const element = document.createElement(tag);
  if (className) element.className = className;
  if (text !== undefined) element.textContent = text;
  return element;
}
function criarBarraUso(percent, warning = false) {
  const meter = criarElemento('div', 'barra-uso');
  const fill = criarElemento('i', warning ? 'alerta' : '');
  fill.style.width = Math.max(0, Math.min(100, percent)) + '%';
  meter.append(fill);
  return meter;
}

// Referências limitadas aos discos presentes e às quatro linhas de cada lista.
const elementosDiscos = new Map();
const linhasProcessos = new Map();
function renderizarDiscos() {
  if (!ultimaAmostra) return;
  const presentes = new Set();
  for (const disco of ultimaAmostra.disks) {
    presentes.add(disco.n);
    let elementos = elementosDiscos.get(disco.n);
    if (!elementos) {
      const card = criarElemento('div', 'disco');
      const resumo = criarElemento('div', 'disco-resumo');
      const nome = criarElemento('b', '', disco.n);
      const livre = criarElemento('span');
      const barra = criarBarraUso(0);
      const transferencias = criarElemento('div', 'disco-transferencias');
      const leitura = criarElemento('span', 'r');
      const gravacao = criarElemento('span', 'w');
      resumo.append(nome, livre);
      transferencias.append(leitura, gravacao);
      card.append(resumo, barra, transferencias);
      elementos = {
        card,
        livre,
        barra: barra.firstElementChild,
        transferencias,
        leitura,
        gravacao
      };
      elementosDiscos.set(disco.n, elementos);
    }
    atualizarTexto(elementos.livre, bytes(disco.f, 0) + ' ' + t('free'));
    const usado = ((disco.t - disco.f) / disco.t) * 100;
    const largura = Math.max(0, Math.min(100, usado)) + '%';
    if (elementos.barra.style.width !== largura) elementos.barra.style.width = largura;
    elementos.barra.classList.toggle('alerta', usado > 90);
    elementos.transferencias.classList.toggle('oculto', !estadoInterface.exibirTransferenciasDisco);
    atualizarTexto(elementos.leitura, t('read') + ' ' + rate(disco.r));
    atualizarTexto(elementos.gravacao, t('write') + ' ' + rate(disco.w));
  }
  for (const [nome, elementos] of elementosDiscos) {
    if (!presentes.has(nome)) {
      elementos.card.remove();
      elementosDiscos.delete(nome);
    }
  }
  const destino = $('discos');
  ultimaAmostra.disks.forEach((disco, indice) => {
    const card = elementosDiscos.get(disco.n).card;
    if (destino.children[indice] !== card)
      destino.insertBefore(card, destino.children[indice] || null);
  });
}
function renderizarProcessos() {
  if (!ultimaAmostra) return;
  function renderizarLista(id, entradas, denominador) {
    const destino = $(id);
    let linhas = linhasProcessos.get(id);
    if (!linhas) {
      linhas = [];
      linhasProcessos.set(id, linhas);
    }
    const maximo = Math.max(0, ...entradas.map((entrada) => entrada.v));
    entradas.forEach((entrada, indice) => {
      let linha = linhas[indice];
      if (!linha) {
        const elemento = criarElemento('li', 'processo');
        const resumo = criarElemento('div', 'processo-resumo');
        const nome = criarElemento('b');
        const percentual = criarElemento('span');
        const barra = criarBarraUso(0);
        resumo.append(nome, percentual);
        elemento.append(resumo, barra);
        linha = {
          elemento,
          nome,
          percentual,
          barra: barra.firstElementChild
        };
        linhas.push(linha);
        destino.append(elemento);
      }
      atualizarTexto(linha.nome, entrada.n);
      if (linha.nome.title !== entrada.n) linha.nome.title = entrada.n;
      const percentual = denominador > 0 ? (entrada.v / denominador) * 100 : null;
      atualizarTexto(linha.percentual, percentual === null ? '–' : percentual.toFixed(1) + '%');
      const largura = (maximo ? (entrada.v / maximo) * 100 : 0) + '%';
      if (linha.barra.style.width !== largura) linha.barra.style.width = largura;
    });
    while (linhas.length > entradas.length) linhas.pop().elemento.remove();
  }
  renderizarLista('processos-cpu', ultimaAmostra.topCpu, 100);
  renderizarLista('processos-ram', ultimaAmostra.topRam, ultimaAmostra.ramTot);
}

/**
 * Fronteira de entrada do helper e da demonstração.
 * Preserva ausência como null, limita processos e cria objetos próprios para a UI.
 * A renderização usa textContent para os textos recebidos.
 */

function normalizarMetricas(data) {
  if (!data || !Number.isFinite(data.ts)) throw new Error('Amostra do helper inválida');
  const number = (value) => (Number.isFinite(value) && value >= 0 ? value : null);
  const text = (value) => (typeof value === 'string' ? value : '');
  const array = (value) =>
    Array.isArray(value) ? value.filter((item) => item && typeof item === 'object') : [];
  const top = (value) =>
    array(value)
      .filter((item) => text(item.n) && number(item.v) !== null)
      .slice(0, 4)
      .map(({ n, v }) => ({
        n,
        v
      }));
  const disks = array(data.disks)
    .filter((item) => text(item.n) && number(item.t) > 0 && number(item.f) !== null)
    .map(({ n, t, f, r, w }) => ({
      n,
      t,
      f: Math.min(t, f),
      r: number(r) ?? 0,
      w: number(w) ?? 0
    }));
  const displays = array(data.displays).map((item) => ({
    n: text(item.n),
    primary: item.primary === true,
    width: number(item.width),
    height: number(item.height),
    hz: number(item.hz)
  }));
  return {
    ...Object.fromEntries(
      [
        'ts',
        'cpu',
        'gpu',
        'cores',
        'ramTot',
        'ramUsed',
        'ramInstalled',
        'gpuMemoryUsed',
        'gpuMemoryTotal',
        'fps',
        'down',
        'up'
      ].map((key) => [key, number(data[key])])
    ),
    ...Object.fromEntries(
      ['cpuName', 'gpuName', 'ramType', 'os', 'foregroundProcessName'].map((key) => [key, text(data[key])])
    ),
    cpuTemperature: Number.isFinite(data.cpuTemperature) ? data.cpuTemperature : null,
    cpuTemperatureSource: ['Jarvis', 'MSI Afterburner'].includes(data.cpuTemperatureSource)
      ? data.cpuTemperatureSource
      : null,
    fpsSource: data.fpsSource === 'RTSS' ? 'RTSS' : null,
    gpuTemperature: Number.isFinite(data.gpuTemperature) ? data.gpuTemperature : null,
    disks,
    displays,
    topCpu: top(data.topCpu),
    topRam: top(data.topRam)
  };
}

// ── Cliente do helper local ──
// O instalador escreve a chave ao lado do HTML. O cliente guarda o valor neste escopo.
const URL_HELPER = 'http://127.0.0.1:47811/stats';
const chaveHelper =
  typeof window.myJarvisWallpaperPairingKey === 'string' &&
  /^[a-f0-9]{64}$/.test(window.myJarvisWallpaperPairingKey)
    ? window.myJarvisWallpaperPairingKey
    : '';
delete window.myJarvisWallpaperPairingKey;
let consultarMonitoresNaInicializacao = true;
let consultaMetricasAtiva = false,
  ultimaConsultaValida = performance.now();
async function carregarMetricas() {
  if (DEMO) {
    renderizarMetricas(normalizarMetricas(metricasDemonstracao()));
    atualizarConexao(true);
    return;
  }
  if (!chaveHelper) {
    atualizarConexao(false);
    return;
  }
  if (consultaMetricasAtiva) return; // Evita sobrepor consultas quando uma resposta demora.
  consultaMetricasAtiva = true;
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), 5000);
  try {
    const url = consultarMonitoresNaInicializacao ? URL_HELPER + '?monitores=1' : URL_HELPER;
    const r = await fetch(url, {
      cache: 'no-store',
      signal: ctrl.signal,
      redirect: 'error',
      credentials: 'omit',
      headers: {
        'X-Wallpaper-Key': chaveHelper
      }
    });
    if (!r.ok) throw new Error('Metrics unavailable');
    const snapshot = normalizarMetricas(await r.json());
    if (Math.abs(Date.now() - snapshot.ts) > 12000) throw new Error('Metrics are stale');
    renderizarMetricas(snapshot);
    consultarMonitoresNaInicializacao = false;
    ultimaConsultaValida = performance.now();
    atualizarConexao(true);
  } catch {
    // Uma falha isolada não basta para mostrar o aviso de desconexão.
    if (performance.now() - ultimaConsultaValida > 10000) atualizarConexao(false);
  } finally {
    clearTimeout(timer);
    consultaMetricasAtiva = false;
  }
}
