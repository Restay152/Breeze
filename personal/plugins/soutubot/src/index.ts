// 宿主接口 v1：图片只在内存中处理，不在插件中持久化。
export const PLUGIN_ID = '89d027a9-8331-45bc-915c-ec688ee06d46';
const BASE = 'https://soutubot.moe';
const NH = '416598d0-84d0-4de9-8ec5-e74816e768f2';
const JM = 'bf99008d-010b-4f17-ac7c-61a9b57dc3d9';
const EH = 'dba2a6cf-c495-4416-accf-c29263ab4016';
type Obj = Record<string, any>;
const obj = (value: unknown): Obj => value && typeof value === 'object' && !Array.isArray(value) ? value as Obj : {};
const text = (value: unknown): string => typeof value === 'string' || typeof value === 'number' ? String(value).trim() : '';

function safeUrl(value: unknown): string {
  try { const u = new URL(text(value)); return u.protocol === 'https:' || u.protocol === 'http:' ? u.href : ''; }
  catch { return ''; }
}

function resultLanguage(segment: Obj, metadata: Obj): string {
  for (const value of [segment.language, obj(metadata.facts).language, metadata.language]) {
    if (typeof value !== 'string') continue;
    const language = value.trim().replace(/^language:/i, '');
    if (language && !/^(unknown|und|none|null|n\/a)$/i.test(language)) return language;
  }
  return '';
}

