import assert from 'node:assert/strict';
import {test} from 'node:test';
import {createRequire} from 'node:module';
import {build} from 'esbuild';
const require = createRequire(import.meta.url);
await build({entryPoints:['src/index.ts'],format:'cjs',bundle:true,platform:'neutral',outfile:'dist/test.cjs'});
const {normalizeResults, startImageSearch, pollImageSearch, fetchImageBytes} = require('../dist/test.cjs');
const id = '12345678-1234-4234-8234-123456789012';
const segment = (source_key, external_id, extra={}) => ({source_key,external_id,metadata:{title:{primary:'示例作品'}},...extra});
test('preserves result language from the segment or display metadata across deduplication', () => {
  const {items} = normalizeResults({results: [
    {score: 90, path_segments: [segment('nhentai', '1')]},
    {score: 80, path_segments: [segment('nhentai', '1', {language: 'ja'})]},
    {score: 70, path_segments: [segment('ehentai', '2', {metadata: {facts: {language: 'Chinese'}}})]},
    {score: 60, path_segments: [segment('jmcomic', '3', {language: 'unknown'})]},
  ]});
  assert.deepEqual(items.map(item => [item.score, item.language]), [[90, 'ja'], [70, 'Chinese'], [60, '']]);
});
test('maps supported sources, deduplicates galleries, and sorts globally', () => {
  const result = normalizeResults({results:[
    {score:20,path_segments:[segment('nhentai','123')]},
    {score:80,path_segments:[segment('nhentai','123'),segment('jmcomic','456')]},
    {score:65,path_segments:[segment('ehentai','789',{source_url:'https://e-hentai.org/g/789/abc123/'})]},
    {score:30,path_segments:[segment('pixiv_art','234',{source_url:'https://www.pixiv.net/artworks/234'})]},
  ]});
  assert.equal(result.items.length,4);
  assert.deepEqual(result.items.map(x=>x.score),[80,80,65,30]);
  assert.equal(result.items.find(x=>x.id==='ehentai:789').readingTarget.comicId,'789/abc123');
  assert.equal(result.items.find(x=>x.id==='pixiv_art:234').readingTarget,null);
});
test('does not invent EH tokens, drops unsafe links, preserves partial results', () => {
  const result=normalizeResults({partial:true,results:[{score:40,path_segments:[segment('ehentai','789',{source_url:'javascript:alert(1)',thumbnail_url:'file:///tmp/x'})]}]});
  assert.equal(result.partial,true);
  assert.equal(result.items[0].readingTarget,null);
  assert.equal(result.items[0].sourceUrl,'');
  assert.equal(result.items[0].thumbnailUrl,'');
  assert.deepEqual(normalizeResults({results:[]}).items,[]);
});
test('uploads multipart with options, reads task and result JSON without cookies', async () => {
  const original=globalThis.fetch;
  const calls=[];
  globalThis.fetch=async(url,init)=>{
    calls.push({url,init});
    if (init.method==='POST') {
      assert.ok(init.body instanceof FormData);
      assert.equal(init.body.get('factor'),'1.4');
      assert.equal(init.body.get('image_processing_enabled'),'false');
      assert.equal(init.body.get('file').size,3);
      return Response.json({state:'uploading'},{status:202});
    }
    if(url.includes('/api/results/')) return Response.json({results:[]});
    return Response.json({state:'completed',result_id:'example'});
  };
  try {
    assert.equal((await startImageSearch({jobId:id,image:{name:'a.png',mimeType:'image/png',base64:'AQID'},options:{strict:true,resize:false}})).state,'uploading');
    assert.deepEqual((await pollImageSearch({jobId:id})).items,[]);
    assert.equal(calls.length,3);
    for(const {init} of calls) assert.equal(init.headers.Cookie,undefined);
  } finally { globalThis.fetch=original; }
});
test('missing tasks and rate limits are explicit; no automatic retry', async () => {
  const original=globalThis.fetch; let count=0;
  globalThis.fetch=async()=>{count++;return Response.json({detail:'今日次数已用完'},{status:429});};
  try {
    await assert.rejects(()=>pollImageSearch({jobId:id}),/今日次数/);
    assert.equal(count,1);
    globalThis.fetch=async()=>Response.json({detail:'不存在'},{status:404});
    assert.equal((await pollImageSearch({jobId:id})).state,'not_found');
    globalThis.fetch=async()=>new Response('<html>verification</html>',{status:403});
    await assert.rejects(()=>pollImageSearch({jobId:id}),/非 JSON/);
  } finally { globalThis.fetch=original; }
});

test('thumbnail loading uses runtime fetch and rejects unsafe URLs', async () => {
  const original=globalThis.fetch;
  globalThis.fetch=async(url)=>{ assert.equal(url,'https://example.org/cover.jpg'); return new Response(new Uint8Array([1,2,3])); };
  try {
    assert.deepEqual([...new Uint8Array(await fetchImageBytes({url:'https://example.org/cover.jpg'}))],[1,2,3]);
    await assert.rejects(()=>fetchImageBytes({url:'file:///private/image.jpg'}),/无效/);
  } finally { globalThis.fetch=original; }
});

test('chapter-only JM links keep website fallback instead of opening an album', () => {
  const result=normalizeResults({results:[{score:70,path_segments:[segment('jmcomic','123',{source_url:'https://18comic.vip/photo/123/'})]}]});
  assert.equal(result.items[0].readingTarget,null);
});

test('definitive upload rejection returns failed status without a follow-up request', async () => {
  const original=globalThis.fetch; let calls=0;
  globalThis.fetch=async()=>{calls++;return Response.json({detail:'限流'},{status:429});};
  try {
    const status=await startImageSearch({jobId:id,image:{mimeType:'image/png',base64:'AQID'}});
    assert.deepEqual(status,{state:'failed',message:'限流'});
    assert.equal(calls,1);
  } finally { globalThis.fetch=original; }
});
