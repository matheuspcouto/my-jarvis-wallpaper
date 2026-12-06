import assert from 'node:assert/strict';
import { test } from 'node:test';
import { arquivosProibidos } from '../scripts/validar-privacidade.mjs';

test('bloqueia chaves e artefatos locais, mantendo fontes e exemplos', () => {
  const blocked = [
    'helper/pairing.key',
    'wallpaper/helper-key.js',
    'wallpaper/.jarvis-local-install.json',
    'helper/install-state.json',
    'tests/.env.local',
    'logs/helper.log',
    'graphify-out/graph.json',
    'downloads/RTSSSetup737.EXE'
  ];
  const allowed = ['LICENSE', 'wallpaper/preview.jpg', 'wallpaper/project.json', '.env.example'];
  assert.deepEqual(arquivosProibidos([...allowed, ...blocked, blocked[0]]), blocked);
});
