import { execFileSync, spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath, pathToFileURL } from 'node:url';

const forbidden = [
  /(?:^|\/)(?:pairing\.key|helper-key\.js|install-state\.json|\.jarvis-local-install\.json)$/i,
  /(?:^|\/)\.env(?:\.(?!example$)[^/]+)?$/i,
  /(?:^|\/)(?:graphify-out|node_modules|dist|bin|obj)\//i,
  /\.(?:log|exe|dll|msi|zip|pfx|p12|pem|key|dmp)$/i
];

const git = (...args) =>
  execFileSync('git', args, { encoding: 'utf8', maxBuffer: 32 * 1024 * 1024 })
    .split('\0')
    .map((file) => file.replace(/^\n+/, ''))
    .filter(Boolean);

export function arquivosProibidos(files) {
  return [...new Set(files.filter((file) => forbidden.some((rule) => rule.test(file))))];
}

function checkSecrets(input, origin) {
  const cli = fileURLToPath(new URL('../node_modules/secretlint/bin/secretlint.js', import.meta.url));
  const config = JSON.stringify({ rules: [{ id: '@secretlint/secretlint-rule-preset-recommend' }] });
  if (Buffer.byteLength(input) > 4 * 1024 * 1024) throw new Error('Arquivo acima do limite do Secretlint.');
  // Impede que diretivas no conteúdo desativem regras do scanner.
  const content = input.replace(/\bsecretlint-(?:disable(?:-next-line|-line)?|enable)\b/g, 'scanner-suppression-ignored');
  const result = spawnSync(process.execPath, [
    cli, '--secretlintrcJSON', config, '--format', 'json', '--stdinFileName', 'repository.txt'
  ], { input: content, encoding: 'utf8', timeout: 30000, windowsHide: true });
  if (![0, 1].includes(result.status)) throw new Error('Secretlint não concluiu a validação.');
  const findings = JSON.parse(result.stdout).flatMap(({ messages }) => messages);
  for (const finding of findings) {
    // Exibe apenas origem, linha e regra; nunca o conteúdo sinalizado.
    console.error('%s:%d [%s]', JSON.stringify(origin), finding.line ?? 1, finding.ruleId);
  }
  if (result.status === 1 && !findings.length) throw new Error('Secretlint falhou sem diagnóstico seguro.');
  return findings.length;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const [mode, messageFile] = process.argv.slice(2);
  const staged = mode === '--staged';
  const files = mode === '--message' ? [] : staged
    ? git('diff', '--cached', '--name-only', '--diff-filter=ACMR', '-z') : git('ls-files', '-z');
  if (mode === '--historico') {
    files.push(...git('log', '--all', 'HEAD', '--format=', '--name-only', '--no-renames', '-z'));
  }

  const findings = arquivosProibidos(files);
  if (findings.length) {
    for (const file of findings) console.error('Arquivo privado ou gerado: %s', JSON.stringify(file));
    process.exitCode = 1;
  } else if (mode === '--message') {
    process.exitCode = checkSecrets(readFileSync(messageFile, 'utf8'), 'mensagem de commit') ? 1 : 0;
  } else if (staged) {
    const textFiles = files.filter((file) => /(?:^|\/)\.[^/.]+$|\.(?:ps1|vbs|cs|html|js|mjs|css|json|yaml|yml|toml|md|txt)$/i.test(file));
    for (const file of textFiles) {
      const input = execFileSync('git', ['show', `:${file}`], { encoding: 'utf8', maxBuffer: 4 * 1024 * 1024 });
      if (checkSecrets(input, file)) process.exitCode = 1;
    }
  } else {
    console.log('Política de arquivos aprovada.');
  }
}
