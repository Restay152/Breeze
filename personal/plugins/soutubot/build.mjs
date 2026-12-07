import {build} from 'esbuild';
import {mkdir, copyFile} from 'node:fs/promises';
await build({
  entryPoints: ['src/index.ts'], bundle: true, format: 'cjs', platform: 'neutral',
  target: 'es2022', outfile: 'dist/soutubot.bundle.cjs',
  footer: {js: 'module.exports = module.exports.default;'},
});
await mkdir('../../../asset/plugins', {recursive: true});
await copyFile('dist/soutubot.bundle.cjs', '../../../asset/plugins/soutubot.bundle.cjs');
