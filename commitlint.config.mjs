/** Define o padrão de mensagens de commit adotado pelo projeto. */
export default {
  extends: ['@commitlint/config-conventional'],
  rules: {
    // Limita os tipos aos usados no fluxo de trabalho deste repositório.
    'type-enum': [2, 'always', [
      'feat', 'fix', 'docs', 'style', 'refactor', 'perf',
      'test', 'build', 'ci', 'chore', 'revert'
    ]],
    // Mantém o assunto em minúsculas e exige os campos essenciais do cabeçalho.
    'subject-case': [2, 'never', ['start-case', 'pascal-case', 'upper-case']],
    'subject-empty': [2, 'never'],
    'type-empty': [2, 'never'],
    'header-max-length': [2, 'always', 100]
  }
};
