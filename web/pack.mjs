import {readFile, writeFile, mkdir} from 'node:fs/promises';
const at = path => new URL(path, import.meta.url);
const [page, source, compiled, json] = await Promise.all([
  readFile(at('template.html'),'utf8'),
  readFile(at('review.js'),'utf8'),
  readFile(at('../_build/js/release/build/inspector/inspector.js')),
  readFile(at('../examples/reply.jsonl'),'utf8')
]);
if (/<\/script/i.test(source)) throw Error('Unexpected script terminator.');
const sample = JSON.stringify(json.trim().split(/\r?\n/).map(line=>JSON.parse(line))).replaceAll('<', '\\u003c');
const html = page.replace('@SAMPLE@', () => sample)
  .replace('@ENGINE@', () => compiled.toString('base64'))
  .replace('@REVIEW@', () => source);
await mkdir(at('../_build/offline/'),{recursive:true});
await writeFile(at('../_build/offline/Playout-Gap.html'),html);
console.log('Built _build/offline/Playout-Gap.html');
