import js from '@eslint/js';
import globals from 'globals';
import security from 'eslint-plugin-security';

// Regras recomendadas compartilhadas; o subconjunto de segurança segue o template Avodah.
const rules = {
  ...js.configs.recommended.rules,
  eqeqeq: ['error', 'always'],
  'no-eval': 'error',
  'no-new-func': 'error',
  'no-implied-eval': 'error',
  'security/detect-eval-with-expression': 'error',
  'security/detect-non-literal-regexp': 'error',
  'security/detect-possible-timing-attacks': 'error'
};

export default [
  // Scripts clássicos são lintados juntos; a chave local é gerada durante a instalação.
  { ignores: ['node_modules/**', '.husky/_/**', 'graphify-out/**', 'wallpaper/assets/js/**', 'wallpaper/helper-key.js'] },
  {
    files: ['**/*.mjs'],
    languageOptions: { globals: globals.node },
    plugins: { security },
    rules
  },
  // O lint do wallpaper fornece o conteúdo concatenado neste arquivo virtual e escopo de navegador.
  {
    files: ['wallpaper/embedded-scripts.js'],
    languageOptions: { sourceType: 'script', globals: globals.browser },
    plugins: { security },
    rules
  }
];
