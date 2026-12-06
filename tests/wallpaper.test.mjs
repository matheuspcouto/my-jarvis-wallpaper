import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { createContext, runInContext } from 'node:vm';

const source = (name) =>
  readFileSync(new URL(`../wallpaper/assets/js/${name}.js`, import.meta.url), 'utf8');

function evaluateSection(name, start, end, context) {
  const code = source(name);
  const first = code.indexOf(start);
  const last = code.indexOf(end, first);
  assert.ok(first >= 0 && last > first, `Seção do wallpaper ausente: ${name}`);
  runInContext(code.slice(first, last), context, { filename: `${name}.js` });
}

test('oculta o card sem anéis e organiza de um a quatro indicadores', () => {
  const elements = new Map();
  const get = (id) => {
    if (elements.has(id)) return elements.get(id);
    const classes = new Set();
    const styles = new Map();
    const element = {
      classList: {
        contains: (name) => classes.has(name),
        toggle(name, force) {
          if (force) classes.add(name);
          else classes.delete(name);
        }
      },
      style: { setProperty: (name, value) => styles.set(name, value) },
      styles
    };
    elements.set(id, element);
    return element;
  };
  const estadoInterface = {};
  const context = createContext({ $: get, estadoInterface });
  evaluateSection('inicializacao', 'const estaVisivel', 'function atualizarCardSistema', context);
  const refresh = runInContext('atualizarCardDesempenho', context);
  const groups = ['CPU', 'RAM', 'GPU', 'FPS'];
  for (let count = 4; count >= 0; count--) {
    groups.forEach((group, index) => { estadoInterface[`exibir${group}`] = index < count; });
    refresh();
    const active = groups.filter((group) => !get(`bloco-${group.toLowerCase()}`).classList.contains('oculto'));
    assert.deepEqual(active, groups.slice(0, count));
    assert.equal(get('card-desempenho').classList.contains('oculto'), count === 0);
    assert.equal(get('aneis-desempenho').styles.get('--colunas-aneis'), String(count === 4 ? 2 : Math.max(1, count)));
    assert.equal(get('aneis-desempenho').styles.get('--linhas-aneis'), count === 4 ? '2' : '1');
  }
  for (const group of ['CPU', 'RAM', 'GPU']) {
    estadoInterface[`exibir${group}`] = true;
    get(`${group.toLowerCase()}-uso`).classList.toggle('oculto', true);
  }
  refresh();
  assert.equal(get('card-desempenho').classList.contains('oculto'), true);
});

test('preserva métricas indisponíveis e não confunde ausência com zero', () => {
  const context = createContext({});
  evaluateSection('metricas', 'function normalizarMetricas', '// ── Cliente do helper local', context);
  const normalize = runInContext('normalizarMetricas', context);
  const data = normalize({ ts: 1, cpu: 0, fps: undefined, ramUsed: null, gpu: -1, cpuTemperature: NaN });
  assert.equal(data.cpu, 0);
  assert.equal(data.fps, null);
  assert.equal(data.ramUsed, null);
  assert.equal(data.gpu, null);
  assert.equal(data.cpuTemperature, null);
  assert.equal(normalize({ ts: 1, ramUsed: 10 * 1024 ** 3 }).ramUsed, 10 * 1024 ** 3);
});