function readingTarget(segment: Obj): Obj | null {
  const key = text(segment.source_key).toLowerCase();
  const id = text(segment.external_id);
  const url = safeUrl(segment.source_url || obj(segment.links).source_url);
  if (key === 'nhentai' && /^\d+$/.test(id)) return {pluginId: NH, comicId: id, extern: {}};
  // 只接受作品 ID，章节链接回退网页。
  if (key === 'jmcomic' && /^\d+$/.test(id) && !/\/photo\//.test(url)) return {pluginId: JM, comicId: id, extern: {}};
  if (key === 'ehentai' || key === 'panda') {
    const match = url.match(/^https?:\/\/(?:e-hentai\.org|exhentai\.org)\/g\/(\d+)\/([a-zA-Z0-9]+)(?:\/|$)/);
    const gid = match?.[1] || (/^\d+$/.test(id) ? id : '');
    const token = match?.[2] || text(segment.gallery_token);
    if (gid && /^[a-zA-Z0-9]+$/.test(token)) {
      return {pluginId: EH, comicId: `${gid}/${token}`, extern: {ehUnavailable: url.includes('exhentai.org')}};
    }
  }
  return null;
}

export function normalizeResults(payload: unknown): Obj {
  const root = obj(payload);
  const grouped = new Map<string, Obj>();
  const names: Record<string, string> = {nhentai: 'NHentai', jmcomic: '禁漫', ehentai: 'E-Hentai', panda: 'Panda', pixiv_art: 'Pixiv'};
  for (const raw of Array.isArray(root.results) ? root.results : []) {
    const hit = obj(raw);
    for (const rawSegment of Array.isArray(hit.path_segments) ? hit.path_segments : []) {
      const segment = obj(rawSegment);
      const metadata = obj(segment.metadata);
      const key = text(segment.source_key);
      const id = text(segment.external_id);
      const sourceUrl = safeUrl(segment.source_url || obj(segment.links).source_url || segment.page_url);
      const target = readingTarget(segment);
      const score = Number(hit.score);
      if (!Number.isFinite(score)) continue;
      const identity = `${key}:${id || sourceUrl || text(hit.hit_id)}`;
      const item = {
        id: identity,
        title: text(obj(metadata.title).primary || metadata.title || obj(segment.pixiv_metadata).title) || `${names[key] || key || '未知来源'} #${id}`,
        sourceName: names[key] || text(obj(metadata.source).name) || key || '未知来源',
        language: resultLanguage(segment, metadata),
        score,
        thumbnailUrl: safeUrl(segment.thumbnail_url || obj(segment.links).thumbnail_url),
        sourceUrl,
        pageNo: segment.page_no == null ? null : text(segment.page_no),
        readingTarget: target,
      };
      const existing = grouped.get(identity);
      if (!existing || score > existing.score) {
        grouped.set(identity, {...item, language: item.language || existing?.language || ''});
      } else if (!existing.language && item.language) {
        existing.language = item.language;
      }
    }
  }
  return {
    items: [...grouped.values()].sort((a,b) => b.score - a.score),
    partial: root.partial === true || root.status === 'partial',
    warnings: (Array.isArray(root.warnings) ? root.warnings : []).filter((x: unknown) => typeof x === 'string'),
  };
}

class SearchHttpError extends Error {
  constructor(readonly status: number, message: string) { super(message); }
}

async function jsonRequest(path: string, init: RequestInit = {}, allowMissing = false): Promise<Obj> {
  let response: Response;
  try {
    response = await fetch(BASE + path, {...init, headers: {...init.headers, Accept: 'application/json'}, signal: AbortSignal.timeout(30000)});
  } catch { throw new Error('网络连接中断，请检查网络后重试；已有任务会先查询进度。'); }
  let data: Obj;
  try { data = obj(await response.json()); }
  catch {
    const message = response.status === 429 ? '搜图服务限流，请稍后手动重试。' : '搜图服务返回了非 JSON 页面，可能需要在浏览器验证，稍后再试。';
    if (response.status >= 400 && response.status < 500) throw new SearchHttpError(response.status, message);
    throw new Error(message);
  }
  if (response.status === 404 && allowMissing) return {state: 'not_found'};
  if (!response.ok) {
    if (response.status === 429) throw new SearchHttpError(response.status, text(data.detail) || '搜图服务限流，请稍后手动重试。');
    throw new SearchHttpError(response.status, text(data.detail) || `搜图服务请求失败（HTTP ${response.status}）。`);
  }
  return data;
}

function jobId(value: unknown): string {
  const id = text(value);
  if (!/^[0-9a-f]{8}-[0-9a-f-]{27}$/i.test(id)) throw new Error('无效的搜索任务编号。');
  return id;
}

async function convertStatus(status: Obj): Promise<Obj> {
  const state = text(status.state);
  if (!['queued','uploading','running','completed','failed','not_found'].includes(state)) throw new Error('搜图服务状态格式已变化。');
  if (state === 'completed') {
    let result = status.result;
    if (!result && status.result_id) result = await jsonRequest(`/api/results/${encodeURIComponent(text(status.result_id))}`);
    if (!result) throw new Error('任务已完成，但结果暂不可用，请重试。');
    return {state, ...normalizeResults(result)};
  }
  if (state === 'failed') return {state, message: text(obj(status.error).detail || obj(status.error).message || status.error) || '搜图失败，请稍后重试。'};
  return {state};
}

export async function startImageSearch(input: Obj = {}): Promise<Obj> {
  const id = jobId(input.jobId);
  const image = obj(input.image);
  const mimeType = text(image.mimeType);
  if (!['image/jpeg','image/png','image/webp'].includes(mimeType)) throw new Error('仅支持 JPEG、PNG、WebP 图片。');
  const encoded = text(image.base64);
  if (!encoded || encoded.length > 7_000_000) throw new Error('上传图片不能超过 5 MiB。');
  let binary: string;
  try { binary = atob(encoded); } catch { throw new Error('图片数据无效。'); }
  if (!binary.length || binary.length > 5 * 1024 * 1024) throw new Error('上传图片不能超过 5 MiB。');
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  const options = obj(input.options);
  const form = new FormData();
  form.append('file', new Blob([bytes], {type: mimeType}), text(image.name) || 'query.jpg');
  form.append('factor', options.strict === true ? '1.4' : '1.2');
  form.append('metadata_mode', 'display');
  form.append('top_k', '25');
  form.append('image_processing_enabled', options.resize === false ? 'false' : 'true');
  try {
    return await convertStatus(await jsonRequest(`/api/search/jobs/${id}`, {method:'POST', body:form}));
  } catch (error) {
    // 明确的请求拒绝不查询或重传；只有应答不确定时交给宿主查询原任务。
    if (error instanceof SearchHttpError && error.status >= 400 && error.status < 500) {
      return {state: 'failed', message: error.message};
    }
    throw error;
  }
}

export async function pollImageSearch(input: Obj = {}): Promise<Obj> {
  return convertStatus(await jsonRequest(`/api/search/jobs/${jobId(input.jobId)}`, {}, true));
}

export function getInfo(): Obj {
  return {
    uuid: PLUGIN_ID, name: '搜图 Bot', version: '0.2.0',
    iconUrl: 'https://soutubot.moe/static/favicon.ico', home: BASE,
    describe: '个人版以图搜图，搜索 NHentai、禁漫、E-Hentai 等来源。',
    function: [{id:'image-search', title:'以图搜图', action:{type:'openImageSearch', payload:{source:PLUGIN_ID}}}],
  };
}

export async function fetchImageBytes(input: Obj = {}): Promise<ArrayBuffer> {
  const url = safeUrl(input.url);
  if (!url) throw new Error('无效的缩略图地址。');
  const response = await fetch(url, {signal: AbortSignal.timeout(30000)});
  if (!response.ok) {
    const error = new Error(`缩略图请求失败（HTTP ${response.status}）。`) as Error & {response?: Obj};
    error.response = {status: response.status, data: await response.arrayBuffer()};
    throw error;
  }
  return response.arrayBuffer();
}

export default {getInfo, startImageSearch, pollImageSearch, fetchImageBytes};
