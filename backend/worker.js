// Todays 激活码后台单文件版（由 scripts/bundle.mjs 从 src/app.js 生成，勿手改）
// Cloudflare 控制台粘贴部署用；绑定 D1 时变量名必须为 DB，secret 见 README。
// Todays 激活码后台：Cloudflare Worker + D1，零依赖。
// 只用 Web 标准 API（fetch / crypto.subtle / TextEncoder），
// 因此同一份代码可在 Worker 与 Node 24 本机测试中运行。
// secret 全部来自 env：ADMIN_SECRET / TOKEN_SECRET / CODE_PEPPER /
// AFDIAN_TOKEN / AFDIAN_USER_ID（可选：ADMIN_SESSION_SECRET / TOKEN_SECRET_OLD /
// CODE_PEPPER_OLD / AFDIAN_WEBHOOK_PUBLIC_KEY）。secret 绝不下发前端、不进日志。
// 时间一律 UTC ISO 字符串存储；收入的“今日/本月”按 Asia/Shanghai 切分。

// ---------- 套餐集中配置 ----------
// 新增套餐只改这里 + migration 里 plan 的 CHECK。durationDays=0 约定为终身，
// 激活时到期写 LIFETIME_EXPIRES_AT。purchasable=false 的套餐不出现在
// /api/v1/config 的可购买列表里，但管理员仍可生成（赠送/活动/试用）。
// afdianPlanEnv：该套餐对应的爱发电方案 ID 所在 env 变量名；
// 也可用通用映射 env AFDIAN_PLAN_MAP（JSON：{"爱发电plan_id":"内部plan"}）补充。
// 时长可被 env PLAN_DURATION_<PLAN>_DAYS 覆盖（生成时生效，已发码不变）。
const PLANS = {
  monthly:   { prefix: 'M', durationDays: 31,  priceCny: 6,  priceDisplay: '¥6',  label: '月付', purchasable: true,  afdianPlanEnv: 'AFDIAN_PLAN_MONTHLY_ID' },
  yearly:    { prefix: 'Y', durationDays: 365, priceCny: 60, priceDisplay: '¥60', label: '年付', purchasable: true,  afdianPlanEnv: 'AFDIAN_PLAN_YEARLY_ID' }, // 爱发电方案 5 元/月、按年支付一次付 60 元
  quarterly: { prefix: 'Q', durationDays: 93,  priceCny: null, priceDisplay: '',  label: '季付', purchasable: false, afdianPlanEnv: 'AFDIAN_PLAN_QUARTERLY_ID' },
  lifetime:  { prefix: 'F', durationDays: 0,   priceCny: null, priceDisplay: '',  label: '终身', purchasable: false, afdianPlanEnv: 'AFDIAN_PLAN_LIFETIME_ID' },
  gift:      { prefix: 'G', durationDays: 31,  priceCny: 0,    priceDisplay: '赠送', label: '赠送', purchasable: false, afdianPlanEnv: null },
  promo:     { prefix: 'P', durationDays: 7,   priceCny: 0,    priceDisplay: '活动', label: '活动', purchasable: false, afdianPlanEnv: null },
  trial:     { prefix: 'T', durationDays: 7,   priceCny: 0,    priceDisplay: '试用', label: '试用', purchasable: false, afdianPlanEnv: null },
};

const LIFETIME_EXPIRES_AT = '2099-12-31T23:59:59.000Z';
const CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789'; // 去 0/O/1/I/L

const RATE_LIMIT_WINDOW_MS = 10 * 60 * 1000;
const RATE_LIMIT_MAX_FAILURES = 10;
const DAY_MS = 24 * 60 * 60 * 1000;
const ADMIN_SESSION_MS = 12 * 60 * 60 * 1000;
const ADMIN_COOKIE = 'todays_admin';
const MAX_CODE_LEN = 64;
const MAX_TOKEN_LEN = 2048;
const MAX_ORDER_NO_LEN = 64;

// 爱发电平台 webhook 验签公钥（公开信息；env AFDIAN_WEBHOOK_PUBLIC_KEY 可覆盖）
const AFDIAN_DEFAULT_PUBLIC_KEY = `-----BEGIN PUBLIC KEY-----
MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAwwdaCg1Bt+UKZKs0R54y
lYnuANma49IpgoOwNmk3a0rhg/PQuhUJ0EOZSowIC44l0K3+fqGns3Ygi4AfmEfS
4EKbdk1ahSxu7Zkp2rHMt+R9GarQFQkwSS/5x1dYiHNVMiR8oIXDgjmvxuNes2Cr
8fw9dEF0xNBKdkKgG2qAawcN1nZrdyaKWtPVT9m2Hl0ddOO9thZmVLFOb9NVzgYf
jEgI+KWX6aY19Ka/ghv/L4t1IXmz9pctablN5S0CRWpJW3Cn0k6zSXgjVdKm4uN7
jRlgSRaf/Ind46vMCm3N2sgwxu/g3bnooW+db0iLo13zzuvyn727Q3UDQ0MmZcEW
MQIDAQAB
-----END PUBLIC KEY-----`;

// ---------- 基础工具 ----------

const encoder = new TextEncoder();
const decoder = new TextDecoder();

function base64UrlEncode(bytes) {
  let bin = '';
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function base64UrlDecode(str) {
  const b64 = str.replace(/-/g, '+').replace(/_/g, '/');
  const padded = b64 + '='.repeat((4 - (b64.length % 4)) % 4);
  const bin = atob(padded);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return bytes;
}

function base64Decode(str) {
  const bin = atob(str.replace(/\s+/g, ''));
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return bytes;
}

function timingSafeEqual(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string' || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

async function sha256Hex(text) {
  const digest = await crypto.subtle.digest('SHA-256', encoder.encode(text));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function iso(ms) { return new Date(ms).toISOString(); }

// Asia/Shanghai 日期键（YYYY-MM-DD），收入“今日/本月”口径
function shanghaiDateKey(ms) {
  return new Date(ms + 8 * 60 * 60 * 1000).toISOString().slice(0, 10);
}

function envInt(env, name, fallback) {
  const n = Number(env?.[name]);
  return Number.isFinite(n) && env?.[name] !== '' && env?.[name] != null ? n : fallback;
}

function planDurationDays(env, plan) {
  const override = envInt(env, `PLAN_DURATION_${plan.toUpperCase()}_DAYS`, NaN);
  if (Number.isInteger(override) && override >= 0) return override;
  return PLANS[plan].durationDays;
}

// ---------- 多应用（合集平台） ----------
// 默认应用 todays：旧 App 请求不带 app 标识时归它，完全兼容。
// 迁移 0003 前（无 apps 表）代码自动按单应用 todays 运行，不崩；
// 迁移后 apps/app_plans 表接管应用与套餐配置。
const DEFAULT_APP_ID = 'todays';
const APP_SLUG_RE = /^[a-z0-9][a-z0-9-]{1,31}$/;

// 存量码 app_id 容错：空值/大小写不一致（如迁移前生成、手工导入）
// 一律归一到小写 slug，空值归默认应用，避免已激活码转移时
// 被误判 code_wrong_app（App 端只显示笼统失败）。
function rowAppId(row) {
  const raw = typeof row?.app_id === 'string' ? row.app_id.trim().toLowerCase() : '';
  return raw || DEFAULT_APP_ID;
}

function virtualTodaysApp(env) {
  return {
    id: DEFAULT_APP_ID, name: 'Todays', package_name: 'com.todays.app',
    platform: 'android',
    afdian_url: env?.AFDIAN_PAGE_URL || 'https://afdian.com/a/Cr4sh',
    announcement: env?.MAINTENANCE_NOTICE || '',
    min_app_version: env?.MIN_APP_VERSION || '',
    latest_version: env?.LATEST_APP_VERSION || '',
    force_update_message: env?.FORCE_UPDATE_MESSAGE || '',
    status: 'active', virtual: true,
  };
}

async function hasAppsTable(env) {
  try {
    const row = await dbFirst(env.DB,
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'apps'");
    return !!row;
  } catch { return false; }
}

async function hasTable(env, name) {
  try {
    const row = await dbFirst(env.DB,
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?", name);
    return !!row;
  } catch { return false; }
}

async function hasColumn(env, table, column) {
  try {
    const rows = await dbAll(env.DB, `PRAGMA table_info(${table})`);
    return rows.some((r) => r.name === column);
  } catch { return false; }
}

async function getApp(env, slug) {
  if (!slug || !APP_SLUG_RE.test(slug)) return null;
  if (!(await hasAppsTable(env))) {
    return slug === DEFAULT_APP_ID ? virtualTodaysApp(env) : null;
  }
  const row = await dbFirst(env.DB, 'SELECT * FROM apps WHERE id = ?', slug);
  if (slug !== DEFAULT_APP_ID) return row;
  // 默认应用自愈：todays 是内置默认应用，存量激活码/权益都归它。
  // apps 表里缺行（迁移种子未落库）或被误停用时，客户端
  // activate/restore/config 会在查码前被 app_not_found/app_disabled
  // 拦截，付费用户转移直接失败。缺行回退虚拟应用；被停用则
  // 自动恢复启用并回写，避免一次误操作锁死全部付费用户。
  if (!row) return virtualTodaysApp(env);
  if (row.status === 'disabled') {
    try {
      await dbRun(env.DB,
        "UPDATE apps SET status = 'active' WHERE id = ?", DEFAULT_APP_ID);
    } catch { /* 回写失败不影响本次请求按启用处理 */ }
    return { ...row, status: 'active' };
  }
  return row;
}

async function listApps(env) {
  if (!(await hasAppsTable(env))) return [virtualTodaysApp(env)];
  const rows = await dbAll(env.DB,
    'SELECT * FROM apps ORDER BY created_at ASC, id ASC');
  // 与 getApp 自愈保持一致：默认应用缺行时补虚拟行、被停用显示启用，
  // 后台列表不能出现“没有 todays / todays 已停用”的假象。
  const idx = rows.findIndex((r) => r.id === DEFAULT_APP_ID);
  if (idx === -1) return [virtualTodaysApp(env), ...rows];
  if (rows[idx].status === 'disabled') {
    rows[idx] = { ...rows[idx], status: 'active' };
  }
  return rows;
}

// 某应用的套餐配置：app_plans 行覆盖 PLANS 默认；无表/无行用默认。
async function appPlans(env, appId) {
  const merged = {};
  for (const [plan, info] of Object.entries(PLANS)) {
    merged[plan] = {
      plan, label: info.label, duration_days: planDurationDays(env, plan),
      price_cny: info.priceCny, price_display: info.priceDisplay,
      purchasable: info.purchasable, afdian_plan_id: null,
    };
  }
  if (await hasAppsTable(env)) {
    const rows = await dbAll(env.DB,
      'SELECT * FROM app_plans WHERE app_id = ?', appId);
    for (const r of rows) {
      if (!(r.plan in merged)) continue;
      merged[r.plan] = {
        plan: r.plan, label: r.label || merged[r.plan].label,
        duration_days: r.duration_days,
        price_cny: r.price_cny, price_display: r.price_display ?? '',
        purchasable: !!r.purchasable, afdian_plan_id: r.afdian_plan_id ?? null,
      };
    }
  }
  return merged;
}

// 解析请求里的 app 标识（body.app / body.app_id / query ?app=），缺省 todays。
// 返回 { app } 或 { errorResult }（app_not_found / app_disabled / invalid_request）。
async function resolveRequestApp(env, request, body) {
  const url = new URL(request.url);
  const raw = body?.app ?? body?.app_id ?? url.searchParams.get('app') ??
    url.searchParams.get('app_id') ?? DEFAULT_APP_ID;
  if (typeof raw !== 'string' || !APP_SLUG_RE.test(raw)) {
    return { errorResult: { status: 400, body: { ok: false, error: 'invalid_request' } } };
  }
  const app = await getApp(env, raw);
  if (!app) {
    return { errorResult: { status: 404, body: { ok: false, error: 'app_not_found', app: raw } } };
  }
  if (app.status === 'disabled') {
    return { errorResult: { status: 403, body: { ok: false, error: 'app_disabled', app: raw } } };
  }
  return { app };
}

// 爱发电 plan_id -> { app, plan }。AFDIAN_PLAN_MAP 支持两种值：
// 旧格式 "plan_id": "monthly"（归 todays）；新格式
// "plan_id": {"app":"example","plan":"monthly"}（per-app）。
function afdianMapping(env, afdianPlanId) {
  if (!afdianPlanId) return null;
  for (const [plan, info] of Object.entries(PLANS)) {
    if (info.afdianPlanEnv && env[info.afdianPlanEnv] &&
        env[info.afdianPlanEnv] === afdianPlanId) {
      return { app: DEFAULT_APP_ID, plan };
    }
  }
  try {
    const map = JSON.parse(env.AFDIAN_PLAN_MAP || '{}');
    const v = map?.[afdianPlanId];
    if (typeof v === 'string' && v in PLANS) return { app: DEFAULT_APP_ID, plan: v };
    if (v && typeof v === 'object' && v.plan in PLANS &&
        typeof v.app === 'string' && APP_SLUG_RE.test(v.app)) {
      return { app: v.app, plan: v.plan };
    }
  } catch { /* 映射配置写错时忽略，不影响核心路径 */ }
  return null;
}

function planForAfdianPlanId(env, afdianPlanId) {
  return afdianMapping(env, afdianPlanId)?.plan ?? null;
}

function afdianPlanIdForPlan(env, plan, appId = DEFAULT_APP_ID) {
  const info = PLANS[plan];
  if (appId === DEFAULT_APP_ID && info?.afdianPlanEnv && env[info.afdianPlanEnv]) {
    return env[info.afdianPlanEnv];
  }
  try {
    const map = JSON.parse(env.AFDIAN_PLAN_MAP || '{}');
    for (const [id, v] of Object.entries(map || {})) {
      if (typeof v === 'string' && v === plan && appId === DEFAULT_APP_ID) return id;
      if (v && typeof v === 'object' && v.plan === plan && v.app === appId) return id;
    }
  } catch { /* ignore */ }
  return null;
}

// 某应用某套餐的爱发电 plan_id：app_plans 配置优先，其次 env 映射。
async function afdianPlanIdForAppPlan(env, appId, plan) {
  const plans = await appPlans(env, appId);
  return plans[plan]?.afdian_plan_id || afdianPlanIdForPlan(env, plan, appId);
}

// ---------- 激活码 ----------

function codePrefixForApp(appId = DEFAULT_APP_ID) {
  return String(appId).toUpperCase().replace(/[^A-Z0-9]/g, '').slice(0, 12) || 'APP';
}

function generateCode(plan, appId = DEFAULT_APP_ID) {
  const info = PLANS[plan];
  if (!info) throw new Error(`unknown plan: ${plan}`);
  const chars = [];
  const limit = 256 - (256 % CODE_ALPHABET.length); // 拒绝采样避免取模偏差
  while (chars.length < 12) {
    const buf = new Uint8Array(16);
    crypto.getRandomValues(buf);
    for (const byte of buf) {
      if (byte >= limit) continue;
      chars.push(CODE_ALPHABET[byte % CODE_ALPHABET.length]);
      if (chars.length === 12) break;
    }
  }
  const s = chars.join('');
  return `${codePrefixForApp(appId)}-${info.prefix}-${s.slice(0, 4)}-${s.slice(4, 8)}-${s.slice(8, 12)}`;
}

const PREFIX_TO_PLAN = Object.fromEntries(
  Object.entries(PLANS).map(([plan, info]) => [info.prefix, plan]));

// 规范化（与 App 端同一规则）：去空格、去连字符、全大写。
// 规范化形态如 TODAYSMABCDEFGHJKMN，哈希基于此形态；
// 生成/展示用带连字符形态 TODAYS-M-ABCD-EFGH-JKMN（formatCode 还原）。
// 带连字符/小写/无连字符/带空格输入都归一到同一规范化形态。
function normalizeCode(input) {
  if (typeof input !== 'string' || input.length > MAX_CODE_LEN) return null;
  const cleaned = input.trim().toUpperCase().replace(/[\s-]+/g, '');
  const prefixes = Object.keys(PREFIX_TO_PLAN).join('');
  // 形态：<应用前缀 2-12 位><套餐字母><12 位码体>；TODAYS 为默认应用前缀，
  // 存量码规范化形态不变，哈希不变。
  const re = new RegExp(`^([A-Z0-9]{2,12})([${prefixes}])([${CODE_ALPHABET}]{12})$`);
  const m = cleaned.match(re);
  if (!m) return null;
  return `${m[1]}${m[2]}${m[3]}`;
}

// 规范化形态 -> 带连字符展示形态
function formatCode(normalizedCode) {
  if (!normalizedCode || normalizedCode.length < 15) return normalizedCode;
  const body = normalizedCode.slice(-12);
  const planChar = normalizedCode[normalizedCode.length - 13];
  const slug = normalizedCode.slice(0, -13);
  return `${slug}-${planChar}-${body.slice(0, 4)}-${body.slice(4, 8)}-${body.slice(8, 12)}`;
}

// 规范化码的套餐字母位置（倒数第 13 位）
function codePlanChar(normalizedCode) {
  return normalizedCode?.[normalizedCode.length - 13] ?? null;
}

// 从任意文本（爱发电随机回复内容）提取第一个激活码
function extractCode(text) {
  if (typeof text !== 'string') return null;
  const m = text.toUpperCase().match(
    /[A-Z0-9]{2,12}-?[MYQFGPT]-?[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{4}-?[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{4}-?[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{4}/);
  return m ? normalizeCode(m[0]) : null;
}

function codeLast4(normalizedCode) {
  return normalizedCode ? normalizedCode.slice(-4) : null;
}

// 数据库只存哈希：SHA-256(pepper + ':' + 规范化形态激活码)
async function hashCode(normalizedCode, pepper) {
  return sha256Hex(`${pepper}:${normalizedCode}`);
}

// ---------- 签名 token（HMAC-SHA256，payload 带 kid 预留轮换） ----------

async function hmacSign(secret, text) {
  const key = await crypto.subtle.importKey(
    'raw', encoder.encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const sig = await crypto.subtle.sign('HMAC', key, encoder.encode(text));
  return base64UrlEncode(new Uint8Array(sig));
}

async function signToken(secret, payload) {
  const body = base64UrlEncode(encoder.encode(JSON.stringify(payload)));
  return `${body}.${await hmacSign(secret, body)}`;
}

function decodeTokenPayload(token) {
  if (typeof token !== 'string' || token.length > MAX_TOKEN_LEN) return null;
  const parts = token.split('.');
  if (parts.length !== 2 || !parts[0] || !parts[1]) return null;
  try {
    const payload = JSON.parse(decoder.decode(base64UrlDecode(parts[0])));
    return payload && typeof payload === 'object' ? { payload, body: parts[0], sig: parts[1] } : null;
  } catch { return null; }
}

// 验签：按 payload.kid 选密钥。当前 kid=env.TOKEN_KID（默认 v1）用 TOKEN_SECRET；
// 旧 kid=env.TOKEN_KID_OLD 用 TOKEN_SECRET_OLD（轮换过渡期）；无 kid 的旧 token
// 依次试当前/旧密钥。secret 参数为当前密钥（兼容旧调用签名）。
async function verifyToken(secret, token, env = {}) {
  const decoded = decodeTokenPayload(token);
  if (!decoded) return null;
  const { payload, body, sig } = decoded;
  const currentKid = env.TOKEN_KID || 'v1';
  const candidates = [];
  if (!payload.kid || payload.kid === currentKid) candidates.push(secret);
  if (env.TOKEN_SECRET_OLD && (!payload.kid || payload.kid === env.TOKEN_KID_OLD)) {
    candidates.push(env.TOKEN_SECRET_OLD);
  }
  let valid = false;
  for (const candidate of candidates) {
    if (candidate && timingSafeEqual(await hmacSign(candidate, body), sig)) {
      valid = true; break;
    }
  }
  if (!valid) return null;
  if (typeof payload.device_id !== 'string' ||
      typeof payload.code_id !== 'string' ||
      typeof payload.expires_at !== 'string' ||
      !(payload.plan in PLANS)) return null;
  return payload;
}

function issueEntitlementToken(env, row, deviceId, plan, expiresAt, nowMs) {
  return signToken(env.TOKEN_SECRET, {
    device_id: deviceId, plan, expires_at: expiresAt, code_id: row.id,
    app: rowAppId(row),
    iat: iso(nowMs), kid: env.TOKEN_KID || 'v1',
  });
}

// ---------- MD5（爱发电 OpenAPI 签名需要；WebCrypto 不提供，故纯 JS 实现） ----------

function md5(input) {
  const bytes = encoder.encode(input);
  const S = [
    7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22, 7, 12, 17, 22,
    5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20, 5, 9, 14, 20,
    4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23, 4, 11, 16, 23,
    6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21, 6, 10, 15, 21,
  ];
  const K = [];
  for (let i = 0; i < 64; i++) K.push(Math.floor(Math.abs(Math.sin(i + 1)) * 4294967296));
  const origLen = bytes.length;
  const paddedLen = (((origLen + 8) >> 6) + 1) << 6;
  const buf = new Uint8Array(paddedLen);
  buf.set(bytes);
  buf[origLen] = 0x80;
  const view = new DataView(buf.buffer);
  view.setUint32(paddedLen - 8, (origLen << 3) >>> 0, true);
  view.setUint32(paddedLen - 4, Math.floor(origLen / 536870912), true);
  let a0 = 0x67452301, b0 = 0xefcdab89, c0 = 0x98badcfe, d0 = 0x10325476;
  const leftRotate = (x, c) => ((x << c) | (x >>> (32 - c))) >>> 0;
  for (let chunk = 0; chunk < paddedLen; chunk += 64) {
    const M = [];
    for (let i = 0; i < 16; i++) M.push(view.getUint32(chunk + i * 4, true));
    let A = a0, B = b0, C = c0, D = d0;
    for (let i = 0; i < 64; i++) {
      let F, g;
      if (i < 16) { F = (B & C) | (~B & D); g = i; }
      else if (i < 32) { F = (D & B) | (~D & C); g = (5 * i + 1) % 16; }
      else if (i < 48) { F = B ^ C ^ D; g = (3 * i + 5) % 16; }
      else { F = C ^ (B | ~D); g = (7 * i) % 16; }
      F = (F + A + K[i] + M[g]) >>> 0;
      A = D; D = C; C = B;
      B = (B + leftRotate(F, S[i])) >>> 0;
    }
    a0 = (a0 + A) >>> 0; b0 = (b0 + B) >>> 0; c0 = (c0 + C) >>> 0; d0 = (d0 + D) >>> 0;
  }
  return [a0, b0, c0, d0]
    .map((n) => [0, 8, 16, 24].map((s) => ((n >>> s) & 0xff).toString(16).padStart(2, '0')).join(''))
    .join('');
}

// ---------- 爱发电 OpenAPI 客户端 ----------
// 签名：sign = md5(token + "params" + paramsJson + "ts" + ts + "user_id" + userId)
// token 只参与签名，不进请求体、不下发前端、不进日志。
function afdianSign(token, userId, paramsJson, ts) {
  return md5(`${token}params${paramsJson}ts${ts}user_id${userId}`);
}

function afdianConfigured(env) {
  return !!(env.AFDIAN_TOKEN && env.AFDIAN_USER_ID);
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

// 调用爱发电 OpenAPI。失败（网络异常 / HTTP 5xx / 429）有限次退避重试；
// 业务错误（ec != 200，如签名错误）不重试。返回 { ok, data?, ec?, em?, error? }。
async function afdianApi(env, path, paramsObj, fetchFn, nowMs, deps = {}) {
  if (!afdianConfigured(env)) return { ok: false, error: 'afdian_not_configured' };
  const paramsJson = JSON.stringify(paramsObj ?? {});
  const maxAttempts = Math.max(1, Math.min(5, envInt(env, 'AFDIAN_API_RETRIES', 3)));
  const baseDelay = Math.max(0, envInt(env, 'AFDIAN_RETRY_DELAY_MS', 500));
  const doSleep = deps.sleep ?? sleep;
  let lastError = 'afdian_api_error';
  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    const ts = Math.floor((nowMs + (attempt - 1) * baseDelay) / 1000);
    try {
      const resp = await fetchFn(`https://ifdian.net/api/open/${path}`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          user_id: env.AFDIAN_USER_ID, params: paramsJson, ts,
          sign: afdianSign(env.AFDIAN_TOKEN, env.AFDIAN_USER_ID, paramsJson, ts),
        }),
      });
      const data = await resp.json().catch(() => null);
      if (data && data.ec === 200) return { ok: true, data: data.data ?? {}, ec: 200 };
      lastError = data?.em ? `afdian_ec_${data.ec}: ${data.em}` : `afdian_http_${resp.status}`;
      const retryable = resp.status >= 500 || resp.status === 429 ||
        (data && data.ec >= 500000);
      if (!retryable) return { ok: false, error: 'afdian_api_error', detail: lastError, ec: data?.ec };
    } catch {
      lastError = 'afdian_network_error';
    }
    if (attempt < maxAttempts && baseDelay > 0) await doSleep(baseDelay * attempt);
  }
  return { ok: false, error: 'afdian_api_error', detail: lastError };
}

// 无 sign 的旧版 webhook 回查（复用上面的签名实现）
async function queryAfdianOrder(env, outTradeNo, fetchFn, nowMs) {
  const res = await afdianApi(env, 'query-order', { out_trade_no: outTradeNo }, fetchFn, nowMs);
  if (!res.ok) return null;
  const list = res.data?.list;
  if (!Array.isArray(list)) return null;
  return list.find((o) => o.out_trade_no === outTradeNo) ?? null;
}

// ---------- 爱发电 webhook 验签 ----------

let cachedVerifyKey = null;
let cachedVerifyKeyPem = null;

async function importRsaPublicKey(pem) {
  if (cachedVerifyKey && cachedVerifyKeyPem === pem) return cachedVerifyKey;
  const der = base64Decode(pem.replace(/-----[^-]+-----/g, ''));
  const key = await crypto.subtle.importKey(
    'spki', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify']);
  cachedVerifyKey = key;
  cachedVerifyKeyPem = pem;
  return key;
}

async function verifyAfdianSign(order, sign, publicKeyPem) {
  if (typeof sign !== 'string' || !sign) return false;
  const signStr = `${order.out_trade_no ?? ''}${order.user_id ?? ''}${order.plan_id ?? ''}${order.total_amount ?? ''}`;
  try {
    const key = await importRsaPublicKey(publicKeyPem);
    return await crypto.subtle.verify(
      'RSASSA-PKCS1-v1_5', key, base64Decode(sign), encoder.encode(signStr));
  } catch { return false; }
}

// 订单号前 14 位是下单时间（北京时间 YYYYMMDDHHMMSS），解析为 UTC ISO；
// 解析不出返回 null（调用方用入库时间兜底）。
function orderTimeFromTradeNo(outTradeNo) {
  const m = typeof outTradeNo === 'string' && outTradeNo.match(/^(\d{4})(\d{2})(\d{2})(\d{2})(\d{2})(\d{2})/);
  if (!m) return null;
  const ms = Date.parse(`${m[1]}-${m[2]}-${m[3]}T${m[4]}:${m[5]}:${m[6]}+08:00`);
  return Number.isFinite(ms) ? iso(ms) : null;
}

// 金额字符串 -> 分（整数，避免浮点误差）；非法返回 0
function amountToCents(v) {
  const m = String(v ?? '').trim().match(/^(-?)(\d+)(?:\.(\d{1,2}))?$/);
  if (!m) return 0;
  const cents = Number(m[2]) * 100 + Number((m[3] ?? '').padEnd(2, '0') || 0);
  return m[1] ? -cents : cents;
}
function centsToYuan(cents) { return Math.round(cents) / 100; }

// ---------- D1 数据层 ----------

async function dbFirst(db, sql, ...params) {
  return (await db.prepare(sql).bind(...params).first()) ?? null;
}
async function dbAll(db, sql, ...params) {
  const { results } = await db.prepare(sql).bind(...params).all();
  return results ?? [];
}
async function dbRun(db, sql, ...params) {
  const res = await db.prepare(sql).bind(...params).run();
  return res?.meta?.changes ?? 0;
}

// envOrDb 兼容旧签名 insertCode(db,row)；传 env 时按迁移状态决定是否写 app_id。
async function insertCode(envOrDb, row) {
  const env = envOrDb?.DB ? envOrDb : null;
  const db = env ? env.DB : envOrDb;
  const withApp = env ? await hasAppsTable(env) : false;
  const withNote = env ? await hasColumn(env, 'codes', 'note') : false;
  await dbRun(db,
    `INSERT INTO codes (id, code_hash, plan, duration_days, status, device_id,
       activated_at, expires_at, created_at, order_no, batch_id, channel,
       account_id, expires_unused_at, code_last4${withApp ? ', app_id' : ''}${withNote ? ', note' : ''})
     VALUES (?, ?, ?, ?, 'unused', NULL, NULL, NULL, ?, ?, ?, ?, ?, ?, ?${withApp ? ', ?' : ''}${withNote ? ', ?' : ''})`,
    row.id, row.codeHash, row.plan, row.durationDays, row.createdAt,
    row.orderNo ?? null, row.batchId ?? null, row.channel ?? null,
    row.accountId ?? null, row.expiresUnusedAt ?? null, row.codeLast4 ?? null,
    ...(withApp ? [row.appId ?? DEFAULT_APP_ID] : []),
    ...(withNote ? [row.note ?? null] : []));
}

async function getCodeByHash(db, codeHash) {
  return dbFirst(db, 'SELECT * FROM codes WHERE code_hash = ?', codeHash);
}
async function getCodeById(db, id) {
  return dbFirst(db, 'SELECT * FROM codes WHERE id = ?', id);
}
async function getCodeByOrderNo(db, orderNo) {
  return dbFirst(db,
    'SELECT * FROM codes WHERE order_no = ? ORDER BY created_at ASC LIMIT 1', orderNo);
}

// 按原文查码：先当前 pepper，未命中且配了 CODE_PEPPER_OLD 再试旧 pepper（轮换过渡）
async function findCodeByPlaintext(env, normalizedCode) {
  // 哈希基于规范化形态；兼容旧版带连字符形态哈希与旧 pepper（轮换过渡）
  const forms = [normalizedCode, formatCode(normalizedCode)];
  const peppers = [env.CODE_PEPPER, env.CODE_PEPPER_OLD].filter(Boolean);
  for (const pepper of peppers) {
    for (const form of forms) {
      const row = await getCodeByHash(env.DB, await hashCode(form, pepper));
      if (row) return row;
    }
  }
  return null;
}

async function deviceLatestEntitlement(env, deviceId, appId = DEFAULT_APP_ID) {
  const withApp = await hasAppsTable(env);
  return dbFirst(env.DB,
    `SELECT * FROM codes WHERE device_id = ? AND status = 'used'
       AND expires_at IS NOT NULL ${withApp ? 'AND app_id = ?' : ''}
       ORDER BY expires_at DESC LIMIT 1`,
    ...(withApp ? [deviceId, appId] : [deviceId]));
}

// 管理员审计：只记动作/目标/简要详情，绝不记码原文与 secret；
// 审计失败不阻断主流程（但打日志）。
async function audit(env, action, target, detail, ip, nowMs, appId = null) {
  try {
    const actor = env.__actor ?? null; // routeAdmin 按登录用户注入，见 0005
    if (await hasTable(env, 'admin_users')) {
      await dbRun(env.DB,
        'INSERT INTO audit_log (action, target, detail, ip, created_at, app_id, actor) VALUES (?, ?, ?, ?, ?, ?, ?)',
        action, target ?? null, detail ?? null, ip ?? null, iso(nowMs), appId, actor);
    } else if (await hasAppsTable(env)) {
      await dbRun(env.DB,
        'INSERT INTO audit_log (action, target, detail, ip, created_at, app_id) VALUES (?, ?, ?, ?, ?, ?)',
        action, target ?? null, detail ?? null, ip ?? null, iso(nowMs), appId);
    } else {
      await dbRun(env.DB,
        'INSERT INTO audit_log (action, target, detail, ip, created_at) VALUES (?, ?, ?, ?, ?)',
        action, target ?? null, detail ?? null, ip ?? null, iso(nowMs));
    }
  } catch (err) {
    console.error('audit_log write failed', action, String(err?.message ?? err));
  }
}

// ---------- 限流（D1 attempts 表；activate/restore/管理员登录共用） ----------

async function isRateLimited(db, deviceId, ip, nowMs) {
  const since = nowMs - RATE_LIMIT_WINDOW_MS;
  for (const key of [`dev:${deviceId}`, `ip:${ip}`]) {
    const row = await dbFirst(db,
      'SELECT COUNT(*) AS n FROM attempts WHERE key = ? AND created_at > ?', key, since);
    if ((row?.n ?? 0) >= RATE_LIMIT_MAX_FAILURES) return true;
  }
  return false;
}

async function recordFailure(db, deviceId, ip, nowMs) {
  for (const key of [`dev:${deviceId}`, `ip:${ip}`]) {
    await dbRun(db, 'INSERT INTO attempts (key, created_at) VALUES (?, ?)', key, nowMs);
  }
  await dbRun(db, 'DELETE FROM attempts WHERE created_at <= ?', nowMs - RATE_LIMIT_WINDOW_MS);
}

async function clearDeviceFailures(db, deviceId, ip) {
  // 成功后清设备与 IP 两把钥匙：同 WiFi 多台手机共用出口 IP，
  // 只清设备会让 IP 计数残留，误锁另一台手机的正常转移。
  await dbRun(db, 'DELETE FROM attempts WHERE key IN (?, ?)',
    `dev:${deviceId}`, `ip:${ip}`);
}

// 只有“猜码”类失败计入限流（码不存在/订单不存在）。
// 已激活码的转移限制、冷却、作废、过期、跨应用等是确定性
// 业务结果，反复点也不会猜出新码，计入限流只会把正常用户
// 锁成 rate_limited，掩盖真实原因。
const RATE_COUNTED_ERRORS = new Set(['code_not_found', 'order_not_found']);

// ---------- HTTP 辅助 ----------

function json(body, status = 200, extraHeaders = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json; charset=utf-8', ...extraHeaders },
  });
}

function html(body, status = 200, extraHeaders = {}) {
  return new Response(body, {
    status,
    headers: { 'content-type': 'text/html; charset=utf-8', ...extraHeaders },
  });
}

async function readJsonBody(request) {
  const len = Number(request.headers.get('content-length') ?? 0);
  if (len > 262144) return null; // 补货批量码也远小于 256KB
  try {
    const body = await request.json();
    return body && typeof body === 'object' ? body : null;
  } catch { return null; }
}

function isValidDeviceId(v) {
  return typeof v === 'string' && v.length >= 1 && v.length <= 128;
}
function isValidShortText(v, max) {
  return typeof v === 'string' && v.length >= 1 && v.length <= max &&
    !/[\u0000-\u001f\u007f]/.test(v);
}

function clientIp(request) {
  const cf = request.headers.get('cf-connecting-ip');
  if (cf) return cf;
  const xff = request.headers.get('x-forwarded-for');
  if (xff) return xff.split(',')[0].trim();
  return 'unknown';
}

function serverMisconfigured() {
  return json({ ok: false, error: 'server_misconfigured' }, 500);
}
function invalidRequest() {
  return json({ ok: false, error: 'invalid_request' }, 400);
}

function parseLimit(url, fallback = 100, max = 500) {
  const n = Number(url.searchParams.get('limit'));
  return Number.isInteger(n) && n > 0 ? Math.min(n, max) : fallback;
}
function parseOffset(url) {
  const n = Number(url.searchParams.get('offset'));
  return Number.isInteger(n) && n > 0 ? n : 0;
}

// ---------- 激活核心逻辑 ----------
// 状态流转：unused --activate--> used（绑定设备、起算到期；同设备已有未过期
// 权益则叠加）；used --restore(异设备)--> used（换绑、到期不变、记转移次数）；
// used --管理员解绑--> used+device_id=NULL（下次凭码绑定不加时长）；
// 任意 --管理员作废/退款--> revoked（status 返回 revoked，激活返回 code_revoked）；
// unused 且 expires_unused_at 已过 --> 激活返回 code_expired（状态仍 unused，
// 便于统计与整批作废）；used 到期后 status=expired，续费新码从当天起算。

async function activateCodeRow(db, env, row, deviceId, nowMs, allowTransfer, appId = DEFAULT_APP_ID) {
  if (!row) return { status: 404, body: { ok: false, error: 'code_not_found' } };
  if (rowAppId(row) !== appId) {
    return { status: 403, body: { ok: false, error: 'code_wrong_app', app: appId } };
  }
  if (row.status === 'revoked') {
    return { status: 410, body: { ok: false, error: 'code_revoked' } };
  }
  const success = async (plan, expiresAt) => ({
    status: 200,
    body: {
      ok: true,
      token: await issueEntitlementToken(env, row, deviceId, plan, expiresAt, nowMs),
      plan, expires_at: expiresAt, server_time: iso(nowMs), app: appId,
    },
  });

  if (row.status === 'used') {
    if (row.device_id === deviceId) {
      const latest = await deviceLatestEntitlement(env, deviceId, appId);
      return success(latest?.plan ?? row.plan, latest?.expires_at ?? row.expires_at);
    }
    if (!row.device_id) {
      // 管理员解绑后重新绑定：不加时长、不计转移次数
      const changes = await dbRun(db,
        `UPDATE codes SET device_id = ? WHERE id = ? AND status = 'used' AND device_id IS NULL`,
        deviceId, row.id);
      if (changes === 0) {
        return { status: 409, body: { ok: false, error: 'code_used_other_device' } };
      }
      return success(row.plan, row.expires_at);
    }
    if (!allowTransfer) {
      return { status: 409, body: { ok: false, error: 'code_used_other_device' } };
    }
    // 转移限制：TRANSFER_LIMIT<=0 或未配 = 不限次（默认宽松，但始终记录次数）；
    // TRANSFER_COOLDOWN_DAYS>0 时两次转移至少间隔该天数。
    const transferLimit = envInt(env, 'TRANSFER_LIMIT', 0);
    if (transferLimit > 0 && (row.transfer_count ?? 0) >= transferLimit) {
      return { status: 409, body: { ok: false, error: 'transfer_limit' } };
    }
    const cooldownDays = envInt(env, 'TRANSFER_COOLDOWN_DAYS', 0);
    if (cooldownDays > 0 && row.last_transfer_at) {
      const nextMs = Date.parse(row.last_transfer_at) + cooldownDays * DAY_MS;
      if (nowMs < nextMs) {
        return { status: 409, body: {
          ok: false, error: 'transfer_cooldown', next_transfer_at: iso(nextMs) } };
      }
    }
    // 条件更新（仍绑定原设备才成功）防并发双转移
    const changes = await dbRun(db,
      `UPDATE codes SET device_id = ?, transfer_count = transfer_count + 1,
         last_transfer_at = ?
       WHERE id = ? AND status = 'used' AND device_id = ?`,
      deviceId, iso(nowMs), row.id, row.device_id);
    if (changes === 0) {
      const fresh = await getCodeById(db, row.id);
      if (fresh?.device_id === deviceId) return success(fresh.plan, fresh.expires_at);
      return { status: 409, body: { ok: false, error: 'code_used_other_device' } };
    }
    return success(row.plan, row.expires_at);
  }

  // status === 'unused'
  if (row.expires_unused_at && Date.parse(row.expires_unused_at) <= nowMs) {
    return { status: 410, body: { ok: false, error: 'code_expired' } };
  }
  const latest = await deviceLatestEntitlement(env, deviceId, appId);
  const latestMs = latest ? Date.parse(latest.expires_at) : NaN;
  let expiresAt;
  if (row.duration_days === 0) {
    expiresAt = LIFETIME_EXPIRES_AT; // 终身
  } else {
    const baseMs = Number.isFinite(latestMs) && latestMs > nowMs ? latestMs : nowMs;
    const candidateMs = baseMs + row.duration_days * DAY_MS;
    // 已有终身/更晚到期权益时不缩短
    expiresAt = iso(Number.isFinite(latestMs) && latestMs > candidateMs
      ? latestMs : candidateMs);
  }
  // 条件更新防并发双激活：同一码两设备同时激活只能成功一台
  const changes = await dbRun(db,
    `UPDATE codes SET status = 'used', device_id = ?, activated_at = ?, expires_at = ?
     WHERE id = ? AND status = 'unused'`,
    deviceId, iso(nowMs), expiresAt, row.id);
  if (changes === 0) {
    const fresh = await getCodeById(db, row.id);
    return activateCodeRow(db, env, fresh, deviceId, nowMs, allowTransfer, appId);
  }
  return success(row.plan, expiresAt);
}

async function handleActivateLike(request, env, nowMs, resolveRow, deviceId, allowTransfer, appId = DEFAULT_APP_ID) {
  const ip = clientIp(request);
  if (await isRateLimited(env.DB, deviceId, ip, nowMs)) {
    return json({ ok: false, error: 'rate_limited' }, 429);
  }
  const resolved = await resolveRow();
  if (resolved.errorResult) {
    if (RATE_COUNTED_ERRORS.has(resolved.errorResult.body?.error)) {
      await recordFailure(env.DB, deviceId, ip, nowMs);
    }
    return json(resolved.errorResult.body, resolved.errorResult.status);
  }
  const result = await activateCodeRow(env.DB, env, resolved.row, deviceId, nowMs, allowTransfer, appId);
  if (result.body.ok) await clearDeviceFailures(env.DB, deviceId, ip);
  else if (RATE_COUNTED_ERRORS.has(result.body?.error)) {
    await recordFailure(env.DB, deviceId, ip, nowMs);
  }
  return json(result.body, result.status);
}

async function resolveByCode(env, codeInput) {
  const normalized = normalizeCode(codeInput);
  if (!normalized) {
    return { errorResult: { status: 404, body: { ok: false, error: 'code_not_found' } } };
  }
  return { row: await findCodeByPlaintext(env, normalized) };
}

async function handleActivate(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || typeof body.code !== 'string' || body.code.length > MAX_CODE_LEN ||
      !isValidDeviceId(body.device_id)) return invalidRequest();
  const { app, errorResult } = await resolveRequestApp(env, request, body);
  if (errorResult) return json(errorResult.body, errorResult.status);
  return handleActivateLike(request, env, nowMs,
    () => resolveByCode(env, body.code), body.device_id, false, app.id);
}

async function handleRestore(request, env, nowMs) {
  const body = await readJsonBody(request);
  const hasCode = typeof body?.code === 'string' && body.code.length > 0 &&
    body.code.length <= MAX_CODE_LEN;
  const hasOrder = typeof body?.order_no === 'string' && body.order_no.length > 0 &&
    body.order_no.length <= MAX_ORDER_NO_LEN;
  if (!body || !isValidDeviceId(body.device_id) || (!hasCode && !hasOrder)) {
    return invalidRequest();
  }
  const { app, errorResult } = await resolveRequestApp(env, request, body);
  if (errorResult) return json(errorResult.body, errorResult.status);
  if (hasCode) {
    return handleActivateLike(request, env, nowMs,
      () => resolveByCode(env, body.code), body.device_id, true, app.id);
  }
  return handleActivateLike(request, env, nowMs, async () => {
    const order = await dbFirst(env.DB,
      'SELECT * FROM orders WHERE out_trade_no = ?', body.order_no);
    let row = order ? await getCodeByOrderNo(env.DB, body.order_no) : null;
    if (!row && order?.matched_code_id) row = await getCodeById(env.DB, order.matched_code_id);
    if (!row) {
      return { errorResult: { status: 404, body: { ok: false, error: 'order_not_found' } } };
    }
    return { row };
  }, body.device_id, true, app.id);
}

async function handleStatus(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || !isValidDeviceId(body.device_id) ||
      typeof body.token !== 'string' || body.token.length > MAX_TOKEN_LEN) {
    return invalidRequest();
  }
  const payload = await verifyToken(env.TOKEN_SECRET, body.token, env);
  if (!payload || payload.device_id !== body.device_id) {
    return json({ ok: false, error: 'invalid_token' }, 401);
  }
  const { app, errorResult } = await resolveRequestApp(env, request, body);
  if (errorResult) return json(errorResult.body, errorResult.status);
  const row = await getCodeById(env.DB, payload.code_id);
  if (!row) return json({ ok: false, error: 'invalid_token' }, 401);
  if (rowAppId(row) !== app.id ||
      (payload.app ?? DEFAULT_APP_ID) !== app.id) {
    return json({ ok: false, error: 'code_wrong_app', app: app.id }, 403);
  }
  const base = { ok: true, plan: row.plan, server_time: iso(nowMs), app: app.id };
  if (row.status === 'revoked') {
    return json({ ...base, status: 'revoked',
      expires_at: row.expires_at ?? payload.expires_at });
  }
  if (row.device_id !== body.device_id) {
    return json({ ...base, status: 'transferred',
      expires_at: row.expires_at ?? payload.expires_at });
  }
  const latest = await deviceLatestEntitlement(env, body.device_id, app.id);
  const expiresAt = latest?.expires_at ?? row.expires_at ?? payload.expires_at;
  return json({
    ...base, plan: latest?.plan ?? row.plan, expires_at: expiresAt,
    status: Date.parse(expiresAt) > nowMs ? 'active' : 'expired',
  });
}

// 远程配置（无 secret）：按 app 返回价格/爱发电链接/公告/最低版本。
// 无 DB（旧部署）或迁移前时回退默认应用配置，不崩。
async function handleConfig(request, env, nowMs) {
  let app = virtualTodaysApp(env);
  let plans = null;
  if (env.DB) {
    const resolved = await resolveRequestApp(env, request, null);
    if (resolved.errorResult) {
      return json(resolved.errorResult.body, resolved.errorResult.status);
    }
    app = resolved.app;
    plans = await appPlans(env, app.id);
  } else {
    const url = new URL(request.url);
    const raw = url.searchParams.get('app') ?? DEFAULT_APP_ID;
    if (raw !== DEFAULT_APP_ID) {
      return json({ ok: false, error: 'app_not_found', app: raw }, 404);
    }
    plans = await appPlans({ ...env, DB: null }, DEFAULT_APP_ID).catch(() => null);
    if (!plans) {
      plans = Object.fromEntries(Object.entries(PLANS).map(([plan, info]) => [plan, {
        plan, label: info.label, duration_days: planDurationDays(env, plan),
        price_cny: info.priceCny, price_display: info.priceDisplay,
        purchasable: info.purchasable,
      }]));
    }
  }
  const purchasable = Object.values(plans).filter((x) => x.purchasable);
  return json({
    ok: true,
    api_version: 'v1',
    app: app.id,
    app_name: app.name,
    server_time: iso(nowMs),
    plans: purchasable.map((x) => ({
      plan: x.plan, label: x.label, duration_days: x.duration_days,
      price_cny: x.price_cny, price_display: x.price_display,
    })),
    afdian_url: app.afdian_url || env.AFDIAN_PAGE_URL || 'https://afdian.com/a/Cr4sh',
    monthly_price: plans.monthly?.price_cny ?? PLANS.monthly.priceCny,
    yearly_price: plans.yearly?.price_cny ?? PLANS.yearly.priceCny,
    announcement: app.announcement ?? env.MAINTENANCE_NOTICE ?? '',
    maintenance_notice: app.announcement ?? env.MAINTENANCE_NOTICE ?? '',
    min_version: app.min_app_version ?? env.MIN_APP_VERSION ?? '',
    min_app_version: app.min_app_version ?? env.MIN_APP_VERSION ?? '',
    latest_version: app.latest_version ?? env.LATEST_APP_VERSION ?? '',
    force_update: !!(app.min_app_version ?? env.MIN_APP_VERSION),
    force_update_message: app.force_update_message ??
      env.FORCE_UPDATE_MESSAGE ?? '',
  });
}

// ---------- 订单入库 / 同步 / 关联 ----------

// 订单 upsert（webhook 与同步共用）：out_trade_no 去重，保留首次入库时间，
// 后到信息补齐 buyer_name/plan_title/month/order_time 等字段。
async function upsertOrder(envOrDb, order, rawJson, source, nowMs, appHint = null) {
  const env = envOrDb?.DB ? envOrDb : null;
  const db = env ? env.DB : envOrDb;
  const withApp = env ? await hasAppsTable(env) : false;
  const appId = appHint || (env ? afdianMapping(env, order.plan_id)?.app : null) ||
    DEFAULT_APP_ID;
  const orderTime = orderTimeFromTradeNo(order.out_trade_no) ?? iso(nowMs);
  const changes = await dbRun(db,
    `INSERT INTO orders (out_trade_no, plan_id, total_amount, user_id,
       custom_order_id, raw_json, created_at, buyer_name, plan_title, month,
       order_time, source, updated_at${withApp ? ', app_id' : ''})
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?${withApp ? ', ?' : ''})
     ON CONFLICT(out_trade_no) DO UPDATE SET
       plan_id = COALESCE(excluded.plan_id, orders.plan_id),
       total_amount = COALESCE(excluded.total_amount, orders.total_amount),
       user_id = COALESCE(excluded.user_id, orders.user_id),
       custom_order_id = COALESCE(excluded.custom_order_id, orders.custom_order_id),
       buyer_name = COALESCE(excluded.buyer_name, orders.buyer_name),
       plan_title = COALESCE(excluded.plan_title, orders.plan_title),
       month = COALESCE(excluded.month, orders.month),
       order_time = COALESCE(orders.order_time, excluded.order_time),
       updated_at = excluded.updated_at${withApp ? ', app_id = excluded.app_id' : ''}`,
    order.out_trade_no,
    order.plan_id ?? null,
    order.total_amount != null ? String(order.total_amount) : null,
    order.user_id ?? null,
    order.custom_order_id ?? null,
    rawJson ?? JSON.stringify(order),
    iso(nowMs),
    order.buyer_name ?? order.user?.name ?? null,
    order.title ?? null,
    Number.isInteger(Number(order.month)) && order.month != null ? Number(order.month) : null,
    orderTime, source, iso(nowMs), ...(withApp ? [appId] : []));
  return changes;
}

async function recordSyncState(env, patch, nowMs) {
  try {
    await dbRun(env.DB,
      `INSERT INTO sync_state (id, last_started_at, last_success_at, last_error,
         last_result, updated_at) VALUES (1, ?, ?, ?, ?, ?)
       ON CONFLICT(id) DO UPDATE SET
         last_started_at = COALESCE(excluded.last_started_at, sync_state.last_started_at),
         last_success_at = COALESCE(excluded.last_success_at, sync_state.last_success_at),
         last_error = excluded.last_error,
         last_result = COALESCE(excluded.last_result, sync_state.last_result),
         updated_at = excluded.updated_at`,
      patch.startedAt ?? null, patch.successAt ?? null,
      patch.error ?? null,
      patch.result ? JSON.stringify(patch.result) : null,
      iso(nowMs));
  } catch (err) {
    console.error('sync_state write failed', String(err?.message ?? err));
  }
}

// 把订单与本地码关联：query-random-reply 取实际发出的内容，提取码算哈希匹配。
// 只存后四位与 matched_code_id，绝不存回复原文（里面是码原文）。
async function matchOrdersToCodes(env, fetchFn, nowMs, deps) {
  const pending = await dbAll(env.DB,
    `SELECT out_trade_no FROM orders
     WHERE matched_code_id IS NULL
       AND out_trade_no NOT IN (SELECT order_no FROM codes WHERE order_no IS NOT NULL)
     ORDER BY created_at DESC LIMIT 100`);
  let matched = 0;
  for (let i = 0; i < pending.length; i += 20) {
    const chunk = pending.slice(i, i + 20).map((r) => r.out_trade_no);
    const res = await afdianApi(env, 'query-random-reply',
      { out_trade_no: chunk.join(',') }, fetchFn, nowMs, deps);
    if (!res.ok) return { matched, error: res.detail ?? res.error };
    const list = Array.isArray(res.data?.list) ? res.data.list : [];
    const byTradeNo = new Map(list.map((item) => [item.out_trade_no, item.content]));
    for (const tradeNo of chunk) {
      const content = byTradeNo.get(tradeNo);
      const code = extractCode(typeof content === 'string' ? content : '');
      let matchedId = null;
      if (code) {
        const row = await findCodeByPlaintext(env, code);
        if (row) {
          matchedId = row.id;
          await dbRun(env.DB,
            `UPDATE codes SET order_no = COALESCE(order_no, ?),
               code_last4 = COALESCE(code_last4, ?) WHERE id = ?`,
            tradeNo, codeLast4(code), row.id);
          matched++;
        }
      }
      if (await hasAppsTable(env)) {
        const matchedRow = matchedId ? await getCodeById(env.DB, matchedId) : null;
        await dbRun(env.DB,
          `UPDATE orders SET matched_code_id = COALESCE(matched_code_id, ?),
             reply_last4 = COALESCE(?, reply_last4), reply_checked_at = ?,
             app_id = COALESCE(?, app_id)
           WHERE out_trade_no = ?`,
          matchedId, code ? codeLast4(code) : null, iso(nowMs),
          matchedRow?.app_id ?? null, tradeNo);
      } else {
        await dbRun(env.DB,
          `UPDATE orders SET matched_code_id = COALESCE(matched_code_id, ?),
             reply_last4 = COALESCE(?, reply_last4), reply_checked_at = ?
           WHERE out_trade_no = ?`,
          matchedId, code ? codeLast4(code) : null, iso(nowMs), tradeNo);
      }
    }
  }
  return { matched };
}

// 补买家昵称：query-sponsor 按 user_id 批量查（订单本身不带昵称）
async function fillBuyerNames(env, fetchFn, nowMs, deps) {
  const rows = await dbAll(env.DB,
    `SELECT DISTINCT user_id FROM orders
     WHERE buyer_name IS NULL AND user_id IS NOT NULL AND user_id != '' LIMIT 100`);
  let filled = 0;
  for (let i = 0; i < rows.length; i += 20) {
    const chunk = rows.slice(i, i + 20).map((r) => r.user_id);
    const res = await afdianApi(env, 'query-sponsor',
      { user_id: chunk.join(','), page: 1, per_page: 100 }, fetchFn, nowMs, deps);
    if (!res.ok) return { filled, error: res.detail ?? res.error };
    const list = Array.isArray(res.data?.list) ? res.data.list : [];
    for (const sponsor of list) {
      const uid = sponsor?.user?.user_id;
      const name = sponsor?.user?.name;
      if (uid && name) {
        filled += await dbRun(env.DB,
          'UPDATE orders SET buyer_name = ? WHERE user_id = ? AND buyer_name IS NULL',
          String(name).slice(0, 64), uid);
      }
    }
  }
  return { filled };
}

// 爱发电同步：分页拉订单入库（去重）+ 关联码 + 补昵称。
// 手动按钮 / Cron / reconcile 共用。凭据缺失明确报错，绝不假装成功。
async function syncAfdian(env, fetchFn, nowMs, opts = {}) {
  const deps = opts.deps ?? {};
  if (!afdianConfigured(env)) {
    const result = { ok: false, error: 'afdian_not_configured' };
    await recordSyncState(env, { startedAt: iso(nowMs), error: result.error }, nowMs);
    return result;
  }
  await recordSyncState(env, { startedAt: iso(nowMs), error: null }, nowMs);
  const maxPages = Math.max(1, Math.min(50,
    opts.pages ?? envInt(env, 'AFDIAN_SYNC_MAX_PAGES', 5)));
  let fetched = 0, inserted = 0;
  try {
    for (let page = 1; page <= maxPages; page++) {
      const res = await afdianApi(env, 'query-order',
        { page, per_page: 50 }, fetchFn, nowMs, deps);
      if (!res.ok) throw new Error(res.detail ?? res.error);
      const list = Array.isArray(res.data?.list) ? res.data.list : [];
      for (const order of list) {
        if (!order?.out_trade_no) continue;
        const existed = await dbFirst(env.DB,
          'SELECT out_trade_no FROM orders WHERE out_trade_no = ?', order.out_trade_no);
        await upsertOrder(env, order, JSON.stringify(order), 'sync', nowMs);
        fetched++;
        if (!existed) inserted++;
      }
      const totalPage = Number(res.data?.total_page) || 1;
      if (page >= totalPage || list.length === 0) break;
    }
    const match = await matchOrdersToCodes(env, fetchFn, nowMs, deps);
    const names = await fillBuyerNames(env, fetchFn, nowMs, deps);
    const result = {
      ok: true, fetched, inserted,
      matched: match.matched, buyer_names_filled: names.filled,
      warnings: [match.error, names.error].filter(Boolean),
      synced_at: iso(nowMs),
    };
    await recordSyncState(env,
      { successAt: iso(nowMs), error: null, result }, nowMs);
    return result;
  } catch (err) {
    const detail = String(err?.message ?? err).slice(0, 200);
    await recordSyncState(env, { error: detail }, nowMs);
    return { ok: false, error: 'afdian_api_error', detail, fetched, inserted };
  }
}

// 补货：把一批码 append/overwrite 到爱发电方案自动随机回复。
// 只接受本地已生成、未作废、未补过货的码，防止重复 append 同一码。
async function restockCodes(env, fetchFn, nowMs, plan, codes, mode, deps, appId = DEFAULT_APP_ID) {
  if (!afdianConfigured(env)) return { ok: false, error: 'afdian_not_configured' };
  const afdianPlanId = await afdianPlanIdForAppPlan(env, appId, plan);
  if (!afdianPlanId) return { ok: false, error: 'afdian_plan_not_configured' };
  const rows = [];
  for (const raw of codes) {
    const normalized = normalizeCode(raw);
    if (!normalized || PREFIX_TO_PLAN[codePlanChar(normalized)] !== plan) {
      return { ok: false, error: 'invalid_request', detail: 'code plan mismatch' };
    }
    const row = await findCodeByPlaintext(env, normalized);
    if (!row) return { ok: false, error: 'code_not_found' };
    if (rowAppId(row) !== appId) {
      return { ok: false, error: 'code_wrong_app', app: appId };
    }
    if (row.status === 'revoked') return { ok: false, error: 'code_revoked' };
    if (row.restocked_at) return { ok: false, error: 'already_restocked' };
    rows.push({ row, normalized });
  }
  const res = await afdianApi(env, 'update-plan-reply', {
    plan_id: afdianPlanId,
    auto_random_reply: rows.map((r) => formatCode(r.normalized)).join('\n'),
    update_random_reply_type: mode,
  }, fetchFn, nowMs, deps);
  if (!res.ok) return { ok: false, error: res.error, detail: res.detail };
  for (const { row } of rows) {
    await dbRun(env.DB,
      `UPDATE codes SET restocked_at = ?, channel = COALESCE(channel, 'afdian')
       WHERE id = ?`, iso(nowMs), row.id);
  }
  return { ok: true, restocked: rows.length, plan, mode, app: appId };
}

// ---------- 爱发电 webhook ----------

async function handleAfdianWebhook(request, env, nowMs, fetchFn, deps) {
  const rawText = await request.text();
  let body;
  try { body = JSON.parse(rawText); } catch { body = null; }
  const order = body?.data?.order;
  const sign = body?.data?.sign;
  if (!order || typeof order.out_trade_no !== 'string' || !order.out_trade_no ||
      order.out_trade_no.length > MAX_ORDER_NO_LEN) {
    return json({ ec: 400, em: 'invalid' }, 400);
  }
  // 验签：有 sign 走 RSA 平台公钥；无 sign 走 OpenAPI 回查。都无法验证则拒绝。
  if (typeof sign === 'string' && sign) {
    const pem = env.AFDIAN_WEBHOOK_PUBLIC_KEY || AFDIAN_DEFAULT_PUBLIC_KEY;
    if (!(await verifyAfdianSign(order, sign, pem))) {
      return json({ ec: 400, em: 'invalid_sign' }, 400);
    }
  } else if (afdianConfigured(env)) {
    const found = await queryAfdianOrder(env, order.out_trade_no, fetchFn, nowMs);
    if (!found) return json({ ec: 400, em: 'unverified' }, 400);
  } else {
    return json({ ec: 400, em: 'unverified' }, 400);
  }

  // webhook 按 app 路由预留：?app=<slug> 指定应用；未带时按 plan_id 映射推断。
  const webhookAppParam = new URL(request.url).searchParams.get('app');
  let webhookAppId = null;
  if (webhookAppParam) {
    const resolved = await resolveRequestApp(env, request, null);
    if (resolved.errorResult) return json({ ec: 400, em: resolved.errorResult.body.error }, 400);
    webhookAppId = resolved.app.id;
  }
  const existed = await dbFirst(env.DB,
    'SELECT out_trade_no FROM orders WHERE out_trade_no = ?', order.out_trade_no);
  await upsertOrder(env, order, rawText, 'webhook', nowMs, webhookAppId);

  // 模式 B 自动发码（与模式 A 预生成码自动回复互斥，见 README）
  if (!existed && env.AFDIAN_AUTO_ISSUE === 'true') {
    const mapping = afdianMapping(env, order.plan_id);
    const plan = mapping?.plan ?? null;
    const appId = webhookAppId || mapping?.app || DEFAULT_APP_ID;
    if (plan && !(await getCodeByOrderNo(env.DB, order.out_trade_no))) {
      const month = plan === 'monthly'
        ? Math.min(36, Math.max(1, Number(order.month) || 1)) : 1;
      const code = generateCode(plan, appId);
      const id = crypto.randomUUID();
      const plans = await appPlans(env, appId);
      await insertCode(env, {
        id, codeHash: await hashCode(normalizeCode(code), env.CODE_PEPPER), plan,
        durationDays: (plans[plan]?.duration_days ?? planDurationDays(env, plan)) * month,
        createdAt: iso(nowMs), orderNo: order.out_trade_no, appId,
        batchId: 'afdian-auto', channel: 'afdian', codeLast4: codeLast4(code),
      });
      await dbRun(env.DB,
        'UPDATE orders SET matched_code_id = ? WHERE out_trade_no = ?',
        id, order.out_trade_no);
    }
  }
  return json({ ec: 200, em: '' });
}

// ---------- 管理员鉴权（多用户 + 2FA，单口令 owner 兜底） ----------
// 角色：owner 全权（含用户管理）；admin 日常运营；viewer 只读
// （本人账号安全自助除外）。ADMIN_SECRET 口令/Bearer 永远是 owner，
// 迁移 0005 前后都不锁死。会话为签名 Cookie，带 uid/role/session_version，
// 每次请求回查用户状态与角色，停用/改密后旧会话立即失效。

const ADMIN_ROLES = ['owner', 'admin', 'viewer'];
const USERNAME_RE = /^[a-z0-9_.-]{3,32}$/;
const PBKDF2_ITERATIONS = 100000;

function adminSessionSecret(env) {
  return env.ADMIN_SESSION_SECRET || env.TOKEN_SECRET;
}

async function makeAdminSession(env, nowMs, user = null) {
  return signToken(adminSessionSecret(env), {
    typ: 'admin_session', iat: iso(nowMs), exp: nowMs + ADMIN_SESSION_MS,
    uid: user?.id ?? null, username: user?.username ?? 'owner',
    role: user?.role ?? 'owner', sv: user?.session_version ?? 1,
  });
}

function adminCookieHeader(request, token) {
  const secure = new URL(request.url).protocol === 'https:' ? '; Secure' : '';
  return `${ADMIN_COOKIE}=${token}; Path=/admin; HttpOnly; SameSite=Strict; Max-Age=${ADMIN_SESSION_MS / 1000}${secure}`;
}

async function verifyAdminSession(env, token, nowMs) {
  const decoded = decodeTokenPayload(token);
  if (!decoded) return null;
  const { payload, body, sig } = decoded;
  if (payload.typ !== 'admin_session' || typeof payload.exp !== 'number' ||
      payload.exp <= nowMs) return null;
  const expected = await hmacSign(adminSessionSecret(env), body);
  if (!timingSafeEqual(expected, sig)) return null;
  return payload;
}

function cookieValue(request, name) {
  const header = request.headers.get('cookie') ?? '';
  for (const part of header.split(';')) {
    const [k, ...rest] = part.trim().split('=');
    if (k === name) return rest.join('=');
  }
  return null;
}

async function hasAdminUsersTable(env) { return hasTable(env, 'admin_users'); }

// 返回 { kind, username, role, userId } 或 null
async function adminAuth(request, env, nowMs) {
  const auth = request.headers.get('authorization') ?? '';
  const m = auth.match(/^Bearer\s+(.+)$/);
  if (m && env.ADMIN_SECRET && timingSafeEqual(m[1], env.ADMIN_SECRET)) {
    return { kind: 'bearer', username: 'owner', role: 'owner', userId: null };
  }
  const cookie = cookieValue(request, ADMIN_COOKIE);
  if (!cookie) return null;
  const payload = await verifyAdminSession(env, cookie, nowMs);
  if (!payload) return null;
  if (!payload.uid) {
    // 旧版单口令会话 / 口令登录：owner 兜底
    return { kind: 'cookie', username: 'owner', role: 'owner', userId: null };
  }
  if (!(await hasAdminUsersTable(env))) return null;
  const user = await dbFirst(env.DB,
    'SELECT * FROM admin_users WHERE id = ?', payload.uid);
  if (!user || user.status !== 'active') return null;
  if ((payload.sv ?? 1) !== (user.session_version ?? 1)) return null;
  return { kind: 'cookie', username: user.username, role: user.role,
    userId: user.id, totpEnabled: !!user.totp_enabled };
}

// 兼容旧调用：返回 'bearer' | 'cookie' | null
async function adminAuthKind(request, env, nowMs) {
  return (await adminAuth(request, env, nowMs))?.kind ?? null;
}

// ---------- 密码哈希（PBKDF2-SHA256 加盐） ----------

async function pbkdf2(password, saltBytes, iterations) {
  const key = await crypto.subtle.importKey(
    'raw', encoder.encode(password), 'PBKDF2', false, ['deriveBits']);
  const bits = await crypto.subtle.deriveBits(
    { name: 'PBKDF2', hash: 'SHA-256', salt: saltBytes, iterations },
    key, 256);
  return base64UrlEncode(new Uint8Array(bits));
}

async function hashAdminPassword(password) {
  const salt = crypto.getRandomValues(new Uint8Array(16));
  return {
    hash: await pbkdf2(password, salt, PBKDF2_ITERATIONS),
    salt: base64UrlEncode(salt), iterations: PBKDF2_ITERATIONS,
  };
}

async function verifyAdminPassword(password, user) {
  if (typeof password !== 'string' || !user?.password_hash) return false;
  const got = await pbkdf2(password, base64UrlDecode(user.password_salt),
    user.password_iterations || PBKDF2_ITERATIONS);
  return timingSafeEqual(got, user.password_hash);
}

function validAdminPassword(v) {
  return typeof v === 'string' && v.length >= 8 && v.length <= 128;
}
function normalizeUsername(v) {
  return typeof v === 'string' ? v.trim().toLowerCase() : '';
}

// ---------- TOTP（RFC 6238，SHA1/30 秒/6 位）+ 恢复码 ----------

const BASE32_ALPHABET = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
function base32Encode(bytes) {
  let bits = 0, value = 0, out = '';
  for (const b of bytes) {
    value = (value << 8) | b; bits += 8;
    while (bits >= 5) { out += BASE32_ALPHABET[(value >>> (bits - 5)) & 31]; bits -= 5; }
  }
  if (bits > 0) out += BASE32_ALPHABET[(value << (5 - bits)) & 31];
  return out;
}
function base32Decode(str) {
  const clean = String(str).toUpperCase().replace(/[^A-Z2-7]/g, '');
  let bits = 0, value = 0; const out = [];
  for (const c of clean) {
    value = (value << 5) | BASE32_ALPHABET.indexOf(c); bits += 5;
    if (bits >= 8) { out.push((value >>> (bits - 8)) & 255); bits -= 8; }
  }
  return new Uint8Array(out);
}

async function totpCode(secretBytes, nowMs) {
  const counter = Math.floor(nowMs / 30000);
  const buf = new ArrayBuffer(8);
  const view = new DataView(buf);
  view.setUint32(0, Math.floor(counter / 4294967296));
  view.setUint32(4, counter >>> 0);
  const key = await crypto.subtle.importKey(
    'raw', secretBytes, { name: 'HMAC', hash: 'SHA-1' }, false, ['sign']);
  const sig = new Uint8Array(await crypto.subtle.sign('HMAC', key, buf));
  const offset = sig[sig.length - 1] & 0x0f;
  const binary = ((sig[offset] & 0x7f) << 24) | (sig[offset + 1] << 16) |
    (sig[offset + 2] << 8) | sig[offset + 3];
  return String(binary % 1000000).padStart(6, '0');
}

async function verifyTotp(secretBytes, code, nowMs) {
  if (typeof code !== 'string' || !/^\d{6}$/.test(code.trim())) return false;
  for (const drift of [-30000, 0, 30000]) {
    if (timingSafeEqual(await totpCode(secretBytes, nowMs + drift), code.trim())) {
      return true;
    }
  }
  return false;
}

// TOTP 密钥加密：AES-GCM，密钥由现有 secret 派生，值不入日志/接口
async function totpEncKey(env) {
  const digest = await crypto.subtle.digest('SHA-256',
    encoder.encode(`${adminSessionSecret(env)}:admin-totp-v1`));
  return crypto.subtle.importKey('raw', digest, 'AES-GCM', false,
    ['encrypt', 'decrypt']);
}
async function encryptTotpSecret(env, secretBytes) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const cipher = await crypto.subtle.encrypt(
    { name: 'AES-GCM', iv }, await totpEncKey(env), secretBytes);
  return `${base64UrlEncode(iv)}.${base64UrlEncode(new Uint8Array(cipher))}`;
}
async function decryptTotpSecret(env, stored) {
  try {
    const [ivPart, cipherPart] = String(stored).split('.');
    const plain = await crypto.subtle.decrypt(
      { name: 'AES-GCM', iv: base64UrlDecode(ivPart) },
      await totpEncKey(env), base64UrlDecode(cipherPart));
    return new Uint8Array(plain);
  } catch { return null; }
}

function generateRecoveryCodes() {
  const codes = [];
  for (let i = 0; i < 8; i++) {
    const bytes = crypto.getRandomValues(new Uint8Array(12));
    const raw = [...bytes].map((b) => CODE_ALPHABET[b % CODE_ALPHABET.length]).join('');
    codes.push(`${raw.slice(0, 4)}-${raw.slice(4, 8)}-${raw.slice(8, 12)}`);
  }
  return codes;
}
async function recoveryCodeHash(userId, code) {
  return sha256Hex(`admin-recovery:${userId}:` +
    String(code).toUpperCase().replace(/[^A-Z0-9]/g, ''));
}
async function hashRecoveryCodes(userId, codes) {
  const hashes = [];
  for (const c of codes) hashes.push(await recoveryCodeHash(userId, c));
  return JSON.stringify(hashes);
}
// 校验并消费恢复码（用后失效）；成功返回 true
async function consumeRecoveryCode(env, user, code) {
  if (typeof code !== 'string' || !user.recovery_codes_hash) return false;
  let hashes;
  try { hashes = JSON.parse(user.recovery_codes_hash); } catch { return false; }
  if (!Array.isArray(hashes)) return false;
  const got = await recoveryCodeHash(user.id, code);
  const idx = hashes.findIndex((h) => timingSafeEqual(h, got));
  if (idx < 0) return false;
  hashes.splice(idx, 1);
  await dbRun(env.DB,
    'UPDATE admin_users SET recovery_codes_hash = ? WHERE id = ?',
    JSON.stringify(hashes), user.id);
  return true;
}

function publicAdminUser(u) {
  return {
    id: u.id, username: u.username, role: u.role, status: u.status,
    totp_enabled: !!u.totp_enabled,
    recovery_codes_left: (() => {
      try { return JSON.parse(u.recovery_codes_hash || '[]').length; }
      catch { return 0; }
    })(),
    created_at: u.created_at, last_login_at: u.last_login_at ?? null,
  };
}

async function handleAdminLogin(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body) return invalidRequest();
  const ip = clientIp(request);

  // 账号登录（多用户）
  if (body.username != null || body.password != null) {
    const username = normalizeUsername(body.username);
    if (!USERNAME_RE.test(username) || typeof body.password !== 'string' ||
        body.password.length > 128) return invalidRequest();
    if (!(await hasAdminUsersTable(env))) {
      return json({ ok: false, error: 'migration_required',
        detail: '多用户表未建，先执行迁移 0005；或用管理员口令登录。' }, 503);
    }
    const limitKey = `admin-user:${username}`;
    if (await isRateLimited(env.DB, limitKey, ip, nowMs)) {
      await audit({ ...env, __actor: username }, 'login_rate_limited',
        username, null, ip, nowMs);
      return json({ ok: false, error: 'rate_limited' }, 429);
    }
    const user = await dbFirst(env.DB,
      'SELECT * FROM admin_users WHERE username = ?', username);
    const fail = async (error = 'unauthorized', status = 401) => {
      await recordFailure(env.DB, limitKey, ip, nowMs);
      await audit({ ...env, __actor: username }, 'login_failed',
        username, null, ip, nowMs);
      return json({ ok: false, error }, status);
    };
    if (!user || user.status !== 'active' ||
        !(await verifyAdminPassword(body.password, user))) return fail();
    if (user.totp_enabled) {
      const code = typeof body.totp === 'string' ? body.totp.trim() : '';
      const recovery = typeof body.recovery_code === 'string'
        ? body.recovery_code.trim() : '';
      if (!code && !recovery) {
        return json({ ok: false, error: 'totp_required', need_totp: true }, 401);
      }
      let ok2fa = false;
      if (code) {
        const secret = await decryptTotpSecret(env, user.totp_secret_enc);
        ok2fa = !!secret && await verifyTotp(secret, code, nowMs);
      }
      if (!ok2fa && recovery) {
        ok2fa = await consumeRecoveryCode(env, user, recovery);
        if (ok2fa) {
          await audit({ ...env, __actor: username }, 'login_recovery_code',
            username, '使用恢复码登录', ip, nowMs);
        }
      }
      if (!ok2fa) return fail('totp_invalid');
    }
    await clearDeviceFailures(env.DB, limitKey, ip);
    await dbRun(env.DB,
      'UPDATE admin_users SET last_login_at = ? WHERE id = ?',
      iso(nowMs), user.id);
    await audit({ ...env, __actor: username }, 'login_success', username,
      `role=${user.role}${user.totp_enabled ? ' 2fa=on' : ''}`, ip, nowMs);
    const token = await makeAdminSession(env, nowMs, user);
    return json({ ok: true, expires_at: iso(nowMs + ADMIN_SESSION_MS),
      user: publicAdminUser(user) }, 200,
      { 'set-cookie': adminCookieHeader(request, token) });
  }

  // 单口令登录（owner 兜底，迁移前后都可用）
  if (typeof body.secret !== 'string' || body.secret.length > 512) {
    return invalidRequest();
  }
  if (await isRateLimited(env.DB, 'admin-login', ip, nowMs)) {
    await audit({ ...env, __actor: 'owner' }, 'login_rate_limited',
      null, null, ip, nowMs);
    return json({ ok: false, error: 'rate_limited' }, 429);
  }
  if (!env.ADMIN_SECRET || !timingSafeEqual(body.secret, env.ADMIN_SECRET)) {
    await recordFailure(env.DB, 'admin-login', ip, nowMs);
    await audit({ ...env, __actor: 'owner' }, 'login_failed',
      null, null, ip, nowMs);
    return json({ ok: false, error: 'unauthorized' }, 401);
  }
  await clearDeviceFailures(env.DB, 'admin-login', ip);
  await audit({ ...env, __actor: 'owner' }, 'login_success',
    null, '口令登录（owner）', ip, nowMs);
  const token = await makeAdminSession(env, nowMs);
  return json({ ok: true, expires_at: iso(nowMs + ADMIN_SESSION_MS),
    user: { username: 'owner', role: 'owner' } }, 200,
    { 'set-cookie': adminCookieHeader(request, token) });
}

async function handleAdminLogout(request, env, nowMs) {
  await audit(env, 'logout', null, null, clientIp(request), nowMs);
  const secure = new URL(request.url).protocol === 'https:' ? '; Secure' : '';
  return json({ ok: true }, 200, {
    'set-cookie': `${ADMIN_COOKIE}=; Path=/admin; HttpOnly; SameSite=Strict; Max-Age=0${secure}`,
  });
}

// ---------- 用户管理（owner）与本人账号安全 ----------

async function countActiveOwners(env, excludeId = null) {
  const row = await dbFirst(env.DB,
    `SELECT COUNT(*) AS n FROM admin_users
     WHERE role = 'owner' AND status = 'active' AND id != ?`,
    excludeId ?? '');
  return row?.n ?? 0;
}

async function handleAdminUsersList(env) {
  if (!(await hasAdminUsersTable(env))) {
    return json({ ok: true, migrated: false, users: [],
      detail: '多用户表未建，先执行迁移 0005。' });
  }
  const rows = await dbAll(env.DB,
    'SELECT * FROM admin_users ORDER BY created_at ASC, username ASC');
  return json({ ok: true, migrated: true, users: rows.map(publicAdminUser) });
}

async function handleAdminUserCreate(request, env, nowMs) {
  if (!(await hasAdminUsersTable(env))) {
    return json({ ok: false, error: 'migration_required' }, 503);
  }
  const body = await readJsonBody(request);
  const username = normalizeUsername(body?.username);
  if (!body || !USERNAME_RE.test(username) ||
      !validAdminPassword(body.password) ||
      !ADMIN_ROLES.includes(body.role)) return invalidRequest();
  const existed = await dbFirst(env.DB,
    'SELECT id FROM admin_users WHERE username = ?', username);
  if (existed) return json({ ok: false, error: 'username_taken' }, 409);
  const pw = await hashAdminPassword(body.password);
  const id = crypto.randomUUID();
  await dbRun(env.DB,
    `INSERT INTO admin_users (id, username, password_hash, password_salt,
       password_iterations, role, status, created_at)
     VALUES (?, ?, ?, ?, ?, ?, 'active', ?)`,
    id, username, pw.hash, pw.salt, pw.iterations, body.role, iso(nowMs));
  await audit(env, 'user_create', username, `role=${body.role}`,
    clientIp(request), nowMs);
  const user = await dbFirst(env.DB,
    'SELECT * FROM admin_users WHERE id = ?', id);
  return json({ ok: true, user: publicAdminUser(user) });
}

async function handleAdminUserUpdate(request, env, nowMs, auth) {
  if (!(await hasAdminUsersTable(env))) {
    return json({ ok: false, error: 'migration_required' }, 503);
  }
  const body = await readJsonBody(request);
  if (!body || typeof body.id !== 'string') return invalidRequest();
  if (body.role != null && !ADMIN_ROLES.includes(body.role)) return invalidRequest();
  if (body.status != null && !['active', 'disabled'].includes(body.status)) {
    return invalidRequest();
  }
  const user = await dbFirst(env.DB,
    'SELECT * FROM admin_users WHERE id = ?', body.id);
  if (!user) return json({ ok: false, error: 'user_not_found' }, 404);
  const nextRole = body.role ?? user.role;
  const nextStatus = body.status ?? user.status;
  const losesOwner = user.role === 'owner' && user.status === 'active' &&
    (nextRole !== 'owner' || nextStatus !== 'active');
  if (losesOwner && (await countActiveOwners(env, user.id)) === 0) {
    return json({ ok: false, error: 'last_owner',
      detail: '不能降级或停用最后一个 owner。' }, 409);
  }
  await dbRun(env.DB,
    `UPDATE admin_users SET role = ?, status = ?, updated_at = ?,
       session_version = session_version + 1 WHERE id = ?`,
    nextRole, nextStatus, iso(nowMs), user.id);
  await audit(env, 'user_update', user.username,
    `role=${user.role}->${nextRole} status=${user.status}->${nextStatus}`,
    clientIp(request), nowMs);
  const fresh = await dbFirst(env.DB,
    'SELECT * FROM admin_users WHERE id = ?', user.id);
  return json({ ok: true, user: publicAdminUser(fresh) });
}

async function handleAdminUserResetPassword(request, env, nowMs) {
  if (!(await hasAdminUsersTable(env))) {
    return json({ ok: false, error: 'migration_required' }, 503);
  }
  const body = await readJsonBody(request);
  if (!body || typeof body.id !== 'string' ||
      !validAdminPassword(body.password)) return invalidRequest();
  const user = await dbFirst(env.DB,
    'SELECT * FROM admin_users WHERE id = ?', body.id);
  if (!user) return json({ ok: false, error: 'user_not_found' }, 404);
  const pw = await hashAdminPassword(body.password);
  await dbRun(env.DB,
    `UPDATE admin_users SET password_hash = ?, password_salt = ?,
       password_iterations = ?, updated_at = ?,
       session_version = session_version + 1 WHERE id = ?`,
    pw.hash, pw.salt, pw.iterations, iso(nowMs), user.id);
  await audit(env, 'user_reset_password', user.username, null,
    clientIp(request), nowMs);
  return json({ ok: true });
}

async function handleAdminUserReset2fa(request, env, nowMs) {
  if (!(await hasAdminUsersTable(env))) {
    return json({ ok: false, error: 'migration_required' }, 503);
  }
  const body = await readJsonBody(request);
  if (!body || typeof body.id !== 'string') return invalidRequest();
  const user = await dbFirst(env.DB,
    'SELECT * FROM admin_users WHERE id = ?', body.id);
  if (!user) return json({ ok: false, error: 'user_not_found' }, 404);
  await dbRun(env.DB,
    `UPDATE admin_users SET totp_secret_enc = NULL, totp_pending_enc = NULL,
       totp_enabled = 0, recovery_codes_hash = NULL, updated_at = ?,
       session_version = session_version + 1 WHERE id = ?`,
    iso(nowMs), user.id);
  await audit(env, 'user_reset_2fa', user.username, null,
    clientIp(request), nowMs);
  return json({ ok: true });
}


async function handleAdminUserRename(request, env, nowMs) {
  if (!(await hasAdminUsersTable(env))) {
    return json({ ok: false, error: 'migration_required' }, 503);
  }
  const body = await readJsonBody(request);
  const username = normalizeUsername(body?.username);
  if (!body || typeof body.id !== 'string' ||
      !USERNAME_RE.test(username)) return invalidRequest();
  const user = await dbFirst(env.DB,
    'SELECT * FROM admin_users WHERE id = ?', body.id);
  if (!user) return json({ ok: false, error: 'user_not_found' }, 404);
  const taken = await dbFirst(env.DB,
    'SELECT id FROM admin_users WHERE username = ? AND id != ?',
    username, user.id);
  if (taken) return json({ ok: false, error: 'username_taken' }, 409);
  await dbRun(env.DB,
    `UPDATE admin_users SET username = ?, updated_at = ?,
       session_version = session_version + 1 WHERE id = ?`,
    username, iso(nowMs), user.id);
  await audit(env, 'user_rename', user.username,
    `username=${user.username}->${username}`, clientIp(request), nowMs);
  const fresh = await dbFirst(env.DB,
    'SELECT * FROM admin_users WHERE id = ?', user.id);
  return json({ ok: true, user: publicAdminUser(fresh) });
}

async function handleAdminUserDelete(request, env, nowMs, auth) {
  if (!(await hasAdminUsersTable(env))) {
    return json({ ok: false, error: 'migration_required' }, 503);
  }
  const body = await readJsonBody(request);
  if (!body || typeof body.id !== 'string') return invalidRequest();
  const user = await dbFirst(env.DB,
    'SELECT * FROM admin_users WHERE id = ?', body.id);
  if (!user) return json({ ok: false, error: 'user_not_found' }, 404);
  if (auth.userId && auth.userId === user.id) {
    return json({ ok: false, error: 'cannot_delete_self' }, 409);
  }
  if (user.role === 'owner' && user.status === 'active' &&
      (await countActiveOwners(env, user.id)) === 0) {
    return json({ ok: false, error: 'last_owner',
      detail: '不能删除最后一个 owner。' }, 409);
  }
  await dbRun(env.DB, 'DELETE FROM admin_users WHERE id = ?', user.id);
  await audit(env, 'user_delete', user.username, `role=${user.role}`,
    clientIp(request), nowMs);
  return json({ ok: true });
}

async function currentAdminUser(env, auth) {
  if (!auth.userId || !(await hasAdminUsersTable(env))) return null;
  return dbFirst(env.DB, 'SELECT * FROM admin_users WHERE id = ?', auth.userId);
}

async function handleAdminAccount(request, env, nowMs, auth, action) {
  const migrated = await hasAdminUsersTable(env);
  if (action === 'get') {
    const user = await currentAdminUser(env, auth);
    return json({ ok: true, migrated,
      user: user ? publicAdminUser(user)
        : { username: auth.username, role: auth.role, totp_enabled: false,
            fallback: true } });
  }
  const user = await currentAdminUser(env, auth);
  if (!user) {
    return json({ ok: false, error: 'account_required',
      detail: '口令登录没有账号，先建用户并用账号登录再设置。' }, 409);
  }
  const body = await readJsonBody(request);
  if (!body) return invalidRequest();

  if (action === 'username') {
    const username = normalizeUsername(body.username);
    if (!USERNAME_RE.test(username) ||
        !(await verifyAdminPassword(body.password, user))) {
      return json({ ok: false, error: 'unauthorized' }, 401);
    }
    const taken = await dbFirst(env.DB,
      'SELECT id FROM admin_users WHERE username = ? AND id != ?',
      username, user.id);
    if (taken) return json({ ok: false, error: 'username_taken' }, 409);
    await dbRun(env.DB,
      `UPDATE admin_users SET username = ?, updated_at = ?,
         session_version = session_version + 1 WHERE id = ?`,
      username, iso(nowMs), user.id);
    await audit(env, 'account_username_change', user.username,
      `username=${user.username}->${username}`, clientIp(request), nowMs);
    const fresh = await dbFirst(env.DB,
      'SELECT * FROM admin_users WHERE id = ?', user.id);
    const token = await makeAdminSession(env, nowMs, fresh);
    return json({ ok: true, user: publicAdminUser(fresh) }, 200,
      { 'set-cookie': adminCookieHeader(request, token) });
  }

  if (action === 'password') {
    if (!validAdminPassword(body.new_password) ||
        !(await verifyAdminPassword(body.current_password, user))) {
      return json({ ok: false, error: 'unauthorized' }, 401);
    }
    const pw = await hashAdminPassword(body.new_password);
    await dbRun(env.DB,
      `UPDATE admin_users SET password_hash = ?, password_salt = ?,
         password_iterations = ?, updated_at = ?,
         session_version = session_version + 1 WHERE id = ?`,
      pw.hash, pw.salt, pw.iterations, iso(nowMs), user.id);
    await audit(env, 'account_password_change', user.username, null,
      clientIp(request), nowMs);
    const fresh = await dbFirst(env.DB,
      'SELECT * FROM admin_users WHERE id = ?', user.id);
    const token = await makeAdminSession(env, nowMs, fresh);
    return json({ ok: true }, 200,
      { 'set-cookie': adminCookieHeader(request, token) });
  }

  if (action === 'totp-setup') {
    if (user.totp_enabled) {
      return json({ ok: false, error: 'totp_already_enabled' }, 409);
    }
    const secretBytes = crypto.getRandomValues(new Uint8Array(20));
    const secret = base32Encode(secretBytes);
    await dbRun(env.DB,
      'UPDATE admin_users SET totp_pending_enc = ?, updated_at = ? WHERE id = ?',
      await encryptTotpSecret(env, secretBytes), iso(nowMs), user.id);
    await audit(env, 'account_totp_setup', user.username, null,
      clientIp(request), nowMs);
    const label = encodeURIComponent(`授权后台:${user.username}`);
    return json({ ok: true, secret,
      otpauth_url: `otpauth://totp/${label}?secret=${secret}` +
        '&issuer=' + encodeURIComponent('授权后台') +
        '&algorithm=SHA1&digits=6&period=30' });
  }

  if (action === 'totp-enable') {
    if (!user.totp_pending_enc) {
      return json({ ok: false, error: 'totp_not_pending' }, 409);
    }
    const secret = await decryptTotpSecret(env, user.totp_pending_enc);
    if (!secret || !(await verifyTotp(secret, body.code, nowMs))) {
      return json({ ok: false, error: 'totp_invalid' }, 401);
    }
    const recoveryCodes = generateRecoveryCodes();
    await dbRun(env.DB,
      `UPDATE admin_users SET totp_secret_enc = totp_pending_enc,
         totp_pending_enc = NULL, totp_enabled = 1,
         recovery_codes_hash = ?, updated_at = ? WHERE id = ?`,
      await hashRecoveryCodes(user.id, recoveryCodes), iso(nowMs), user.id);
    await audit(env, 'account_totp_enable', user.username, null,
      clientIp(request), nowMs);
    return json({ ok: true, recovery_codes: recoveryCodes });
  }

  if (action === 'totp-disable' || action === 'recovery-regenerate') {
    if (!(await verifyAdminPassword(body.password, user))) {
      return json({ ok: false, error: 'unauthorized' }, 401);
    }
    if (user.totp_enabled) {
      const secret = await decryptTotpSecret(env, user.totp_secret_enc);
      const codeOk = !!secret && await verifyTotp(secret, body.code, nowMs);
      const recoveryOk = !codeOk && body.recovery_code
        ? await consumeRecoveryCode(env, user, body.recovery_code) : false;
      if (!codeOk && !recoveryOk) {
        return json({ ok: false, error: 'totp_invalid' }, 401);
      }
    }
    if (action === 'totp-disable') {
      await dbRun(env.DB,
        `UPDATE admin_users SET totp_secret_enc = NULL,
           totp_pending_enc = NULL, totp_enabled = 0,
           recovery_codes_hash = NULL, updated_at = ? WHERE id = ?`,
        iso(nowMs), user.id);
      await audit(env, 'account_totp_disable', user.username, null,
        clientIp(request), nowMs);
      return json({ ok: true });
    }
    if (!user.totp_enabled) {
      return json({ ok: false, error: 'totp_not_enabled' }, 409);
    }
    const recoveryCodes = generateRecoveryCodes();
    await dbRun(env.DB,
      'UPDATE admin_users SET recovery_codes_hash = ?, updated_at = ? WHERE id = ?',
      await hashRecoveryCodes(user.id, recoveryCodes), iso(nowMs), user.id);
    await audit(env, 'account_recovery_regenerate', user.username, null,
      clientIp(request), nowMs);
    return json({ ok: true, recovery_codes: recoveryCodes });
  }
  return json({ ok: false, error: 'not_found' }, 404);
}

// ---------- 管理员：应用管理（多软件合集） ----------

// 管理接口 app 过滤：?app=all 或缺省 = 全部；?app=<slug> = 单应用。
// 迁移前无 app_id 列，过滤退化为全部（只有 todays 数据）。
async function adminAppFilter(env, url) {
  const raw = url.searchParams.get('app') ?? url.searchParams.get('app_id');
  if (!raw || raw === 'all') return { appId: null };
  if (!APP_SLUG_RE.test(raw)) {
    return { errorResult: { status: 400, body: { ok: false, error: 'invalid_request' } } };
  }
  const app = await getApp(env, raw);
  if (!app) {
    return { errorResult: { status: 404, body: { ok: false, error: 'app_not_found', app: raw } } };
  }
  return { appId: raw, migrated: await hasAppsTable(env) };
}

function publicApp(app, plans) {
  return {
    id: app.id, name: app.name, package_name: app.package_name ?? null,
    platform: app.platform ?? null, afdian_url: app.afdian_url ?? null,
    announcement: app.announcement ?? null,
    min_app_version: app.min_app_version ?? null,
    latest_version: app.latest_version ?? null,
    force_update_message: app.force_update_message ?? null,
    has_api_key: !!app.api_key, // 只报有无，绝不下发密钥
    status: app.status, created_at: app.created_at ?? null,
    plans: plans ? Object.values(plans) : undefined,
  };
}

async function handleAdminAppsList(env) {
  const apps = await listApps(env);
  const migrated = await hasAppsTable(env);
  const out = [];
  for (const app of apps) {
    const item = publicApp(app, await appPlans(env, app.id));
    if (migrated) {
      const c = await dbFirst(env.DB,
        `SELECT COUNT(*) AS total,
           SUM(CASE WHEN status='unused' THEN 1 ELSE 0 END) AS unused,
           SUM(CASE WHEN status='used' THEN 1 ELSE 0 END) AS used,
           SUM(CASE WHEN status='used' AND device_id IS NOT NULL AND expires_at > ? THEN 1 ELSE 0 END) AS active
         FROM codes WHERE app_id = ?`, iso(Date.now()), app.id);
      const o = await dbFirst(env.DB,
        `SELECT COUNT(*) AS orders, COALESCE(SUM(CAST(total_amount AS REAL)),0) AS revenue
         FROM orders WHERE app_id = ?`, app.id);
      item.stats = { total_codes: c?.total ?? 0, unused: c?.unused ?? 0,
        activated: c?.used ?? 0, active_entitlements: c?.active ?? 0,
        orders: o?.orders ?? 0,
        revenue_cny: Math.round((o?.revenue ?? 0) * 100) / 100 };
    } else {
      item.stats = { total_codes: 0, unused: 0, activated: 0,
        active_entitlements: 0, orders: 0, revenue_cny: 0 };
    }
    out.push(item);
  }
  return json({ ok: true, apps: out, migrated });
}

function validOptionalText(v, max) {
  return v == null || (typeof v === 'string' && v.length <= max &&
    !/[\u0000-\u001f\u007f]/.test(v));
}

// 新建/编辑应用（body.id 为 slug；已存在则更新）。套餐可用 body.plans
// 数组逐个覆盖：{plan,label,duration_days,price_cny,price_display,
// purchasable,afdian_plan_id}。迁移前返回 migration_required，不假装成功。
async function handleAdminAppSave(request, env, nowMs) {
  if (!(await hasAppsTable(env))) {
    return json({ ok: false, error: 'migration_required',
      detail: '请先在 D1 执行 migrations/0003_multi_app.sql' }, 409);
  }
  const body = await readJsonBody(request);
  if (!body || typeof body.id !== 'string' || !APP_SLUG_RE.test(body.id) ||
      !isValidShortText(body.name ?? '', 64) ||
      !validOptionalText(body.package_name, 128) ||
      !validOptionalText(body.platform, 32) ||
      !validOptionalText(body.afdian_url, 256) ||
      !validOptionalText(body.announcement, 512) ||
      !validOptionalText(body.min_app_version, 32) ||
      !validOptionalText(body.latest_version, 32) ||
      !validOptionalText(body.force_update_message, 512) ||
      (body.status != null && !['active', 'disabled'].includes(body.status)) ||
      (body.plans != null && !Array.isArray(body.plans))) {
    return invalidRequest();
  }
  if (body.afdian_url && !/^https:\/\//.test(body.afdian_url)) return invalidRequest();
  // 默认应用不许停用：停用会让全部付费用户的激活/转移/config
  // 被 app_disabled 拦截，属于误操作高危项（与“不能删最后一个
  // owner”同级保护）。其他应用仍可正常停用。
  if (body.id === DEFAULT_APP_ID && body.status === 'disabled') {
    return json({ ok: false, error: 'default_app_cannot_disable',
      detail: '默认应用 Todays 不能停用，停用会导致付费用户无法激活和转移。' }, 409);
  }
  const existing = await getApp(env, body.id);
  const nowIso = iso(nowMs);
  const withOpsCols = await hasColumn(env, 'apps', 'latest_version');
  await dbRun(env.DB,
    `INSERT INTO apps (id, name, package_name, platform, afdian_url,
       announcement, min_app_version, api_key, status, created_at, updated_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT(id) DO UPDATE SET name = excluded.name,
       package_name = excluded.package_name, platform = excluded.platform,
       afdian_url = excluded.afdian_url, announcement = excluded.announcement,
       min_app_version = excluded.min_app_version,
       api_key = COALESCE(excluded.api_key, apps.api_key),
       status = excluded.status, updated_at = excluded.updated_at`,
    body.id, body.name, body.package_name ?? existing?.package_name ?? null,
    body.platform ?? existing?.platform ?? null,
    body.afdian_url ?? existing?.afdian_url ?? null,
    body.announcement ?? existing?.announcement ?? null,
    body.min_app_version ?? existing?.min_app_version ?? null,
    typeof body.api_key === 'string' && body.api_key ? body.api_key : null,
    body.status ?? existing?.status ?? 'active',
    existing?.created_at ?? nowIso, nowIso);
  // 套餐：先补默认行，再按 body.plans 覆盖
  const defaults = await appPlans(env, body.id);
  for (const plan of Object.keys(PLANS)) {
    const d = defaults[plan];
    await dbRun(env.DB,
      `INSERT OR IGNORE INTO app_plans (app_id, plan, label, duration_days,
         price_cny, price_display, purchasable, afdian_plan_id)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?)`,
      body.id, plan, d.label, d.duration_days, d.price_cny,
      d.price_display, d.purchasable ? 1 : 0, d.afdian_plan_id);
  }
  for (const item of body.plans ?? []) {
    if (!item || !(item.plan in PLANS)) return invalidRequest();
    const cur = (await appPlans(env, body.id))[item.plan];
    const duration = item.duration_days ?? cur.duration_days;
    if (!Number.isInteger(duration) || duration < 0 || duration > 36500) {
      return invalidRequest();
    }
    await dbRun(env.DB,
      `UPDATE app_plans SET label = ?, duration_days = ?, price_cny = ?,
         price_display = ?, purchasable = ?, afdian_plan_id = ?
       WHERE app_id = ? AND plan = ?`,
      item.label ?? cur.label, duration,
      item.price_cny !== undefined ? item.price_cny : cur.price_cny,
      item.price_display ?? cur.price_display,
      (item.purchasable !== undefined ? item.purchasable : cur.purchasable) ? 1 : 0,
      item.afdian_plan_id !== undefined ? item.afdian_plan_id : cur.afdian_plan_id,
      body.id, item.plan);
  }
  if (withOpsCols) {
    await dbRun(env.DB,
      'UPDATE apps SET latest_version = ?, force_update_message = ? WHERE id = ?',
      body.latest_version ?? existing?.latest_version ?? null,
      body.force_update_message ?? existing?.force_update_message ?? null,
      body.id);
  }
  await audit(env, existing ? 'app_update' : 'app_create', body.id,
    `name=${body.name} status=${body.status ?? existing?.status ?? 'active'}`,
    clientIp(request), nowMs, body.id);
  const app = await getApp(env, body.id);
  return json({ ok: true, app: publicApp(app, await appPlans(env, body.id)),
    ...(withOpsCols ? {} : { warning: 'migration_required_for_version_fields',
      detail: '最新版本/强制更新文案未保存，请先执行 migrations/0004_ops.sql' }) });
}

// ---------- 管理员：激活码 ----------

async function generateCodesBatch(env, nowMs, opts) {
  const batchId = opts.batchId ||
    `b${iso(nowMs).slice(0, 10).replace(/-/g, '')}-${crypto.randomUUID().slice(0, 8)}`;
  const codes = [];
  for (let i = 0; i < opts.count; i++) {
    let inserted = false;
    for (let attempt = 0; attempt < 5 && !inserted; attempt++) {
      const code = generateCode(opts.plan, opts.appId ?? DEFAULT_APP_ID);
      try {
        await insertCode(env, {
          appId: opts.appId ?? DEFAULT_APP_ID,
          id: crypto.randomUUID(),
          codeHash: await hashCode(normalizeCode(code), env.CODE_PEPPER),
          plan: opts.plan,
          durationDays: opts.durationDays ?? planDurationDays(env, opts.plan),
          createdAt: iso(nowMs), batchId,
          channel: opts.channel ?? null, note: opts.note ?? null,
          expiresUnusedAt: opts.expiresUnusedAt ?? null,
          codeLast4: codeLast4(code),
        });
        codes.push(code);
        inserted = true;
      } catch (err) {
        if (!/unique|constraint/i.test(String(err?.message ?? err))) throw err;
      }
    }
    if (!inserted) return null;
  }
  return { codes, batchId };
}

async function handleAdminGenerate(request, env, nowMs, fetchFn, deps) {
  const body = await readJsonBody(request);
  if (!body || !(body.plan in PLANS) ||
      !Number.isInteger(body.count) || body.count < 1 || body.count > 500) {
    return invalidRequest();
  }
  if (body.batch_id != null && !isValidShortText(body.batch_id, 64)) return invalidRequest();
  if (body.channel != null && !isValidShortText(body.channel, 32)) return invalidRequest();
  if (body.note != null && !validOptionalText(body.note, 100)) return invalidRequest();
  let expiresUnusedAt = null;
  if (body.expires_unused_days != null) {
    if (!Number.isInteger(body.expires_unused_days) ||
        body.expires_unused_days < 1 || body.expires_unused_days > 3650) {
      return invalidRequest();
    }
    expiresUnusedAt = iso(nowMs + body.expires_unused_days * DAY_MS);
  } else if (body.expires_unused_at != null) {
    const ms = Date.parse(body.expires_unused_at);
    if (!Number.isFinite(ms)) return invalidRequest();
    expiresUnusedAt = iso(ms);
  }
  let durationDays;
  if (body.duration_days != null) {
    if (!Number.isInteger(body.duration_days) ||
        body.duration_days < 0 || body.duration_days > 36500) return invalidRequest();
    durationDays = body.duration_days;
  }
  const { app, errorResult } = await resolveRequestApp(env, request, body);
  if (errorResult) return json(errorResult.body, errorResult.status);
  if (durationDays == null) {
    const plans = await appPlans(env, app.id);
    durationDays = plans[body.plan]?.duration_days;
  }
  const result = await generateCodesBatch(env, nowMs, {
    plan: body.plan, count: body.count, batchId: body.batch_id, appId: app.id,
    channel: body.channel ?? 'manual', note: body.note?.trim() || null,
    expiresUnusedAt, durationDays,
  });
  if (!result) return json({ ok: false, error: 'generate_failed' }, 500);
  await audit(env, 'generate', result.batchId,
    `app=${app.id} plan=${body.plan} count=${body.count} channel=${body.channel ?? 'manual'}`,
    clientIp(request), nowMs, app.id);
  const noteSaved = !body.note || await hasColumn(env, 'codes', 'note');
  const response = {
    ok: true, codes: result.codes, batch_id: result.batchId, app: app.id,
    plan: body.plan, channel: body.channel ?? 'manual',
    note: body.note?.trim() || null,
    ...(noteSaved ? {} : { warning: 'migration_required_for_note',
      detail: '备注未保存，请先执行 migrations/0004_ops.sql' }),
  };
  // 可选一键补货到爱发电自动随机回复（append 默认；overwrite 需显式传）
  if (body.restock === true) {
    if (env.AFDIAN_AUTO_ISSUE === 'true' && body.confirm_override !== true) {
      response.restock = { ok: false, error: 'auto_issue_conflict' };
    } else {
      const mode = body.restock_mode === 'overwrite' ? 'overwrite' : 'append';
      response.restock = await restockCodes(
        env, fetchFn, nowMs, body.plan, result.codes, mode, deps, app.id);
      if (response.restock.ok) {
        await audit(env, 'restock', result.batchId,
          `app=${app.id} plan=${body.plan} count=${result.codes.length} mode=${mode}`,
          clientIp(request), nowMs, app.id);
      }
    }
  }
  return json(response);
}

async function resolveAdminCodeTarget(env, body) {
  if (typeof body?.id === 'string' && body.id) return getCodeById(env.DB, body.id);
  if (typeof body?.code === 'string' && body.code.length <= MAX_CODE_LEN) {
    const normalized = normalizeCode(body.code);
    if (normalized) return findCodeByPlaintext(env, normalized);
  }
  return null;
}

async function handleAdminRevoke(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || (!body.code && !body.id)) return invalidRequest();
  const row = await resolveAdminCodeTarget(env, body);
  if (!row) return json({ ok: false, error: 'code_not_found' }, 404);
  const reason = isValidShortText(body.reason ?? '', 200) ? body.reason : null;
  await dbRun(env.DB,
    `UPDATE codes SET status = 'revoked', revoked_at = ?, revoked_reason = ?
     WHERE id = ?`, iso(nowMs), reason, row.id);
  await audit(env, 'revoke', row.id,
    `plan=${row.plan} last4=${row.code_last4 ?? ''} batch=${row.batch_id ?? ''}`,
    clientIp(request), nowMs, row.app_id ?? DEFAULT_APP_ID);
  return json({ ok: true, revoked: true, id: row.id });
}

async function handleAdminRevokeBatch(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || !isValidShortText(body.batch_id ?? '', 64)) return invalidRequest();
  const reason = isValidShortText(body.reason ?? '', 200) ? body.reason : null;
  const before = await dbAll(env.DB,
    `SELECT id, status, revoked_at, revoked_reason FROM codes
     WHERE batch_id = ? AND status != 'revoked' LIMIT 500`, body.batch_id);
  const changes = await dbRun(env.DB,
    `UPDATE codes SET status = 'revoked', revoked_at = ?, revoked_reason = ?
     WHERE batch_id = ? AND status != 'revoked'`,
    iso(nowMs), reason, body.batch_id);
  const undo = changes && before.length === changes
    ? await createUndo(env, 'revoke', null, { codes: before }, nowMs) : null;
  await audit(env, 'revoke_batch', body.batch_id, `revoked=${changes}`,
    clientIp(request), nowMs);
  return json({ ok: true, batch_id: body.batch_id, revoked: changes,
    ...(undo ?? {}) });
}

async function handleAdminRevokeIds(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || !Array.isArray(body.ids) || body.ids.length < 1 ||
      body.ids.length > 500 || body.ids.some((id) => typeof id !== 'string' || !id)) {
    return invalidRequest();
  }
  const reason = isValidShortText(body.reason ?? '', 200) ? body.reason : null;
  const uniqIds = [...new Set(body.ids)];
  const before = await dbAll(env.DB,
    `SELECT id, status, revoked_at, revoked_reason FROM codes
     WHERE id IN (${uniqIds.map(() => '?').join(',')}) AND status != 'revoked'`,
    ...uniqIds);
  let revoked = 0;
  for (const id of uniqIds) {
    revoked += await dbRun(env.DB,
      `UPDATE codes SET status = 'revoked', revoked_at = ?, revoked_reason = ?
       WHERE id = ? AND status != 'revoked'`, iso(nowMs), reason, id);
  }
  const undo = revoked
    ? await createUndo(env, 'revoke', null, { codes: before }, nowMs) : null;
  await audit(env, 'revoke_selected', null, `selected=${body.ids.length} revoked=${revoked}`,
    clientIp(request), nowMs);
  return json({ ok: true, selected: body.ids.length, revoked, ...(undo ?? {}) });
}


// ---------- 批量操作撤销（60 秒窗口，快照存 admin_undo，0004 后可用） ----------
const UNDO_WINDOW_MS = 60 * 1000;

async function createUndo(env, action, appId, payload, nowMs) {
  if (!(await hasTable(env, 'admin_undo'))) return null;
  try {
    await dbRun(env.DB, 'DELETE FROM admin_undo WHERE expires_at <= ?', iso(nowMs));
    const id = crypto.randomUUID();
    await dbRun(env.DB,
      `INSERT INTO admin_undo (id, action, app_id, payload, created_at, expires_at)
       VALUES (?, ?, ?, ?, ?, ?)`,
      id, action, appId ?? null, JSON.stringify(payload),
      iso(nowMs), iso(nowMs + UNDO_WINDOW_MS));
    return { undo_id: id, undo_expires_at: iso(nowMs + UNDO_WINDOW_MS),
      undo_window_seconds: UNDO_WINDOW_MS / 1000 };
  } catch { return null; }
}

async function handleAdminUndo(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || !isValidShortText(body.undo_id ?? '', 64)) return invalidRequest();
  if (!(await hasTable(env, 'admin_undo'))) {
    return json({ ok: false, error: 'migration_required',
      detail: '撤销功能需先执行 migrations/0004_ops.sql' }, 409);
  }
  const row = await dbFirst(env.DB,
    'SELECT * FROM admin_undo WHERE id = ?', body.undo_id);
  if (!row) return json({ ok: false, error: 'undo_not_found' }, 404);
  if (row.undone_at) return json({ ok: false, error: 'already_undone' }, 409);
  if (Date.parse(row.expires_at) <= nowMs) {
    return json({ ok: false, error: 'undo_expired' }, 410);
  }
  let payload;
  try { payload = JSON.parse(row.payload); } catch {
    return json({ ok: false, error: 'undo_payload_invalid' }, 500);
  }
  let restored = 0;
  if (row.action === 'revoke') {
    for (const c of payload.codes ?? []) {
      restored += await dbRun(env.DB,
        `UPDATE codes SET status = ?, revoked_at = ?, revoked_reason = ?
         WHERE id = ? AND status = 'revoked'`,
        c.status, c.revoked_at ?? null, c.revoked_reason ?? null, c.id);
    }
  } else if (row.action === 'delete') {
    const withApp = await hasAppsTable(env);
    const withNote = await hasColumn(env, 'codes', 'note');
    for (const c of payload.codes ?? []) {
      const cols = ['id', 'code_hash', 'plan', 'duration_days', 'status',
        'device_id', 'activated_at', 'expires_at', 'created_at', 'order_no',
        'batch_id', 'channel', 'account_id', 'expires_unused_at',
        'transfer_count', 'last_transfer_at', 'code_last4', 'revoked_at',
        'revoked_reason', 'restocked_at'];
      if (withApp) cols.push('app_id');
      if (withNote) cols.push('note');
      try {
        restored += await dbRun(env.DB,
          `INSERT OR IGNORE INTO codes (${cols.join(', ')})
           VALUES (${cols.map(() => '?').join(', ')})`,
          ...cols.map((k) => c[k] ?? (k === 'app_id' ? DEFAULT_APP_ID : null)));
      } catch { /* 单条恢复失败不阻断其余 */ }
    }
    for (const o of payload.order_links ?? []) {
      await dbRun(env.DB,
        `UPDATE orders SET matched_code_id = ?
         WHERE out_trade_no = ? AND matched_code_id IS NULL`,
        o.matched_code_id, o.out_trade_no);
    }
  }
  await dbRun(env.DB, 'UPDATE admin_undo SET undone_at = ? WHERE id = ?',
    iso(nowMs), row.id);
  await audit(env, 'undo', row.id,
    `action=${row.action} restored=${restored}`,
    clientIp(request), nowMs, row.app_id);
  return json({ ok: true, action: row.action, restored });
}

// 删除激活码记录：只有已作废 / 已过期（已激活到期、未用过期）可删，
// 未使用与有效权益不删，防误删（先作废才能删）。真删 codes 行；
// 关联订单保留，matched_code_id 置空，reply_last4 保留后四位快照，
// 订单页仍能显示发出的码后四位。审计只记数量与后四位，不记原文。
const DELETABLE_CODE_SQL = `(status = 'revoked'
  OR (status = 'used' AND expires_at IS NOT NULL AND expires_at <= ?)
  OR (status = 'unused' AND expires_unused_at IS NOT NULL
      AND expires_unused_at <= ?))`;

async function handleAdminDeleteCodes(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || typeof body !== 'object') return invalidRequest();
  const url = new URL(request.url);
  const appFilter = await adminAppFilter(env, url);
  if (appFilter.errorResult) {
    return json(appFilter.errorResult.body, appFilter.errorResult.status);
  }
  const migrated = await hasAppsTable(env);
  const appCond = appFilter.appId && migrated ? ' AND app_id = ?' : '';
  const appParams = appCond ? [appFilter.appId] : [];
  const nowIso = iso(nowMs);
  const cleanup = body.cleanup === true;
  let selected = 0;
  let idCond = '';
  let idParams = [];
  if (!cleanup) {
    if (!Array.isArray(body.ids) || body.ids.length < 1 ||
        body.ids.length > 500 ||
        body.ids.some((id) => typeof id !== 'string' || !id)) {
      return invalidRequest();
    }
    const ids = [...new Set(body.ids)];
    selected = ids.length;
    idCond = ` AND id IN (${ids.map(() => '?').join(',')})`;
    idParams = ids;
  }
  const where = `WHERE ${DELETABLE_CODE_SQL}${appCond}${idCond}`;
  const whereParams = [nowIso, nowIso, ...appParams, ...idParams];
  const rows = await dbAll(env.DB,
    `SELECT * FROM codes ${where}`, ...whereParams);
  const orderLinks = rows.length ? await dbAll(env.DB,
    `SELECT out_trade_no, matched_code_id FROM orders
     WHERE matched_code_id IN (SELECT id FROM codes ${where})`,
    ...whereParams) : [];
  if (rows.length) {
    // 订单保留：先把后四位快照写进 reply_last4，再解除关联
    await dbRun(env.DB,
      `UPDATE orders SET
         reply_last4 = COALESCE(reply_last4,
           (SELECT code_last4 FROM codes WHERE codes.id = orders.matched_code_id)),
         matched_code_id = NULL
       WHERE matched_code_id IN (SELECT id FROM codes ${where})`,
      ...whereParams);
    await dbRun(env.DB,
      `UPDATE orders SET
         reply_last4 = COALESCE(reply_last4,
           (SELECT code_last4 FROM codes
             WHERE codes.order_no = orders.out_trade_no
             ORDER BY codes.created_at ASC LIMIT 1))
       WHERE out_trade_no IN
         (SELECT order_no FROM codes ${where} AND order_no IS NOT NULL)`,
      ...whereParams);
  }
  const deleted = rows.length
    ? await dbRun(env.DB, `DELETE FROM codes ${where}`, ...whereParams)
    : 0;
  const skipped = cleanup ? 0 : selected - deleted;
  const mode = cleanup ? 'cleanup'
    : (body.mode === 'single' || selected === 1 ? 'single' : 'bulk');
  const modeLabel = { single: '单条删除', bulk: '批量删除',
    cleanup: '一键清理' }[mode];
  const statusLabel = (r) => r.status === 'revoked' ? '已作废'
    : r.status === 'used' ? '已过期' : '未用已过期';
  const detailItems = rows.slice(0, 50).map((r) =>
    `****${r.code_last4 ?? '????'}（${PLANS[r.plan]?.label ?? r.plan}，` +
    `${statusLabel(r)}${migrated && !appFilter.appId
      ? `，应用 ${r.app_id ?? DEFAULT_APP_ID}` : ''}）`);
  const rowApps = [...new Set(rows.map((r) => r.app_id ?? DEFAULT_APP_ID))];
  const auditApp = appFilter.appId ??
    (rowApps.length === 1 ? rowApps[0] : null);
  await audit(env, 'delete_codes', auditApp ?? '全部应用',
    `${modeLabel} · 应用 ${auditApp ?? '全部应用'} · 删除 ${deleted} 条` +
    (skipped ? ` · 跳过 ${skipped} 条（未使用/有效权益或已不存在）` : '') +
    (detailItems.length
      ? ` · 明细：${detailItems.join('；')}` +
        (rows.length > 50 ? `；等共 ${rows.length} 条` : '')
      : ''),
    clientIp(request), nowMs, auditApp);
  const undo = deleted && rows.length <= 500
    ? await createUndo(env, 'delete', auditApp,
      { codes: rows, order_links: orderLinks }, nowMs) : null;
  return json({ ok: true, mode,
    selected: cleanup ? deleted : selected, deleted, skipped,
    ...(undo ?? {}) });
}

// 手动延期：已激活的往到期日加天数（已过期从现在起算），未激活的加到码时长。
async function handleAdminExtend(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || (!body.code && !body.id) ||
      !Number.isInteger(body.days) || body.days < 1 || body.days > 3650) {
    return invalidRequest();
  }
  const row = await resolveAdminCodeTarget(env, body);
  if (!row) return json({ ok: false, error: 'code_not_found' }, 404);
  if (row.status === 'revoked') {
    return json({ ok: false, error: 'code_revoked' }, 409);
  }
  let expiresAt = row.expires_at;
  if (row.status === 'used') {
    const base = Math.max(nowMs, Date.parse(row.expires_at) || nowMs);
    expiresAt = iso(base + body.days * DAY_MS);
    await dbRun(env.DB, 'UPDATE codes SET expires_at = ? WHERE id = ?',
      expiresAt, row.id);
  } else {
    await dbRun(env.DB,
      'UPDATE codes SET duration_days = duration_days + ? WHERE id = ?',
      body.days, row.id);
  }
  await audit(env, 'extend', row.id,
    `days=${body.days} plan=${row.plan} last4=${row.code_last4 ?? ''}`,
    clientIp(request), nowMs, row.app_id ?? DEFAULT_APP_ID);
  return json({ ok: true, id: row.id, days: body.days, expires_at: expiresAt });
}

async function handleAdminUnbind(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || (!body.code && !body.id)) return invalidRequest();
  const row = await resolveAdminCodeTarget(env, body);
  if (!row) return json({ ok: false, error: 'code_not_found' }, 404);
  if (row.status !== 'used' || !row.device_id) {
    return json({ ok: false, error: 'not_bound' }, 409);
  }
  await dbRun(env.DB, 'UPDATE codes SET device_id = NULL WHERE id = ?', row.id);
  await audit(env, 'unbind', row.id,
    `plan=${row.plan} last4=${row.code_last4 ?? ''}`, clientIp(request), nowMs);
  return json({ ok: true, unbound: true, id: row.id });
}

function publicCodeRow(row, nowMs) {
  let displayStatus = row.status;
  if (row.status === 'used' && row.expires_at && Date.parse(row.expires_at) <= nowMs) {
    displayStatus = 'expired';
  } else if (row.status === 'unused' && row.expires_unused_at &&
      Date.parse(row.expires_unused_at) <= nowMs) {
    displayStatus = 'expired_unused';
  }
  return {
    id: row.id, app_id: row.app_id ?? DEFAULT_APP_ID,
    hash_prefix: row.code_hash.slice(0, 8),
    code_last4: row.code_last4, plan: row.plan, status: row.status,
    display_status: displayStatus, duration_days: row.duration_days,
    device_id: row.device_id, batch_id: row.batch_id, channel: row.channel,
    note: row.note ?? null,
    order_no: row.order_no, created_at: row.created_at,
    activated_at: row.activated_at, expires_at: row.expires_at,
    expires_unused_at: row.expires_unused_at,
    transfer_count: row.transfer_count ?? 0,
    last_transfer_at: row.last_transfer_at, restocked_at: row.restocked_at,
    revoked_at: row.revoked_at,
  };
}

async function handleAdminCodesList(request, env, nowMs) {
  const url = new URL(request.url);
  const where = [];
  const params = [];
  const appFilter = await adminAppFilter(env, url);
  if (appFilter.errorResult) return json(appFilter.errorResult.body, appFilter.errorResult.status);
  if (appFilter.appId && appFilter.migrated) { where.push('app_id = ?'); params.push(appFilter.appId); }
  const plan = url.searchParams.get('plan');
  if (plan && plan in PLANS) { where.push('plan = ?'); params.push(plan); }
  const status = url.searchParams.get('status');
  if (status === 'expired') {
    where.push(`status = 'used' AND expires_at IS NOT NULL AND expires_at <= ?`);
    params.push(iso(nowMs));
  } else if (['unused', 'used', 'revoked'].includes(status)) {
    where.push('status = ?'); params.push(status);
  }
  const batchId = url.searchParams.get('batch_id');
  if (batchId) { where.push('batch_id = ?'); params.push(batchId.slice(0, 64)); }
  const channel = url.searchParams.get('channel');
  if (channel) { where.push('channel = ?'); params.push(channel.slice(0, 32)); }
  const q = (url.searchParams.get('q') ?? '').trim();
  if (q) {
    // q 匹配后四位 / 设备 / 订单号 / 批次 / 备注（0004 后）
    const withNote = await hasColumn(env, 'codes', 'note');
    where.push('(code_last4 = ? OR device_id LIKE ? OR order_no LIKE ? OR batch_id LIKE ?' +
      (withNote ? ' OR note LIKE ?' : '') + ')');
    params.push(q.toUpperCase().slice(-4), `%${q}%`, `%${q}%`, `%${q}%`,
      ...(withNote ? [`%${q}%`] : []));
  }
  const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';
  const totalRow = await dbFirst(env.DB,
    `SELECT COUNT(*) AS n FROM codes ${whereSql}`, ...params);
  const rows = await dbAll(env.DB,
    `SELECT * FROM codes ${whereSql} ORDER BY created_at DESC LIMIT ? OFFSET ?`,
    ...params, parseLimit(url), parseOffset(url));
  return json({
    ok: true, total: totalRow?.n ?? 0,
    codes: rows.map((r) => publicCodeRow(r, nowMs)),
  });
}

async function handleAdminEntitlements(request, env, nowMs) {
  const url = new URL(request.url);
  const rawType = url.searchParams.get('type');
  const type = rawType === 'last4' ? 'last4' : rawType === 'list' ? 'list' : 'device';
  const q = (url.searchParams.get('q') ?? '').trim();
  if (type !== 'list' && (!q || q.length > 128)) return invalidRequest();
  const appFilter = await adminAppFilter(env, url);
  if (appFilter.errorResult) return json(appFilter.errorResult.body, appFilter.errorResult.status);
  const appCond = appFilter.appId && appFilter.migrated ? ' AND app_id = ?' : '';
  const appParams = appCond ? [appFilter.appId] : [];
  let rows;
  if (type === 'list') {
    const filter = url.searchParams.get('filter') ?? 'expiring';
    const cond = filter === 'expired'
      ? `status = 'used' AND expires_at IS NOT NULL AND expires_at <= ?`
      : filter === 'active'
        ? `status = 'used' AND device_id IS NOT NULL AND expires_at > ?`
        : `status = 'used' AND device_id IS NOT NULL AND expires_at > ?
           AND expires_at <= ?`;
    const timeParams = filter === 'expiring'
      ? [iso(nowMs), iso(nowMs + 7 * DAY_MS)] : [iso(nowMs)];
    rows = await dbAll(env.DB,
      `SELECT * FROM codes WHERE ${cond}${appCond}
       ORDER BY expires_at ASC LIMIT 100`, ...timeParams, ...appParams);
  } else if (type === 'last4') {
    rows = await dbAll(env.DB,
      `SELECT * FROM codes WHERE code_last4 = ?${appCond} ORDER BY created_at DESC LIMIT 100`,
      q.toUpperCase().slice(-4), ...appParams);
  } else {
    rows = await dbAll(env.DB,
      `SELECT * FROM codes WHERE device_id = ?${appCond} ORDER BY expires_at DESC LIMIT 100`,
      q, ...appParams);
  }
  const legacy = await dbFirst(env.DB,
    'SELECT COUNT(*) AS n FROM codes WHERE code_last4 IS NULL');
  return json({
    ok: true, type, q,
    results: rows.map((r) => publicCodeRow(r, nowMs)),
    legacy_without_last4: legacy?.n ?? 0,
  });
}

function csvEscape(v) {
  const s = v == null ? '' : String(v);
  return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}

async function handleAdminExport(request, env, nowMs) {
  const url = new URL(request.url);
  const limit = parseLimit(url, 5000, 10000);
  const appFilter = await adminAppFilter(env, url);
  if (appFilter.errorResult) return json(appFilter.errorResult.body, appFilter.errorResult.status);
  const migrated = await hasAppsTable(env);
  const where = appFilter.appId && migrated ? 'WHERE app_id = ?' : '';
  const rows = await dbAll(env.DB,
    `SELECT id, ${migrated ? 'app_id,' : ''} code_hash, code_last4, plan, status,
       batch_id, channel, device_id, created_at, activated_at, expires_at,
       order_no, transfer_count, restocked_at
     FROM codes ${where} ORDER BY created_at DESC LIMIT ?`,
    ...(where ? [appFilter.appId, limit] : [limit]));
  const header = ['id', 'app_id', 'hash_prefix', 'code_last4', 'plan', 'status',
    'batch_id', 'channel', 'device_id', 'created_at', 'activated_at',
    'expires_at', 'order_no', 'transfer_count', 'restocked_at'];
  const lines = [header.join(',')];
  for (const r of rows) {
    lines.push([r.id, r.app_id ?? DEFAULT_APP_ID, r.code_hash.slice(0, 8),
      r.code_last4, r.plan, r.status, r.batch_id, r.channel, r.device_id,
      r.created_at, r.activated_at, r.expires_at, r.order_no,
      r.transfer_count, r.restocked_at].map(csvEscape).join(','));
  }
  await audit(env, 'export', null, `rows=${rows.length}`, clientIp(request), nowMs, appFilter.appId);
  return new Response(lines.join('\n'), {
    headers: {
      'content-type': 'text/csv; charset=utf-8',
      'content-disposition': 'attachment; filename="todays-codes.csv"',
    },
  });
}

// ---------- 管理员：统计 / 收入 / 订单 / 同步 / 补货 / 审计 ----------

async function handleAdminStats(request, env, nowMs) {
  const url = new URL(request.url);
  const appFilter = await adminAppFilter(env, url);
  if (appFilter.errorResult) return json(appFilter.errorResult.body, appFilter.errorResult.status);
  const migrated = await hasAppsTable(env);
  const codeApp = appFilter.appId && migrated ? 'app_id = ?' : null;
  const codeParams = codeApp ? [appFilter.appId] : [];
  const cw = (extra) => {
    const parts = [codeApp, extra].filter(Boolean);
    return parts.length ? `WHERE ${parts.join(' AND ')}` : '';
  };
  const threshold = Math.max(0, envInt(env, 'LOW_STOCK_THRESHOLD', 20));
  const feeRate = Math.min(0.5, Math.max(0,
    Number(env.AFDIAN_FEE_RATE) || 0.06));
  const nowIso = iso(nowMs);

  const codeRows = await dbAll(env.DB,
    `SELECT plan, status, COUNT(*) AS n FROM codes ${cw()} GROUP BY plan, status`,
    ...codeParams);
  const byPlan = {};
  for (const plan of Object.keys(PLANS)) {
    byPlan[plan] = { unused: 0, used: 0, revoked: 0 };
  }
  const byStatus = { unused: 0, used: 0, revoked: 0 };
  let total = 0;
  for (const r of codeRows) {
    if (byPlan[r.plan] && r.status in byStatus) {
      byPlan[r.plan][r.status] = r.n;
      byStatus[r.status] += r.n;
      total += r.n;
    }
  }
  const batchRows = await dbAll(env.DB,
    `SELECT COALESCE(batch_id, '(无批次)') AS batch_id, plan, status, COUNT(*) AS n
     FROM codes ${cw()} GROUP BY batch_id, plan, status ORDER BY batch_id DESC LIMIT 200`,
    ...codeParams);
  const channelRows = await dbAll(env.DB,
    `SELECT COALESCE(channel, '(未标记)') AS channel, status, COUNT(*) AS n
     FROM codes ${cw()} GROUP BY channel, status`, ...codeParams);

  const activeRow = await dbFirst(env.DB,
    `SELECT COUNT(*) AS n FROM codes ${cw(`status = 'used' AND device_id IS NOT NULL
       AND expires_at > ?`)}`, ...codeParams, nowIso);
  const expiredRow = await dbFirst(env.DB,
    `SELECT COUNT(*) AS n FROM codes ${cw(`status = 'used'
       AND expires_at IS NOT NULL AND expires_at <= ?`)}`, ...codeParams, nowIso);
  // 激活率分母口径：已发到买家手里的码 = 已关联订单的码 + 已激活的码（去重）
  const issuedRow = await dbFirst(env.DB,
    `SELECT COUNT(*) AS n FROM codes
     ${cw('(order_no IS NOT NULL OR status = \'used\')')}`, ...codeParams);
  const issued = issuedRow?.n ?? 0;
  const activationRate = issued > 0 ? byStatus.used / issued : null;

  // 库存：爱发电侧待发估算 = 已补货(append)但未关联订单的未用码；
  // 本地未上架 = 未补货的未用码。同步滞后时待发估算会偏高，仅作参考。
  const inventoryRows = await dbAll(env.DB,
    `SELECT plan,
       SUM(CASE WHEN restocked_at IS NOT NULL AND order_no IS NULL THEN 1 ELSE 0 END) AS afdian_pending,
       SUM(CASE WHEN restocked_at IS NULL THEN 1 ELSE 0 END) AS local_unlisted
     FROM codes ${cw(`status = 'unused'`)} GROUP BY plan`, ...codeParams);
  const inventory = {};
  for (const plan of Object.keys(PLANS)) {
    inventory[plan] = { unused: byPlan[plan].unused, afdian_pending: 0, local_unlisted: 0 };
  }
  for (const r of inventoryRows) {
    if (inventory[r.plan]) {
      inventory[r.plan].afdian_pending = r.afdian_pending ?? 0;
      inventory[r.plan].local_unlisted = r.local_unlisted ?? 0;
    }
  }
  const lowStock = ['monthly', 'yearly'].filter(
    (plan) => byPlan[plan].unused < threshold);

  // 趋势：近 30 天（Asia/Shanghai 日期）激活数 / 订单数 / 收入
  const trendDays = [];
  for (let i = 29; i >= 0; i--) {
    trendDays.push({ date: shanghaiDateKey(nowMs - i * DAY_MS),
      activations: 0, orders: 0, revenue_cny: 0 });
  }
  const trendByDate = new Map(trendDays.map((d) => [d.date, d]));
  const activationRows = await dbAll(env.DB,
    `SELECT activated_at FROM codes ${cw(`activated_at IS NOT NULL
       AND activated_at >= ?`)}`, ...codeParams, iso(nowMs - 31 * DAY_MS));
  for (const r of activationRows) {
    const day = trendByDate.get(shanghaiDateKey(Date.parse(r.activated_at)));
    if (day) day.activations++;
  }

  // 收入：按订单 total_amount 毛额汇总；月/年拆分按内部 plan 映射，
  // 不按金额猜（未知方案单独归 unknown）。到手/可提现为按手续费率的估算。
  const orderRows = await dbAll(env.DB,
    `SELECT plan_id, total_amount, order_time, created_at${migrated ? ', app_id' : ''}
     FROM orders ${appFilter.appId && migrated ? 'WHERE app_id = ?' : ''}`,
    ...(appFilter.appId && migrated ? [appFilter.appId] : []));
  const todayKey = shanghaiDateKey(nowMs);
  const monthKey = todayKey.slice(0, 7);
  const revenue = {
    currency: 'CNY', fee_rate: feeRate, order_count: orderRows.length,
    gross_total_cny: 0, gross_today_cny: 0, gross_month_cny: 0,
    orders_today: 0, orders_month: 0, avg_order_cny: 0,
    by_plan: {}, net_estimate_total_cny: 0,
    withdrawable_estimate_cny: 0, pending_current_month_estimate_cny: 0,
    note: '毛额为已收款订单合计；到手/可提现按手续费率估算，非确切余额。' +
      '爱发电逐月结算：当月收入下月 1 日进余额，可提现估算只含本月之前的订单。',
  };
  let grossCents = 0, todayCents = 0, monthCents = 0;
  let withdrawableCents = 0, pendingCents = 0;
  const byPlanCents = {};
  for (const o of orderRows) {
    const cents = amountToCents(o.total_amount);
    const timeMs = Date.parse(o.order_time ?? o.created_at);
    const dateKey = Number.isFinite(timeMs) ? shanghaiDateKey(timeMs) : null;
    grossCents += cents;
    const plan = planForAfdianPlanId(env, o.plan_id) ?? 'unknown';
    byPlanCents[plan] = (byPlanCents[plan] ?? 0) + cents;
    if (dateKey === todayKey) { todayCents += cents; revenue.orders_today++; }
    if (dateKey && dateKey.slice(0, 7) === monthKey) {
      monthCents += cents; revenue.orders_month++;
      pendingCents += cents;
    } else if (dateKey && dateKey.slice(0, 7) < monthKey) {
      withdrawableCents += cents;
    }
    const day = dateKey ? trendByDate.get(dateKey) : null;
    if (day) { day.orders++; day.revenue_cny += cents / 100; }
  }
  revenue.gross_total_cny = centsToYuan(grossCents);
  revenue.gross_today_cny = centsToYuan(todayCents);
  revenue.gross_month_cny = centsToYuan(monthCents);
  revenue.avg_order_cny = orderRows.length
    ? centsToYuan(grossCents / orderRows.length) : 0;
  revenue.by_plan = Object.fromEntries(
    Object.entries(byPlanCents).map(([p, c]) => [p, centsToYuan(c)]));
  revenue.net_estimate_total_cny = centsToYuan(grossCents * (1 - feeRate));
  revenue.withdrawable_estimate_cny =
    centsToYuan(withdrawableCents * (1 - feeRate));
  revenue.pending_current_month_estimate_cny =
    centsToYuan(pendingCents * (1 - feeRate));
  for (const d of trendDays) d.revenue_cny = Math.round(d.revenue_cny * 100) / 100;
  const sumTrend = (days, key) =>
    trendDays.slice(-days).reduce((acc, d) => acc + d[key], 0);

  const expiringRow = await dbFirst(env.DB,
    `SELECT COUNT(*) AS n FROM codes ${cw(`status = 'used' AND device_id IS NOT NULL
       AND expires_at > ? AND expires_at <= ?`)}`,
    ...codeParams, nowIso, iso(nowMs + 7 * DAY_MS));
  const unactivatedOrdersRow = await dbFirst(env.DB,
    `SELECT COUNT(*) AS n FROM orders o JOIN codes c
       ON c.id = COALESCE(o.matched_code_id,
         (SELECT id FROM codes WHERE order_no = o.out_trade_no LIMIT 1))
     WHERE c.status = 'unused'${appFilter.appId && migrated ? ' AND o.app_id = ?' : ''}`,
    ...(appFilter.appId && migrated ? [appFilter.appId] : []));
  // 周期对比：今日/昨日、近7天/前7天、本月/上月（上海日期，订单收入与激活数）
  const actByDate = {};
  for (const r of await dbAll(env.DB,
    `SELECT activated_at FROM codes ${cw(`activated_at IS NOT NULL AND activated_at >= ?`)}`,
    ...codeParams, iso(nowMs - 62 * DAY_MS))) {
    const k = shanghaiDateKey(Date.parse(r.activated_at));
    actByDate[k] = (actByDate[k] ?? 0) + 1;
  }
  const revByDate = {};
  const ordByDate = {};
  for (const o of orderRows) {
    const t = Date.parse(o.order_time ?? o.created_at);
    if (!Number.isFinite(t)) continue;
    const k = shanghaiDateKey(t);
    revByDate[k] = (revByDate[k] ?? 0) + amountToCents(o.total_amount);
    ordByDate[k] = (ordByDate[k] ?? 0) + 1;
  }
  const dateKeysBack = (from, to) => {
    const keys = [];
    for (let i = from; i <= to; i++) keys.push(shanghaiDateKey(nowMs - i * DAY_MS));
    return keys;
  };
  const periodOf = (keys) => ({
    revenue_cny: centsToYuan(keys.reduce((a, k) => a + (revByDate[k] ?? 0), 0)),
    orders: keys.reduce((a, k) => a + (ordByDate[k] ?? 0), 0),
    activations: keys.reduce((a, k) => a + (actByDate[k] ?? 0), 0),
  });
  const prevMonthKey = shanghaiDateKey(nowMs - 32 * DAY_MS).slice(0, 7) === monthKey
    ? shanghaiDateKey(nowMs - 62 * DAY_MS).slice(0, 7)
    : shanghaiDateKey(nowMs - 32 * DAY_MS).slice(0, 7);
  const monthKeys = Object.keys(revByDate).concat(Object.keys(actByDate));
  const periods = {
    today: periodOf(dateKeysBack(0, 0)),
    yesterday: periodOf(dateKeysBack(1, 1)),
    last_7d: periodOf(dateKeysBack(0, 6)),
    prev_7d: periodOf(dateKeysBack(7, 13)),
    this_month: periodOf([...new Set(monthKeys.filter((k) => k.slice(0, 7) === monthKey))]),
    prev_month: periodOf([...new Set(monthKeys.filter((k) => k.slice(0, 7) === prevMonthKey))]),
  };
  const activityRows = await dbAll(env.DB,
    `SELECT action, target, detail, created_at${migrated ? ', app_id' : ''}
     FROM audit_log ${appFilter.appId && migrated ? 'WHERE app_id = ?' : ''}
     ORDER BY id DESC LIMIT 8`,
    ...(appFilter.appId && migrated ? [appFilter.appId] : []));
  const syncRow = await dbFirst(env.DB, 'SELECT * FROM sync_state WHERE id = 1');
  const recentOrders = await queryOrders(env, nowMs, { limit: 5, appId: appFilter.appId });

  // 库存预警中心：按应用×可购买套餐看未用库存，低于阈值集中提醒；
  // 待处理事项汇总低库存、未激活订单、将到期、同步失败。
  const inventoryByApp = [];
  if (migrated) {
    const invRows = await dbAll(env.DB,
      `SELECT app_id, plan, COUNT(*) AS unused FROM codes
       WHERE status = 'unused' GROUP BY app_id, plan`);
    const invMap = new Map(invRows.map((r) =>
      [`${r.app_id}:${r.plan}`, r.unused]));
    for (const app of await listApps(env)) {
      if (appFilter.appId && app.id !== appFilter.appId) continue;
      if (app.status === 'disabled') continue;
      const plans = await appPlans(env, app.id);
      for (const plan of ['monthly', 'yearly']) {
        if (!plans[plan]?.purchasable) continue;
        const unused = invMap.get(`${app.id}:${plan}`) ?? 0;
        inventoryByApp.push({ app_id: app.id, app_name: app.name, plan,
          unused, threshold, low: unused < threshold });
      }
    }
  }
  const alerts = [];
  for (const inv of inventoryByApp.filter((x) => x.low)) {
    alerts.push({ type: 'low_stock', level: 'warn', app_id: inv.app_id,
      plan: inv.plan,
      text: `${inv.app_name} ${PLANS[inv.plan]?.label ?? inv.plan}库存不足：` +
        `未用码仅 ${inv.unused} 个（阈值 ${threshold}），请尽快补码。` });
  }
  if ((unactivatedOrdersRow?.n ?? 0) > 0) {
    alerts.push({ type: 'unactivated_orders', level: 'info',
      count: unactivatedOrdersRow.n,
      text: `有 ${unactivatedOrdersRow.n} 笔订单已发码未激活，可到订单页筛选查看。` });
  }
  if ((expiringRow?.n ?? 0) > 0) {
    alerts.push({ type: 'expiring_7d', level: 'info', count: expiringRow.n,
      text: `有 ${expiringRow.n} 个权益 7 天内到期，可到权益页生成续费码提醒用户。` });
  }
  if (syncRow?.last_error) {
    alerts.push({ type: 'sync_failed', level: 'bad',
      text: `上次爱发电同步失败：${syncRow.last_error}` });
  }
  if (!afdianConfigured(env)) {
    alerts.push({ type: 'afdian_not_configured', level: 'bad',
      text: '未配置爱发电凭据，订单同步与补货不可用。' });
  }

  return json({
    ok: true, server_time: nowIso, app: appFilter.appId ?? 'all',
    total, by_status: byStatus, by_plan: byPlan,
    by_batch: batchRows, by_channel: channelRows,
    overview: {
      activated: byStatus.used, unactivated: byStatus.unused,
      expired: expiredRow?.n ?? 0, revoked: byStatus.revoked,
      active_entitlements: activeRow?.n ?? 0,
      issued, activation_rate: activationRate,
      expiring_7d: expiringRow?.n ?? 0,
      unactivated_orders: unactivatedOrdersRow?.n ?? 0,
      activation_rate_note: '已激活 / 已发码（已关联订单或已激活的码）',
    },
    inventory, low_stock_threshold: threshold, low_stock: lowStock,
    trends: {
      days: trendDays,
      last_7d: { activations: sumTrend(7, 'activations'), orders: sumTrend(7, 'orders') },
      last_30d: { activations: sumTrend(30, 'activations'), orders: sumTrend(30, 'orders') },
    },
    revenue,
    orders: orderRows.length,
    afdian: {
      configured: afdianConfigured(env),
      auto_issue: env.AFDIAN_AUTO_ISSUE === 'true',
      sync: syncRow ? {
        last_started_at: syncRow.last_started_at,
        last_success_at: syncRow.last_success_at,
        last_error: syncRow.last_error,
        last_result: syncRow.last_result
          ? JSON.parse(syncRow.last_result) : null,
      } : null,
    },
    recent_orders: recentOrders,
    inventory_by_app: inventoryByApp,
    alerts,
    revenue_detail: await (async () => {
      const devRows = await dbAll(env.DB,
        `SELECT device_id, COUNT(*) AS n,
           SUM(CASE WHEN expires_at IS NOT NULL AND expires_at <= ? THEN 1 ELSE 0 END) AS expired_n,
           SUM(CASE WHEN expires_at > ? THEN 1 ELSE 0 END) AS active_n
         FROM codes ${cw(`status = 'used' AND device_id IS NOT NULL`)}
         GROUP BY device_id`, nowIso, nowIso, ...codeParams);
      const buyers = devRows.length;
      const repeat = devRows.filter((d) => d.n >= 2).length;
      const expiredDevs = devRows.filter((d) => d.expired_n > 0);
      const renewed = expiredDevs.filter((d) => d.active_n > 0).length;
      return {
        avg_order_cny: revenue.avg_order_cny,
        repeat_device_rate: buyers ? repeat / buyers : null,
        repeat_devices: repeat, buyer_devices: buyers,
        expiry_renewal_rate: expiredDevs.length
          ? renewed / expiredDevs.length : null,
        expired_devices: expiredDevs.length, renewed_devices: renewed,
        plan_ranking: Object.entries(revenue.by_plan)
          .map(([plan, amount]) => ({ plan, amount_cny: amount }))
          .sort((a, b) => b.amount_cny - a.amount_cny),
        note: '续费率为激活过 2 个及以上码的设备占比；到期续费转化为过期设备中当前仍有有效权益的占比。',
      };
    })(),
    periods,
    funnel: { generated: total, issued, activated: byStatus.used,
      active: activeRow?.n ?? 0 },
    recent_activity: activityRows,
  });
}

// 订单列表（带关联码状态）；filter: all|unmatched|unactivated|activated
async function queryOrders(env, nowMs, { q = '', filter = 'all', plan = '', limit = 100, offset = 0, appId = null }) {
  const where = [];
  const params = [];
  if (q) {
    where.push('(o.out_trade_no LIKE ? OR o.buyer_name LIKE ? OR o.user_id LIKE ?)');
    params.push(`%${q}%`, `%${q}%`, `%${q}%`);
  }
  if (filter === 'unmatched') {
    where.push('c.id IS NULL');
  } else if (filter === 'unactivated') {
    where.push(`c.id IS NOT NULL AND c.status = 'unused'`);
  } else if (filter === 'activated') {
    where.push(`c.status = 'used'`);
  }
  if (plan && plan in PLANS) {
    where.push('c.plan = ?'); params.push(plan);
  }
  if (filter === 'refunded') {
    where.push(`EXISTS (SELECT 1 FROM audit_log a WHERE a.action = 'order_refund'
      AND a.target = o.out_trade_no)`);
  }
  if (appId && await hasAppsTable(env)) {
    where.push('o.app_id = ?'); params.push(appId);
  }
  const rows = await dbAll(env.DB,
    `SELECT o.out_trade_no, o.plan_id, o.total_amount, o.user_id,
       o.custom_order_id, o.created_at, o.buyer_name, o.plan_title, o.month,
       o.order_time, o.matched_code_id, o.reply_last4, o.source,
       ${await hasAppsTable(env) ? 'o.app_id,' : ''}
       c.id AS code_id, c.plan AS code_plan, c.status AS code_status,
       c.code_last4, c.device_id, c.expires_at, c.activated_at,
       EXISTS (SELECT 1 FROM audit_log a WHERE a.action = 'order_refund'
         AND a.target = o.out_trade_no) AS refunded
     FROM orders o
     LEFT JOIN codes c ON c.id = COALESCE(o.matched_code_id,
       (SELECT id FROM codes WHERE order_no = o.out_trade_no
        ORDER BY created_at ASC LIMIT 1))
     ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
     ORDER BY COALESCE(o.order_time, o.created_at) DESC LIMIT ? OFFSET ?`,
    ...params, limit, offset);
  return rows.map((r) => ({
    out_trade_no: r.out_trade_no, app_id: r.app_id ?? DEFAULT_APP_ID,
    plan_id: r.plan_id,
    internal_plan: planForAfdianPlanId(env, r.plan_id),
    total_amount: r.total_amount, user_id: r.user_id,
    buyer_name: r.buyer_name, plan_title: r.plan_title, month: r.month,
    order_time: r.order_time ?? r.created_at, created_at: r.created_at,
    source: r.source,
    matched: !!r.code_id,
    code_last4: r.code_last4 ?? r.reply_last4 ?? null,
    code_plan: r.code_plan,
    code_status: r.code_status,
    activated: r.code_status === 'used',
    device_id: r.device_id, expires_at: r.expires_at,
    activated_at: r.activated_at, refunded: !!r.refunded,
  }));
}

async function handleAdminOrders(request, env, nowMs) {
  const url = new URL(request.url);
  const appFilter = await adminAppFilter(env, url);
  if (appFilter.errorResult) return json(appFilter.errorResult.body, appFilter.errorResult.status);
  const orders = await queryOrders(env, nowMs, {
    q: (url.searchParams.get('q') ?? '').slice(0, 128),
    filter: url.searchParams.get('filter') ?? 'all',
    plan: url.searchParams.get('plan') ?? '',
    limit: parseLimit(url), offset: parseOffset(url), appId: appFilter.appId,
  });
  const feeRate = Math.min(0.5, Math.max(0, Number(env.AFDIAN_FEE_RATE) || 0.06));
  const grossCents = orders.reduce((a, o) => a + amountToCents(o.total_amount), 0);
  return json({ ok: true, orders, total: orders.length, summary: {
    count: orders.length, gross_cny: centsToYuan(grossCents),
    fee_estimate_cny: centsToYuan(grossCents * feeRate),
    net_estimate_cny: centsToYuan(grossCents * (1 - feeRate)),
    unactivated: orders.filter((o) => o.matched && !o.activated && !o.refunded).length,
    refunded: orders.filter((o) => o.refunded).length,
  } });
}

async function handleAdminSync(request, env, nowMs, fetchFn, deps) {
  const body = await readJsonBody(request).catch(() => null);
  const pages = Number.isInteger(body?.pages) ? body.pages : undefined;
  const result = await syncAfdian(env, fetchFn, nowMs, { pages, deps });
  await audit(env, 'sync', null,
    result.ok
      ? `fetched=${result.fetched} inserted=${result.inserted} matched=${result.matched}`
      : `error=${result.error}`,
    clientIp(request), nowMs);
  if (!result.ok) {
    const status = result.error === 'afdian_not_configured' ? 400 : 502;
    return json({ ok: false, ...result }, status);
  }
  return json(result);
}

async function handleAdminRestock(request, env, nowMs, fetchFn, deps) {
  const body = await readJsonBody(request);
  if (!body || !(body.plan in PLANS) || !Array.isArray(body.codes) ||
      body.codes.length < 1 || body.codes.length > 500 ||
      body.codes.some((c) => typeof c !== 'string' || c.length > MAX_CODE_LEN)) {
    return invalidRequest();
  }
  if (body.confirm !== true) {
    return json({ ok: false, error: 'confirm_required' }, 400);
  }
  if (env.AFDIAN_AUTO_ISSUE === 'true' && body.confirm_override !== true) {
    return json({ ok: false, error: 'auto_issue_conflict' }, 409);
  }
  const { app, errorResult } = await resolveRequestApp(env, request, body);
  if (errorResult) return json(errorResult.body, errorResult.status);
  const mode = body.mode === 'overwrite' ? 'overwrite' : 'append';
  const result = await restockCodes(env, fetchFn, nowMs, body.plan, body.codes, mode, deps, app.id);
  if (result.ok) {
    await audit(env, 'restock', null,
      `app=${app.id} plan=${body.plan} count=${result.restocked} mode=${mode}`,
      clientIp(request), nowMs, app.id);
    return json(result);
  }
  const status = result.error === 'afdian_not_configured' ||
    result.error === 'afdian_plan_not_configured' ? 400 : 502;
  return json(result, status);
}

async function handleAdminSponsors(request, env, nowMs, fetchFn, deps) {
  if (!afdianConfigured(env)) {
    return json({ ok: false, error: 'afdian_not_configured' }, 400);
  }
  const url = new URL(request.url);
  const page = Math.max(1, Number(url.searchParams.get('page')) || 1);
  const res = await afdianApi(env, 'query-sponsor',
    { page, per_page: 20 }, fetchFn, nowMs, deps);
  if (!res.ok) return json({ ok: false, error: res.error, detail: res.detail }, 502);
  const list = Array.isArray(res.data?.list) ? res.data.list : [];
  return json({
    ok: true,
    total_count: res.data?.total_count ?? list.length,
    sponsors: list.map((s) => ({
      user_id: s?.user?.user_id ?? null,
      name: s?.user?.name ?? null,
      all_sum_amount: s?.all_sum_amount ?? null,
      current_plan: s?.current_plan?.name ?? null,
      last_pay_time: s?.last_pay_time ?? null,
    })),
  });
}

async function handleAdminAudit(request, env) {
  const url = new URL(request.url);
  const appFilter = await adminAppFilter(env, url);
  if (appFilter.errorResult) return json(appFilter.errorResult.body, appFilter.errorResult.status);
  const migrated = await hasAppsTable(env);
  const usersMigrated = await hasAdminUsersTable(env);
  const where = [];
  const params = [];
  if (appFilter.appId && migrated) { where.push('app_id = ?'); params.push(appFilter.appId); }
  const action = (url.searchParams.get('action') ?? '').trim();
  if (action) { where.push('action = ?'); params.push(action.slice(0, 64)); }
  const q = (url.searchParams.get('q') ?? '').trim();
  if (q) {
    where.push('(target LIKE ? OR detail LIKE ? OR action LIKE ?)');
    params.push(`%${q}%`, `%${q}%`, `%${q}%`);
  }
  const rows = await dbAll(env.DB,
    `SELECT id, action, target, detail, ip, created_at${migrated ? ', app_id' : ''}${usersMigrated ? ', actor' : ''}
     FROM audit_log ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
     ORDER BY id DESC LIMIT ? OFFSET ?`,
    ...params, parseLimit(url), parseOffset(url));
  const actions = await dbAll(env.DB,
    'SELECT action, COUNT(*) AS n FROM audit_log GROUP BY action ORDER BY n DESC');
  const totalRow = await dbFirst(env.DB,
    `SELECT COUNT(*) AS n FROM audit_log ${where.length ? `WHERE ${where.join(' AND ')}` : ''}`,
    ...params);
  return json({ ok: true, audit: rows, actions, total: totalRow?.n ?? rows.length });
}

// 订单退款标记：不改表结构，用审计记录标记/取消，列表用 EXISTS 读取。
async function handleAdminOrderRefund(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || !isValidShortText(body.out_trade_no ?? '', 128)) return invalidRequest();
  const order = await dbFirst(env.DB,
    'SELECT out_trade_no FROM orders WHERE out_trade_no = ?', body.out_trade_no);
  if (!order) return json({ ok: false, error: 'order_not_found' }, 404);
  if (body.refunded === false) {
    await dbRun(env.DB,
      `DELETE FROM audit_log WHERE action = 'order_refund' AND target = ?`,
      body.out_trade_no);
    await audit(env, 'order_refund_cancel', body.out_trade_no, null,
      clientIp(request), nowMs);
    return json({ ok: true, refunded: false });
  }
  const exists = await dbFirst(env.DB,
    `SELECT id FROM audit_log WHERE action = 'order_refund' AND target = ?`,
    body.out_trade_no);
  if (!exists) {
    await audit(env, 'order_refund', body.out_trade_no,
      isValidShortText(body.note ?? '', 200) ? body.note : null,
      clientIp(request), nowMs);
  }
  return json({ ok: true, refunded: true });
}

async function handleAdminSystem(env, nowMs) {
  const migrated = await hasAppsTable(env);
  const count = async (table) => {
    try {
      const r = await dbFirst(env.DB, `SELECT COUNT(*) AS n FROM ${table}`);
      return r?.n ?? 0;
    } catch { return null; }
  };
  const syncRow = await dbFirst(env.DB, 'SELECT * FROM sync_state WHERE id = 1')
    .catch(() => null);
  return json({ ok: true, server_time: iso(nowMs), migrated,
    tables: { codes: await count('codes'), orders: await count('orders'),
      apps: migrated ? await count('apps') : null,
      audit_log: await count('audit_log'), attempts: await count('attempts') },
    afdian: { configured: afdianConfigured(env),
      auto_issue: env.AFDIAN_AUTO_ISSUE === 'true',
      sync: syncRow ? { last_started_at: syncRow.last_started_at,
        last_success_at: syncRow.last_success_at,
        last_error: syncRow.last_error } : null },
    cron: '每小时第 17 分钟同步爱发电订单',
    low_stock_threshold: Math.max(0, envInt(env, 'LOW_STOCK_THRESHOLD', 20)),
  });
}

// 全量备份 JSON（不含任何 secret；激活码只含哈希，无法还原原文）。
async function handleAdminBackup(request, env, nowMs) {
  const migrated = await hasAppsTable(env);
  const dump = async (sql) => { try { return await dbAll(env.DB, sql); } catch { return []; } };
  const data = {
    exported_at: iso(nowMs), migrated,
    apps: migrated ? await dump(
      'SELECT id, name, package_name, platform, afdian_url, announcement, min_app_version, status, created_at, updated_at FROM apps') : [],
    app_plans: migrated ? await dump('SELECT * FROM app_plans') : [],
    codes: await dump('SELECT * FROM codes'),
    orders: await dump(
      'SELECT out_trade_no, plan_id, total_amount, user_id, custom_order_id, buyer_name, plan_title, month, order_time, matched_code_id, reply_last4, source, created_at, updated_at' +
      (migrated ? ', app_id' : '') + ' FROM orders'),
    audit_log: await dump('SELECT * FROM audit_log ORDER BY id DESC LIMIT 5000'),
    sync_state: await dump('SELECT * FROM sync_state'),
  };
  await audit(env, 'backup_export', null,
    `codes=${data.codes.length} orders=${data.orders.length}`,
    clientIp(request), nowMs);
  return new Response(JSON.stringify(data, null, 2), {
    headers: { 'content-type': 'application/json; charset=utf-8',
      'content-disposition': 'attachment; filename="license-backup.json"' },
  });
}


// ---------- 设备视图 / 到期运营 / 报表 / 自测 ----------

function deviceFlags(d) {
  const flags = [];
  if ((d.transfer_count ?? 0) >= 3) flags.push('转移频繁');
  if ((d.codes ?? 0) >= 5) flags.push('多码激活');
  if ((d.apps ?? 0) >= 3) flags.push('多应用');
  return flags;
}

async function handleAdminDevices(request, env, nowMs) {
  const url = new URL(request.url);
  const appFilter = await adminAppFilter(env, url);
  if (appFilter.errorResult) return json(appFilter.errorResult.body, appFilter.errorResult.status);
  const migrated = await hasAppsTable(env);
  const where = ['device_id IS NOT NULL'];
  const params = [];
  if (appFilter.appId && migrated) { where.push('app_id = ?'); params.push(appFilter.appId); }
  const q = (url.searchParams.get('q') ?? '').trim();
  if (q) { where.push('device_id LIKE ?'); params.push(`%${q.slice(0, 128)}%`); }
  const onlyFlagged = url.searchParams.get('flagged') === '1';
  const rows = await dbAll(env.DB,
    `SELECT device_id,
       COUNT(*) AS codes,
       ${migrated ? 'COUNT(DISTINCT app_id)' : '1'} AS apps,
       SUM(CASE WHEN status = 'used' AND expires_at > ? THEN 1 ELSE 0 END) AS active,
       SUM(CASE WHEN status = 'used' AND expires_at IS NOT NULL AND expires_at <= ? THEN 1 ELSE 0 END) AS expired,
       SUM(transfer_count) AS transfer_count,
       MAX(expires_at) AS latest_expires_at,
       MAX(activated_at) AS last_activated_at
     FROM codes WHERE ${where.join(' AND ')}
     GROUP BY device_id
     ORDER BY last_activated_at DESC LIMIT ? OFFSET ?`,
    iso(nowMs), iso(nowMs), ...params,
    parseLimit(url), parseOffset(url));
  let devices = rows.map((r) => ({ ...r, flags: deviceFlags(r) }));
  if (onlyFlagged) devices = devices.filter((d) => d.flags.length);
  const totalRow = await dbFirst(env.DB,
    `SELECT COUNT(DISTINCT device_id) AS n FROM codes WHERE ${where.join(' AND ')}`,
    ...params);
  return json({ ok: true, devices, total: totalRow?.n ?? devices.length });
}

async function handleAdminDeviceDetail(request, env, nowMs) {
  const url = new URL(request.url);
  const deviceId = (url.searchParams.get('device_id') ?? '').trim();
  if (!deviceId || deviceId.length > 128) return invalidRequest();
  const rows = await dbAll(env.DB,
    `SELECT * FROM codes WHERE device_id = ?
     ORDER BY expires_at DESC LIMIT 200`, deviceId);
  const summary = {
    codes: rows.length,
    apps: [...new Set(rows.map((r) => r.app_id ?? DEFAULT_APP_ID))],
    active: rows.filter((r) => r.status === 'used' &&
      Date.parse(r.expires_at) > nowMs).length,
    transfer_count: rows.reduce((a, r) => a + (r.transfer_count ?? 0), 0),
  };
  summary.flags = deviceFlags({ codes: summary.codes,
    apps: summary.apps.length, transfer_count: summary.transfer_count });
  return json({ ok: true, device_id: deviceId, summary,
    results: rows.map((r) => publicCodeRow(r, nowMs)) });
}

async function handleAdminExpiry(request, env, nowMs) {
  const url = new URL(request.url);
  const appFilter = await adminAppFilter(env, url);
  if (appFilter.errorResult) return json(appFilter.errorResult.body, appFilter.errorResult.status);
  const migrated = await hasAppsTable(env);
  const appCond = appFilter.appId && migrated ? ' AND app_id = ?' : '';
  const appParams = appCond ? [appFilter.appId] : [];
  const days = [7, 30].includes(Number(url.searchParams.get('days')))
    ? Number(url.searchParams.get('days')) : 7;
  const expiring = await dbAll(env.DB,
    `SELECT * FROM codes WHERE status = 'used' AND device_id IS NOT NULL
       AND expires_at > ? AND expires_at <= ?${appCond}
     ORDER BY expires_at ASC LIMIT 200`,
    iso(nowMs), iso(nowMs + days * DAY_MS), ...appParams);
  // 已过期未续费：该设备在同应用没有更新的有效权益
  const expired = await dbAll(env.DB,
    `SELECT * FROM codes c WHERE c.status = 'used'
       AND c.expires_at IS NOT NULL AND c.expires_at <= ?
       ${migrated ? 'AND (? IS NULL OR c.app_id = ?)' : ''}
       AND NOT EXISTS (SELECT 1 FROM codes c2
         WHERE c2.device_id = c.device_id AND c2.status = 'used'
           AND c2.expires_at > ?
           ${migrated ? 'AND c2.app_id = c.app_id' : ''})
     ORDER BY c.expires_at DESC LIMIT 200`,
    iso(nowMs),
    ...(migrated ? [appFilter.appId, appFilter.appId] : []),
    iso(nowMs));
  return json({ ok: true, days,
    expiring: expiring.map((r) => publicCodeRow(r, nowMs)),
    expired_unrenewed: expired.map((r) => publicCodeRow(r, nowMs)) });
}

async function handleAdminRenewalCode(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || !isValidShortText(body.code_id ?? '', 64)) return invalidRequest();
  const row = await getCodeById(env.DB, body.code_id);
  if (!row) return json({ ok: false, error: 'code_not_found' }, 404);
  const appId = row.app_id ?? DEFAULT_APP_ID;
  const app = await getApp(env, appId);
  const plans = await appPlans(env, appId);
  const result = await generateCodesBatch(env, nowMs, {
    plan: row.plan, count: 1, appId, channel: 'renewal',
    note: '续费提醒', durationDays: plans[row.plan]?.duration_days,
  });
  if (!result) return json({ ok: false, error: 'generate_failed' }, 500);
  const code = result.codes[0];
  const expiryText = row.expires_at
    ? row.expires_at.slice(0, 10) : '近期';
  const message = `你好，你的 ${app?.name ?? appId} ${PLANS[row.plan]?.label ?? row.plan}` +
    `将于 ${expiryText} 到期。续费激活码：${code}` +
    `，在软件订阅页输入激活码即可续费。` +
    (app?.afdian_url ? `也可以在这里购买：${app.afdian_url}` : '');
  await audit(env, 'renewal_code', row.id,
    `app=${appId} plan=${row.plan} last4=${row.code_last4 ?? ''}`,
    clientIp(request), nowMs, appId);
  return json({ ok: true, code, batch_id: result.batchId,
    app: appId, plan: row.plan, message });
}

async function handleAdminMonthlyReport(request, env, nowMs) {
  const url = new URL(request.url);
  const appFilter = await adminAppFilter(env, url);
  if (appFilter.errorResult) return json(appFilter.errorResult.body, appFilter.errorResult.status);
  const month = url.searchParams.get('month') ??
    shanghaiDateKey(nowMs).slice(0, 7);
  if (!/^\d{4}-\d{2}$/.test(month)) return invalidRequest();
  const migrated = await hasAppsTable(env);
  const feeRate = Math.min(0.5, Math.max(0, Number(env.AFDIAN_FEE_RATE) || 0.06));
  const orderRows = await dbAll(env.DB,
    `SELECT out_trade_no, total_amount, order_time, created_at${migrated ? ', app_id' : ''}
     FROM orders ${appFilter.appId && migrated ? 'WHERE app_id = ?' : ''}`,
    ...(appFilter.appId && migrated ? [appFilter.appId] : []));
  const refundedSet = new Set((await dbAll(env.DB,
    `SELECT target FROM audit_log WHERE action = 'order_refund'`))
    .map((r) => r.target));
  const codeRows = await dbAll(env.DB,
    `SELECT created_at, activated_at${migrated ? ', app_id' : ''} FROM codes
     ${appFilter.appId && migrated ? 'WHERE app_id = ?' : ''}`,
    ...(appFilter.appId && migrated ? [appFilter.appId] : []));
  const byApp = new Map();
  const bucket = (appId) => {
    if (!byApp.has(appId)) {
      byApp.set(appId, { month, app_id: appId, orders: 0, gross_cents: 0,
        refunds: 0, activations: 0, codes_generated: 0 });
    }
    return byApp.get(appId);
  };
  for (const o of orderRows) {
    const t = Date.parse(o.order_time ?? o.created_at);
    if (!Number.isFinite(t) || shanghaiDateKey(t).slice(0, 7) !== month) continue;
    const b = bucket(o.app_id ?? DEFAULT_APP_ID);
    b.orders++;
    b.gross_cents += amountToCents(o.total_amount);
    if (refundedSet.has(o.out_trade_no)) b.refunds++;
  }
  for (const c of codeRows) {
    const b = bucket(c.app_id ?? DEFAULT_APP_ID);
    if (c.created_at && shanghaiDateKey(Date.parse(c.created_at)).slice(0, 7) === month) {
      b.codes_generated++;
    }
    if (c.activated_at &&
        shanghaiDateKey(Date.parse(c.activated_at)).slice(0, 7) === month) {
      b.activations++;
    }
  }
  const header = ['month', 'app_id', 'orders', 'gross_cny', 'fee_estimate_cny',
    'net_estimate_cny', 'refunds', 'activations', 'codes_generated'];
  const lines = [header.join(',')];
  for (const b of [...byApp.values()].sort((a, b2) => a.app_id.localeCompare(b2.app_id))) {
    lines.push([b.month, b.app_id, b.orders, centsToYuan(b.gross_cents),
      centsToYuan(b.gross_cents * feeRate),
      centsToYuan(b.gross_cents * (1 - feeRate)),
      b.refunds, b.activations, b.codes_generated].map(csvEscape).join(','));
  }
  await audit(env, 'monthly_report', month,
    `app=${appFilter.appId ?? 'all'} rows=${lines.length - 1}`,
    clientIp(request), nowMs, appFilter.appId);
  return new Response(lines.join('\n'), {
    headers: { 'content-type': 'text/csv; charset=utf-8',
      'content-disposition': `attachment; filename="monthly-report-${month}.csv"` },
  });
}

async function handleAdminSelftest(request, env, nowMs) {
  const body = await readJsonBody(request).catch(() => null);
  const { app, errorResult } = await resolveRequestApp(env, request, body ?? {});
  if (errorResult) return json(errorResult.body, errorResult.status);
  const checks = [];
  const run = async (name, fn) => {
    const start = Date.now();
    try {
      const detail = await fn();
      checks.push({ name, ok: true, ms: Date.now() - start, detail });
    } catch (err) {
      checks.push({ name, ok: false, ms: Date.now() - start,
        detail: String(err?.message ?? err).slice(0, 200) });
    }
  };
  await run('数据库连接', async () => {
    const r = await dbFirst(env.DB, 'SELECT COUNT(*) AS n FROM codes');
    return `激活码表可读，共 ${r?.n ?? 0} 条`;
  });
  await run('应用与套餐配置', async () => {
    const plans = await appPlans(env, app.id);
    const purchasable = Object.values(plans).filter((x) => x.purchasable);
    if (!purchasable.length) throw new Error('没有可购买套餐');
    return `${app.name}，可购买套餐 ${purchasable.length} 个`;
  });
  await run('激活校验（测试码，不消耗真实码）', async () => {
    const testCode = generateCode('monthly', app.id);
    const normalized = normalizeCode(testCode);
    if (!normalized || codePlanChar(normalized) !== 'M') {
      throw new Error('测试码格式校验失败');
    }
    const existing = await findCodeByPlaintext(env, normalized);
    if (existing) throw new Error('测试码与已有码冲突（极小概率，重试即可）');
    return '码格式、哈希与查库路径正常，未写入任何数据';
  });
  await run('密钥配置', async () => {
    const missing = ['ADMIN_SECRET', 'TOKEN_SECRET', 'CODE_PEPPER']
      .filter((k) => !env[k]);
    if (missing.length) throw new Error(`缺少 ${missing.join('、')}`);
    return '三个密钥均已配置（不显示值）';
  });
  await run('爱发电同步状态', async () => {
    if (!afdianConfigured(env)) return '未配置凭据，同步与补货不可用（不影响激活）';
    const syncRow = await dbFirst(env.DB,
      'SELECT * FROM sync_state WHERE id = 1').catch(() => null);
    if (syncRow?.last_error) throw new Error(`上次同步失败：${syncRow.last_error}`);
    return syncRow?.last_success_at
      ? `上次同步成功 ${syncRow.last_success_at}` : '已配置，尚未同步过';
  });
  await run('迁移状态', async () => {
    const parts = [];
    parts.push(await hasAppsTable(env) ? '多应用表已建' : '多应用表未建（执行 0003）');
    parts.push(await hasColumn(env, 'codes', 'note')
      ? '备注/撤销表已建' : '备注/撤销未迁移（执行 0004）');
    parts.push(await hasAdminUsersTable(env)
      ? '多用户/2FA 表已建' : '多用户未迁移（执行 0005，口令登录仍可用）');
    return parts.join('；');
  });
  const ok = checks.every((c) => c.ok);
  await audit(env, 'selftest', app.id,
    `ok=${ok} checks=${checks.map((c) => `${c.name}:${c.ok ? 'ok' : 'fail'}`).join(',')}`,
    clientIp(request), nowMs, app.id);
  return json({ ok, app: app.id, server_time: iso(nowMs), checks });
}


// ---------- 导入 / 登录历史 / 同步日志 / 数据清理 ----------

async function handleAdminImportCodes(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || typeof body.text !== 'string' || body.text.length > 200000) {
    return invalidRequest();
  }
  if (body.plan != null && !(body.plan in PLANS)) return invalidRequest();
  if (body.note != null && !validOptionalText(body.note, 100)) return invalidRequest();
  const { app, errorResult } = await resolveRequestApp(env, request, body);
  if (errorResult) return json(errorResult.body, errorResult.status);
  const plans = await appPlans(env, app.id);
  const lines = body.text.split(/\r?\n/).map((s) => s.trim()).filter(Boolean);
  if (!lines.length || lines.length > 1000) return invalidRequest();
  const batchId = `import-${iso(nowMs).slice(0, 10).replace(/-/g, '')}-` +
    crypto.randomUUID().slice(0, 8);
  let imported = 0;
  const duplicates = [];
  const invalid = [];
  const seen = new Set();
  for (const line of lines) {
    const extracted = extractCode(line);
    const normalized = extracted ? normalizeCode(extracted) : null;
    if (!normalized) { invalid.push(line.slice(0, 64)); continue; }
    if (seen.has(normalized)) { duplicates.push(codeLast4(normalized)); continue; }
    seen.add(normalized);
    let plan = body.plan;
    if (!plan) {
      const ch = codePlanChar(normalized);
      plan = Object.keys(PLANS).find((k) => PLANS[k].prefix === ch);
    }
    if (!plan) { invalid.push(line.slice(0, 64)); continue; }
    const existing = await findCodeByPlaintext(env, normalized);
    if (existing) { duplicates.push(codeLast4(normalized)); continue; }
    try {
      await insertCode(env, {
        appId: app.id, id: crypto.randomUUID(),
        codeHash: await hashCode(normalized, env.CODE_PEPPER),
        plan, durationDays: plans[plan]?.duration_days ??
          planDurationDays(env, plan),
        createdAt: iso(nowMs), batchId, channel: 'import',
        note: body.note?.trim() || null,
        codeLast4: codeLast4(normalized),
      });
      imported++;
    } catch (err) {
      if (/unique|constraint/i.test(String(err?.message ?? err))) {
        duplicates.push(codeLast4(normalized));
      } else throw err;
    }
  }
  await audit(env, 'import_codes', batchId,
    `app=${app.id} imported=${imported} duplicates=${duplicates.length} invalid=${invalid.length}`,
    clientIp(request), nowMs, app.id);
  return json({ ok: true, batch_id: batchId, app: app.id, imported,
    duplicates: duplicates.length, duplicate_last4: duplicates.slice(0, 50),
    invalid: invalid.length, invalid_lines: invalid.slice(0, 20) });
}

async function handleAdminLoginHistory(request, env, nowMs, auth) {
  const migrated = await hasAppsTable(env);
  const usersMigrated = await hasAdminUsersTable(env);
  const rows = await dbAll(env.DB,
    `SELECT action, ip, created_at${migrated ? ', app_id' : ''}${usersMigrated ? ', actor' : ''}
     FROM audit_log
     WHERE action IN ('login_success', 'login_failed', 'login_rate_limited',
       'login_recovery_code', 'logout')
     ORDER BY id DESC LIMIT 50`);
  const failRow = await dbFirst(env.DB,
    `SELECT COUNT(*) AS n FROM attempts
     WHERE key LIKE 'ip:%' AND created_at > ?`,
    nowMs - RATE_LIMIT_WINDOW_MS);
  const recentFails = failRow?.n ?? 0;
  let users2fa = [];
  if (usersMigrated) {
    const all = await dbAll(env.DB,
      'SELECT * FROM admin_users ORDER BY created_at ASC, username ASC');
    const visible = auth?.role === 'owner' ? all
      : all.filter((u) => u.id === auth?.userId);
    users2fa = visible.map((u) => ({ username: u.username, role: u.role,
      status: u.status, totp_enabled: !!u.totp_enabled,
      last_login_at: u.last_login_at ?? null }));
  }
  return json({ ok: true, migrated: usersMigrated, users_2fa: users2fa,
    history: rows.map((r) => ({ action: r.action, ip: r.ip,
      actor: r.actor ?? null, created_at: r.created_at,
      result: r.action === 'login_success' ? '成功'
        : r.action === 'login_recovery_code' ? '恢复码登录'
        : r.action === 'logout' ? '退出'
        : r.action === 'login_rate_limited' ? '被锁定拦截' : '失败' })),
    lock: { window_minutes: RATE_LIMIT_WINDOW_MS / 60000,
      max_failures: RATE_LIMIT_MAX_FAILURES,
      recent_ip_failures: recentFails,
      note: '同一 IP 或账号 10 分钟内失败 10 次后锁定，锁定期内正确凭据也会被拒。' } });
}

async function handleAdminSyncLog(request, env, nowMs) {
  const syncRow = await dbFirst(env.DB,
    'SELECT * FROM sync_state WHERE id = 1').catch(() => null);
  const rows = await dbAll(env.DB,
    `SELECT action, detail, created_at FROM audit_log
     WHERE action IN ('sync', 'restock') ORDER BY id DESC LIMIT 30`);
  return json({ ok: true,
    configured: afdianConfigured(env),
    state: syncRow ? { last_started_at: syncRow.last_started_at,
      last_success_at: syncRow.last_success_at,
      last_error: syncRow.last_error,
      last_result: syncRow.last_result
        ? JSON.parse(syncRow.last_result) : null } : null,
    log: rows });
}

async function autoArchiveEnabled(env) {
  try {
    const row = await dbFirst(env.DB,
      `SELECT detail FROM audit_log WHERE action = 'setting_auto_archive'
       ORDER BY id DESC LIMIT 1`);
    return row?.detail === 'on';
  } catch { return false; }
}

async function archiveExpiredCodes(env, nowMs, olderDays = 90) {
  const cutoff = iso(nowMs - olderDays * DAY_MS);
  const rows = await dbAll(env.DB,
    `SELECT id FROM codes WHERE
       (status = 'revoked' AND revoked_at IS NOT NULL AND revoked_at <= ?)
       OR (status = 'used' AND expires_at IS NOT NULL AND expires_at <= ?)
       OR (status = 'unused' AND expires_unused_at IS NOT NULL
           AND expires_unused_at <= ?)
     LIMIT 1000`, cutoff, cutoff, cutoff);
  if (!rows.length) return 0;
  const ids = rows.map((r) => r.id);
  const ph = ids.map(() => '?').join(',');
  await dbRun(env.DB,
    `UPDATE orders SET matched_code_id = NULL
     WHERE matched_code_id IN (${ph})`, ...ids);
  return dbRun(env.DB, `DELETE FROM codes WHERE id IN (${ph})`, ...ids);
}

async function handleAdminMaintenance(request, env, nowMs) {
  if (request.method === 'GET') {
    return json({ ok: true, auto_archive: await autoArchiveEnabled(env) });
  }
  const body = await readJsonBody(request);
  if (!body || typeof body !== 'object') return invalidRequest();
  const result = { ok: true };
  if (typeof body.auto_archive === 'boolean') {
    await audit(env, 'setting_auto_archive', null,
      body.auto_archive ? 'on' : 'off', clientIp(request), nowMs);
    result.auto_archive = body.auto_archive;
  }
  if (body.cleanup_audit_days != null) {
    const days = body.cleanup_audit_days;
    if (!Number.isInteger(days) || days < 7 || days > 3650) {
      return invalidRequest();
    }
    result.audit_deleted = await dbRun(env.DB,
      `DELETE FROM audit_log WHERE created_at <= ?
       AND action != 'setting_auto_archive'`,
      iso(nowMs - days * DAY_MS));
    await audit(env, 'cleanup_audit', null,
      `keep_days=${days} deleted=${result.audit_deleted}`,
      clientIp(request), nowMs);
  }
  if (body.archive_now === true) {
    result.archived = await archiveExpiredCodes(env, nowMs, 90);
    await audit(env, 'archive_expired', null,
      `archived=${result.archived} older_than_days=90`,
      clientIp(request), nowMs);
  }
  result.auto_archive = await autoArchiveEnabled(env);
  return json(result);
}

// ---------- 管理员网页（/admin，自包含 HTML/CSS/JS，无外部 CDN） ----------

const ADMIN_CSS = `
:root{color-scheme:light dark;--bg:#fafafa;--surface:#ffffff;--sidebar:#fafafa;--text:#171717;--muted:#737373;--faint:#a3a3a3;--primary:#171717;--on-primary:#ffffff;--accent:#007AFF;--border:#e5e5e5;--divider:#f0f0f0;--hover:#f5f5f5;--selected:#ededed;--input-bg:#ffffff;--input-border:#d4d4d4;--green:#15803d;--orange:#b45309;--red:#b91c1c;--shadow:0 1px 2px rgba(0,0,0,.04)}
@media (prefers-color-scheme:dark){:root{--bg:#0a0a0a;--surface:#171717;--sidebar:#111111;--text:#fafafa;--muted:#a3a3a3;--faint:#737373;--primary:#fafafa;--on-primary:#171717;--accent:#60a5fa;--border:#262626;--divider:#1f1f1f;--hover:#1c1c1c;--selected:#262626;--input-bg:#171717;--input-border:#333333;--green:#4ade80;--orange:#fbbf24;--red:#f87171;--shadow:none}}
*{box-sizing:border-box}
html{-webkit-text-size-adjust:100%}
body{margin:0;font-family:-apple-system,BlinkMacSystemFont,"Segoe UI","PingFang SC","Microsoft YaHei",sans-serif;background:var(--bg);color:var(--text);font-size:14px;line-height:1.5;font-feature-settings:"tnum" 1}
a{color:var(--accent)}
.layout{display:flex;align-items:stretch;min-height:100vh}
.content{flex:1;min-width:0;display:flex;flex-direction:column}
aside.sidebar{width:232px;flex:none;position:sticky;top:0;height:100vh;height:100dvh;overflow-y:auto;background:var(--sidebar);border-right:1px solid var(--border);padding:16px 12px;display:flex;flex-direction:column;z-index:40}
.brand{display:flex;align-items:center;gap:9px;height:32px;font-size:13px;font-weight:600;padding:0 8px;margin-bottom:8px}
.brand-mark{width:16px;height:16px;border-radius:4px;background:var(--primary);color:var(--on-primary);display:flex;align-items:center;justify-content:center;flex:none}
.brand-mark svg{width:11px;height:11px}
.side-group{font-size:11px;font-weight:500;color:var(--faint);letter-spacing:.06em;margin:20px 8px 6px}
.brand + .side-group{margin-top:12px}
nav.tabs.side-nav{display:flex;flex-direction:column;gap:1px}
nav.tabs.side-nav button{width:100%;height:32px;border-radius:6px;background:transparent;color:#404040;border:0;font-size:13px;font-weight:400;padding:0 8px;justify-content:flex-start;text-align:left;gap:9px}
@media (prefers-color-scheme:dark){nav.tabs.side-nav button{color:#d4d4d4}}
nav.tabs.side-nav button:hover{background:var(--hover)}
nav.tabs.side-nav button.on{background:var(--selected);color:var(--text);font-weight:500}
nav.tabs.side-nav button svg{width:16px;height:16px;flex:none;color:var(--muted)}
nav.tabs.side-nav button.on svg{color:var(--text)}
.sidebar-foot{margin-top:auto;padding-top:12px;border-top:1px solid var(--divider)}
.sidebar-foot button{width:100%;height:32px;border-radius:6px;background:transparent;color:#404040;border:0;font-size:13px;font-weight:400;padding:0 8px;justify-content:flex-start;text-align:left;gap:9px}
@media (prefers-color-scheme:dark){.sidebar-foot button{color:#d4d4d4}}
.sidebar-foot button:hover{background:var(--hover);opacity:1}
.sidebar-foot button svg{width:16px;height:16px;flex:none;color:var(--muted)}
.scrim{display:none}
header.topbar{position:sticky;top:0;z-index:20;background:var(--surface);border-bottom:1px solid var(--border)}
.topbar-inner{height:52px;padding:0 24px;display:flex;align-items:center;gap:12px}
.crumb{font-size:13px;color:var(--muted);display:flex;align-items:center;gap:8px;white-space:nowrap}
.crumb .sep{color:var(--faint)}
.topbar-title{font-size:13px;font-weight:500;color:var(--text)}
.topbar-spacer{flex:1}
.global-search{width:260px}
.global-search input{height:32px;font-size:13px;background:var(--bg)}
.burger{display:none;width:32px;height:32px;min-height:32px;padding:0;background:transparent;color:var(--text);border:1px solid var(--border);border-radius:6px;font-size:15px;flex:none}
main{width:100%;max-width:1200px;margin:0 auto;padding:28px 32px 64px}
.page-head{margin:0 0 24px}
.page-title{font-size:20px;font-weight:600;line-height:1.3;margin:0;letter-spacing:-.01em}
.page-sub{color:var(--muted);font-size:13px;margin:3px 0 0}
.group-title{font-size:13px;font-weight:600;color:var(--text);margin:32px 0 10px}
.group-title:first-child{margin-top:0}
.card{background:var(--surface);border:1px solid var(--border);border-radius:8px;padding:20px;margin-bottom:16px;box-shadow:var(--shadow)}
.card.flush{padding:0;overflow:hidden}
.card h2{font-size:15px;font-weight:600;margin:0 0 2px}
.card .card-sub{color:var(--muted);font-size:13px;margin:0 0 14px}
.grid{display:grid;grid-template-columns:repeat(2,1fr);gap:20px 24px}
@media (min-width:900px){.grid{grid-template-columns:repeat(4,1fr)}}
.stat{min-width:0}
.stat .t{color:var(--muted);font-size:12px;font-weight:500;margin-bottom:4px}
.stat .n{font-size:22px;font-weight:600;line-height:1.25;letter-spacing:-.01em;word-break:break-all}
.stat.hero .n{font-size:26px}
.warn,.bad,.okbox{border-radius:6px;padding:10px 14px;margin-bottom:12px;font-size:13px;border:1px solid}
.warn{background:#fffbeb;border-color:#fde68a;color:#92400e}
.bad{background:#fef2f2;border-color:#fecaca;color:#991b1b}
.okbox{background:#f0fdf4;border-color:#bbf7d0;color:#166534}
@media (prefers-color-scheme:dark){.warn{background:#292008;border-color:#713f12;color:#fde68a}.bad{background:#2a0a0a;border-color:#7f1d1d;color:#fecaca}.okbox{background:#052e16;border-color:#14532d;color:#bbf7d0}}
button{appearance:none;background:var(--primary);color:var(--on-primary);border:1px solid var(--primary);border-radius:6px;height:36px;padding:0 14px;font-size:13px;font-weight:500;font-family:inherit;cursor:pointer;display:inline-flex;align-items:center;justify-content:center;gap:6px;white-space:nowrap}
button:hover{opacity:.88}
button:disabled{opacity:.4;cursor:default}
button.ghost{background:var(--surface);color:var(--text);border-color:var(--input-border)}
button.ghost:hover{background:var(--hover);opacity:1}
button.danger{background:var(--surface);color:var(--red);border-color:var(--input-border)}
button.danger:hover{background:#fef2f2;opacity:1}
button.small{height:30px;padding:0 10px;font-size:12px}
input,select,textarea{width:100%;height:36px;padding:0 10px;border:1px solid var(--input-border);border-radius:6px;font-size:13px;font-family:inherit;background:var(--input-bg);color:var(--text);outline:none}
textarea{height:auto;padding:10px}
input:focus,select:focus,textarea:focus{border-color:var(--text);box-shadow:0 0 0 3px rgba(0,0,0,.07)}
@media (prefers-color-scheme:dark){input:focus,select:focus,textarea:focus{box-shadow:0 0 0 3px rgba(255,255,255,.12)}}
input::placeholder,textarea::placeholder{color:var(--faint)}
input[type=checkbox]{width:15px;height:15px;accent-color:var(--primary);flex:none;margin:0;padding:0}
label{display:block;font-size:12px;font-weight:500;color:#525252;margin:0 0 6px}
@media (prefers-color-scheme:dark){label{color:#d4d4d4}}
.field{margin-bottom:14px}
.fields{display:grid;grid-template-columns:1fr;gap:0 16px}
@media (min-width:640px){.fields{grid-template-columns:1fr 1fr}}
@media (min-width:1100px){.fields-3{grid-template-columns:repeat(3,1fr)}}
.check-row{display:flex;align-items:center;gap:10px;min-height:44px;padding:8px 0;cursor:pointer}
.check-row .cr-text{flex:1;min-width:0}
.check-row .cr-title{font-size:13px;font-weight:500}
.check-row .cr-sub{font-size:12px;color:var(--muted)}
.seg{display:inline-flex;gap:0;border:1px solid var(--input-border);border-radius:6px;padding:2px;background:var(--surface)}
.seg button{height:26px;border-radius:4px;background:transparent;color:var(--muted);font-size:12px;font-weight:400;padding:0 12px;border:0}
.seg button:hover{background:var(--hover);opacity:1}
.seg button.on{background:var(--selected);color:var(--text);font-weight:500}
.tbl-wrap{overflow-x:auto}
table.tbl{width:100%;border-collapse:collapse;font-size:13px;min-width:640px}
table.tbl th{text-align:left;font-size:12px;font-weight:500;color:var(--muted);padding:9px 14px;border-bottom:1px solid var(--border);white-space:nowrap;background:var(--surface)}
table.tbl td{padding:10px 14px;border-bottom:1px solid var(--divider);vertical-align:middle;color:#262626}
@media (prefers-color-scheme:dark){table.tbl td{color:#e5e5e5}}
table.tbl tbody tr:hover{background:var(--hover)}
table.tbl tbody tr:last-child td{border-bottom:0}
table.tbl .num{text-align:right;font-variant-numeric:tabular-nums}
table.tbl th.num{text-align:right}
table.tbl .sub{display:block;font-size:12px;color:var(--muted);margin-top:1px}
table.tbl .acts{white-space:nowrap;text-align:right}
table.tbl .acts button{margin-left:6px}
.mono{font-family:ui-monospace,SFMono-Regular,Menlo,Consolas,monospace;font-size:12px}
.srow{display:flex;align-items:center;gap:12px;min-height:48px;padding:10px 20px;border-bottom:1px solid var(--divider)}
.srow:last-child{border-bottom:0}
.card:not(.flush) .srow{padding-left:0;padding-right:0}
.icon-box{width:28px;height:28px;border-radius:6px;background:var(--hover);color:#525252;display:flex;align-items:center;justify-content:center;font-size:12px;font-weight:500;flex:none}
.srow .sr-main{flex:1;min-width:0}
.srow .sr-title{font-size:13px;font-weight:500;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.srow .sr-sub{font-size:12px;color:var(--muted);word-break:break-all}
.srow .sr-value{font-size:13px;color:var(--muted);text-align:right;flex:none}
.srow .sr-value b{color:var(--text);font-weight:600}
.item{padding:12px 20px;border-bottom:1px solid var(--divider)}
.item:last-child{border-bottom:0}
.item-top{display:flex;align-items:center;gap:10px}
.item-title{flex:1;min-width:0;font-size:13px;font-weight:500;word-break:break-all}
.item-sub{font-size:12px;color:var(--muted);margin-top:2px;word-break:break-all}
.item-actions{display:flex;gap:8px;margin-top:10px;flex-wrap:wrap}
.tag{display:inline-block;padding:1px 7px;border-radius:4px;font-size:11px;font-weight:500;line-height:1.6;background:var(--hover);color:#525252;border:1px solid var(--border);white-space:nowrap;flex:none}
.tag.green{background:#f0fdf4;color:#15803d;border-color:#bbf7d0}
.tag.red{background:#fef2f2;color:#b91c1c;border-color:#fecaca}
.tag.orange{background:#fffbeb;color:#b45309;border-color:#fde68a}
.tag.gray{background:var(--hover);color:var(--muted)}
@media (prefers-color-scheme:dark){.tag{color:#d4d4d4}.tag.green{background:#052e16;border-color:#14532d}.tag.red{background:#2a0a0a;border-color:#7f1d1d}.tag.orange{background:#292008;border-color:#713f12}}
.empty{text-align:center;padding:40px 16px;color:var(--muted);font-size:13px}
.empty .empty-icon{display:none}
.empty p{margin:0}
.legend,.chart-legend{display:flex;gap:16px;flex-wrap:wrap;font-size:12px;color:var(--muted);margin:10px 0 0}
.legend .dot,.chart-legend .dot{display:inline-block;width:8px;height:8px;border-radius:2px;margin-right:6px}
.muted{color:var(--muted);font-size:12px;line-height:1.6}
.row{display:flex;gap:10px;flex-wrap:wrap;align-items:center}
.row>*{flex:1;min-width:140px}
.row button{flex:1 1 auto}
textarea.codes{font-family:ui-monospace,SFMono-Regular,Menlo,monospace;font-size:13px;height:180px;line-height:1.7}
.count-line{font-size:12px;color:var(--muted);padding:12px 20px;border-bottom:1px solid var(--divider)}
.bulk-bar{display:none;align-items:center;gap:8px;flex-wrap:wrap;padding:10px 20px;border-bottom:1px solid var(--divider);background:var(--bg)}
.bulk-bar.show{display:flex}
.bulk-bar .bulk-n{font-size:12px;color:var(--muted);margin-right:auto}
.code-check{width:15px;height:15px}
.app-picker{position:relative}
.app-picker-btn{width:100%;height:32px;background:transparent;color:#404040;border:0;border-radius:6px;padding:0 8px;justify-content:flex-start;text-align:left;gap:9px;font-size:13px;font-weight:400}
@media (prefers-color-scheme:dark){.app-picker-btn{color:#d4d4d4}}
.app-picker-btn:hover{background:var(--hover);opacity:1}
.app-picker:has(.app-panel.open) .app-picker-btn{background:var(--selected)}
.app-picker-btn .ap-icon{width:16px;height:16px;flex:none;display:flex;align-items:center;justify-content:center;color:var(--muted)}
.app-picker-btn .ap-icon svg{width:16px;height:16px}
.app-picker-btn .ap-main{flex:1;min-width:0;display:flex;align-items:baseline;gap:6px}
.app-picker-btn .ap-name{font-size:13px;font-weight:400;line-height:1.35;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.app-picker-btn .ap-sub{font-size:11px;color:var(--faint);font-weight:400;line-height:1.35;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.app-picker-btn .ap-chev{color:var(--faint);flex:none;display:flex;align-items:center}
.app-picker-btn .ap-chev svg{width:14px;height:14px}
.app-panel{display:none;position:absolute;left:0;right:0;top:calc(100% + 6px);background:var(--surface);border:1px solid var(--border);border-radius:8px;box-shadow:0 8px 24px rgba(0,0,0,.10);padding:8px;z-index:60}
.app-panel.open{display:block}
.app-panel input{margin-bottom:8px}
.app-list{max-height:320px;overflow-y:auto}
.app-opt{display:flex;align-items:center;gap:10px;width:100%;height:auto;min-height:40px;background:transparent;color:var(--text);border:0;border-radius:6px;padding:6px 8px;text-align:left;justify-content:flex-start}
.app-opt:hover{background:var(--hover);opacity:1}
.app-opt.on{background:var(--selected)}
.app-opt .ao-main{flex:1;min-width:0}
.app-opt .ao-name{display:block;font-size:13px;font-weight:500;line-height:1.35;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.app-opt .ao-slug{display:block;font-size:11px;color:var(--muted);font-weight:400;line-height:1.35}
.app-empty{padding:20px 12px;text-align:center;color:var(--muted);font-size:13px}
.chart-wrap{width:100%;overflow:hidden}
.chart-wrap svg{display:block;width:100%;height:auto}
.donut-row{display:flex;align-items:center;gap:24px;flex-wrap:wrap}
.donut-row svg{flex:none}
.donut-legend{flex:1;min-width:180px}
.donut-legend .dl-row{display:flex;align-items:center;gap:8px;padding:7px 0;border-bottom:1px solid var(--divider);font-size:13px}
.donut-legend .dl-row:last-child{border-bottom:0}
.donut-legend .dot{width:8px;height:8px;border-radius:2px;flex:none}
.donut-legend .dl-val{margin-left:auto;color:var(--muted);white-space:nowrap}
.funnel-row{display:grid;grid-template-columns:72px 1fr 76px;align-items:center;gap:12px;padding:7px 0;font-size:13px}
.funnel-track{height:6px;border-radius:3px;background:var(--divider);overflow:hidden}
.funnel-fill{height:100%;border-radius:3px;min-width:3px}
.funnel-val{text-align:right;color:var(--muted);white-space:nowrap;font-variant-numeric:tabular-nums}
.health-track{height:4px;border-radius:2px;background:var(--divider);overflow:hidden;margin-top:6px;max-width:140px}
.health-fill{height:100%;border-radius:2px}
.cmp-grid{display:grid;grid-template-columns:1fr;gap:20px}
@media (min-width:640px){.cmp-grid{grid-template-columns:repeat(3,1fr)}}
.cmp{border-left:1px solid var(--border);padding-left:16px}
.cmp:first-child{border-left:0;padding-left:0}
.cmp .cmp-t{font-size:12px;color:var(--muted);font-weight:500;margin-bottom:4px}
.cmp .cmp-n{font-size:22px;font-weight:600;line-height:1.25}
.cmp .cmp-d{font-size:12px;color:var(--muted);margin-top:3px}
.up{color:var(--green)}.down{color:var(--red)}
.modal-scrim{display:none;position:fixed;inset:0;background:rgba(0,0,0,.4);z-index:80;align-items:center;justify-content:center;padding:20px}
.modal-scrim.open{display:flex}
.modal-box{background:var(--surface);border:1px solid var(--border);border-radius:8px;width:100%;max-width:520px;max-height:86vh;overflow-y:auto;padding:24px;box-shadow:0 16px 48px rgba(0,0,0,.18)}
.modal-box h3{font-size:15px;font-weight:600;margin:0 0 4px}
.modal-box .modal-sub{color:var(--muted);font-size:13px;margin:0 0 16px;word-break:break-all}
.kv{display:flex;justify-content:space-between;gap:16px;padding:8px 0;border-bottom:1px solid var(--divider);font-size:13px}
.kv:last-child{border-bottom:0}
.kv .k{color:var(--muted);flex:none}
.kv .v{text-align:right;word-break:break-all}
.modal-actions{display:flex;gap:8px;margin-top:20px;justify-content:flex-end}
.modal-actions button{min-width:88px}
.activity-dot{display:none}
.login-wrap{max-width:360px;margin:0 auto;padding:96px 20px 40px;width:100%}
.login-wrap .card{padding:32px}
.login-icon{width:32px;height:32px;border-radius:6px;background:var(--primary);color:var(--on-primary);display:flex;align-items:center;justify-content:center;margin:0 0 20px}
.login-icon svg{width:18px;height:18px}
.login-wrap h2{font-size:18px;font-weight:600;margin:0 0 4px}
.login-wrap .login-sub{color:var(--muted);font-size:13px;margin:0 0 24px}
.login-note{color:var(--faint);font-size:12px;margin:16px 0 0}
#err{margin-top:12px}
#loginBtn{width:100%;margin-top:16px}

/* 骨架屏：灰色占位块 + 克制微光，尺寸对齐真实内容，加载完不跳动 */
:root{--skel:#e8e8e8;--skel-hi:#f4f4f4}
@media (prefers-color-scheme:dark){:root{--skel:#262626;--skel-hi:#333333}}
.sr-only{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0);white-space:nowrap}
.skel{display:block;border-radius:4px;background:linear-gradient(100deg,var(--skel) 40%,var(--skel-hi) 50%,var(--skel) 60%);background-size:200% 100%;animation:skel-shimmer 1.4s ease-in-out infinite}
@keyframes skel-shimmer{from{background-position:120% 0}to{background-position:-80% 0}}
.skel-line{height:13px}
.skel-stat .skel-label{height:12px;width:52%;margin-bottom:8px}
.skel-stat .skel-num{height:26px;width:68%}
.skel-chart{width:100%;aspect-ratio:3/1;min-height:150px;border-radius:6px}
.skel-donut{display:flex;align-items:center;gap:24px;flex-wrap:wrap}
.skel-donut .skel-ring{width:160px;height:160px;border-radius:50%;flex:none;
  -webkit-mask:radial-gradient(farthest-side,transparent calc(100% - 26px),#000 calc(100% - 25px));
  mask:radial-gradient(farthest-side,transparent calc(100% - 26px),#000 calc(100% - 25px))}
.skel-donut .skel-legend{flex:1;min-width:180px}
.skel-donut .skel-legend .skel{height:13px;margin:14px 0}
.skel-funnel .skel{height:13px;margin:14px 0}
.skel-cmp .skel-label{height:12px;width:46%;margin-bottom:8px}
.skel-cmp .skel-num{height:26px;width:62%;margin-bottom:8px}
.skel-cmp .skel-sub{height:12px;width:78%}
table.tbl.skel-tbl td{height:42px}
table.tbl.skel-tbl.tall td{height:58px}
table.tbl.skel-tbl tbody tr:hover{background:transparent}
table.tbl.skel-tbl .skel{height:13px}
.skel-srows .srow .skel{height:13px}
.skel-srows .sr-main .skel:first-child{width:34%;margin-bottom:7px}
.skel-srows .sr-main .skel:last-child{width:58%;height:12px}
.skel-srows .sr-value .skel{width:52px}
.load-error{display:flex;align-items:center;gap:14px;flex-wrap:wrap;padding:18px 20px}
.load-error .le-text{flex:1;min-width:180px;font-size:13px;color:var(--muted)}
.load-error .le-text b{display:block;color:var(--text);font-size:13px;margin-bottom:2px}
.btn-spin{width:13px;height:13px;flex:none;border-radius:50%;border:2px solid currentColor;border-top-color:transparent;animation:btn-spin .7s linear infinite}
@keyframes btn-spin{to{transform:rotate(360deg)}}
button[aria-busy="true"]{cursor:wait}
@media (prefers-reduced-motion:reduce){
  .skel{animation:none}
  .btn-spin{animation:none;border-top-color:currentColor;opacity:.5}
  aside.sidebar,.scrim{transition:none}
}
@media (min-width:1280px){
  section#tab-dash{display:grid;grid-template-columns:1.15fr .85fr;column-gap:24px;align-items:start;
    grid-template-areas:"alerts alerts" "gcmp gcmp" "cmp cmp" "gfunnel gtrend" "funnel trend" "grev gact" "revenue overview" "sync ginv" "gactivity inventory" "activity grecent" "activity recent"}
  .dash-alerts{grid-area:alerts}.dash-g-rev{grid-area:grev}.dash-revenue{grid-area:revenue}
  .dash-sync{grid-area:sync}.dash-g-act{grid-area:gact}.dash-overview{grid-area:overview}
  .dash-g-inv{grid-area:ginv}.dash-inventory{grid-area:inventory}
  .dash-g-trend{grid-area:gtrend}.dash-trend{grid-area:trend}
  .dash-g-recent{grid-area:grecent}.dash-recent{grid-area:recent}
  .dash-g-cmp{grid-area:gcmp}.dash-cmp{grid-area:cmp}
  .dash-g-funnel{grid-area:gfunnel}.dash-funnel{grid-area:funnel}
  .dash-g-activity{grid-area:gactivity}.dash-activity{grid-area:activity}
  section#tab-dash .group-title{margin:28px 0 10px}
  section#tab-dash .dash-g-rev,section#tab-dash .dash-g-act{margin-top:0}
  section#tab-dash .card{margin-bottom:0}
  section#tab-dash .dash-sync{margin-top:16px}
}
@media (max-width:899px){
  aside.sidebar{position:fixed;left:0;top:0;width:min(272px,84vw);transform:translateX(-105%);transition:transform .2s ease;box-shadow:0 0 32px rgba(0,0,0,.14)}
  aside.sidebar.open{transform:translateX(0)}
  .scrim{display:block;position:fixed;inset:0;background:rgba(0,0,0,.4);opacity:0;pointer-events:none;transition:opacity .2s;z-index:35}
  .scrim.open{opacity:1;pointer-events:auto}
  .burger{display:inline-flex}
  .crumb .crumb-root,.crumb .sep{display:none}
  .topbar-inner{padding:0 16px}
  .global-search{display:none}
  main{padding:20px 16px 48px}
  .card{padding:16px}
  .card.flush{padding:0}
  .srow{padding:10px 16px}
  .item{padding:12px 16px}
  .count-line,.bulk-bar{padding-left:16px;padding-right:16px}
  .cmp{border-left:0;padding-left:0;border-top:1px solid var(--divider);padding-top:14px}
  .cmp:first-child{border-top:0;padding-top:0}
  .app-panel{position:fixed;left:16px;right:16px;top:auto;bottom:16px;max-height:70vh}
  .app-list{max-height:46vh}
  .login-wrap{padding-top:56px}
}
/* ===== App 规范视觉层（结构与功能保留商业后台） =====
   浅灰底 #F2F2F7 / 白实色卡圆角18 / 主色蓝 #007AFF / 毛玻璃只在导航层 */
:root{color-scheme:light;--bg:#F2F2F7;--surface:#ffffff;--surface-2:#F2F2F7;--sidebar:rgba(242,242,247,.78);--topbar:rgba(242,242,247,.78);--text:#1C1C1E;--muted:#8E8E93;--faint:#AEAEB2;--primary:#007AFF;--on-primary:#ffffff;--accent:#007AFF;--border:rgba(0,0,0,.06);--divider:rgba(0,0,0,.06);--hover:rgba(0,0,0,.04);--selected:rgba(0,122,255,.10);--nav-on:#ffffff;--seg-on:#ffffff;--input-bg:#F2F2F7;--input-border:transparent;--green:#15803d;--orange:#b45309;--red:#b91c1c;--shadow:0 4px 12px rgba(0,0,0,.05);--panel-shadow:0 12px 36px rgba(0,0,0,.14);--modal-shadow:0 16px 48px rgba(0,0,0,.18);--scrim:rgba(0,0,0,.32);--skel:#E5E5EA;--skel-hi:#F7F7FA;--tint-primary:rgba(0,122,255,.12);--tag-green-bg:rgba(52,199,89,.14);--tag-green:#248A3D;--tag-red-bg:rgba(255,59,48,.12);--tag-red:#D70015;--tag-orange-bg:rgba(255,149,0,.14);--tag-orange:#B25E00;--warn-bg:#fffbeb;--warn-border:#fde68a;--warn-text:#92400e;--bad-bg:#fef2f2;--bad-border:#fecaca;--bad-text:#991b1b;--ok-bg:#f0fdf4;--ok-border:#bbf7d0;--ok-text:#166534;--danger-hover:#fef2f2;--chart-primary:#007AFF;--chart-bar:#D1D1D6;--chart-grid:#E5E5EA;--chart-label:#8E8E93;--chart-1:#007AFF;--chart-2:#8E8E93;--chart-3:#AEAEB2;--chart-4:#C7C7CC;--chart-5:#D1D1D6;--chart-6:#636366;--chart-7:#5AC8FA;--chart-8:#E5E5EA;--funnel-1:#C7C7CC;--funnel-2:#8E8E93;--funnel-3:#48484A;--funnel-4:#007AFF;--toast-bg:#1C1C1E;--toast-text:#ffffff;--toast-action:#5AC8FA;--toast-border:transparent}
@media (prefers-color-scheme:dark){:root{color-scheme:dark;--bg:#000000;--surface:#1C1C1E;--surface-2:#2C2C2E;--sidebar:rgba(0,0,0,.72);--topbar:rgba(0,0,0,.72);--text:#F5F5F7;--muted:#98989F;--faint:#636366;--primary:#0A84FF;--on-primary:#ffffff;--accent:#0A84FF;--border:rgba(255,255,255,.08);--divider:rgba(255,255,255,.08);--hover:rgba(255,255,255,.06);--selected:rgba(10,132,255,.18);--nav-on:#2C2C2E;--seg-on:#48484A;--input-bg:#2C2C2E;--input-border:transparent;--green:#30D158;--orange:#FF9F0A;--red:#FF453A;--shadow:0 4px 12px rgba(0,0,0,.30);--panel-shadow:0 12px 36px rgba(0,0,0,.55);--modal-shadow:0 16px 48px rgba(0,0,0,.60);--scrim:rgba(0,0,0,.55);--skel:#2C2C2E;--skel-hi:#3A3A3C;--tint-primary:rgba(10,132,255,.18);--tag-green-bg:rgba(48,209,88,.16);--tag-green:#30D158;--tag-red-bg:rgba(255,69,58,.16);--tag-red:#FF453A;--tag-orange-bg:rgba(255,159,10,.16);--tag-orange:#FF9F0A;--warn-bg:rgba(255,159,10,.14);--warn-border:rgba(255,159,10,.30);--warn-text:#FFD60A;--bad-bg:rgba(255,69,58,.14);--bad-border:rgba(255,69,58,.30);--bad-text:#FF6961;--ok-bg:rgba(48,209,88,.14);--ok-border:rgba(48,209,88,.30);--ok-text:#30D158;--danger-hover:rgba(255,69,58,.12);--chart-primary:#0A84FF;--chart-bar:#48484A;--chart-grid:rgba(255,255,255,.08);--chart-label:#98989F;--chart-1:#0A84FF;--chart-2:#98989F;--chart-3:#AEAEB2;--chart-4:#636366;--chart-5:#48484A;--chart-6:#8E8E93;--chart-7:#64D2FF;--chart-8:#3A3A3C;--funnel-1:#48484A;--funnel-2:#636366;--funnel-3:#AEAEB2;--funnel-4:#0A84FF;--toast-bg:#2C2C2E;--toast-text:#F5F5F7;--toast-action:#64D2FF;--toast-border:rgba(255,255,255,.08)}}
body{font-size:15px}
aside.sidebar{background:var(--sidebar);-webkit-backdrop-filter:blur(18px) saturate(1.6);
  backdrop-filter:blur(18px) saturate(1.6);padding:20px 14px}
.brand{height:44px;font-size:16px;font-weight:700;padding:0 10px}
.brand-mark{width:32px;height:32px;border-radius:10px;background:rgba(0,122,255,.12);color:var(--primary)}
.brand-mark svg{width:18px;height:18px}
.side-group{font-size:12px;font-weight:600;color:var(--muted);letter-spacing:0;margin:22px 10px 8px}
nav.tabs.side-nav{gap:2px}
nav.tabs.side-nav button{height:44px;border-radius:12px;color:var(--text);font-size:15px;padding:0 10px;gap:12px}
nav.tabs.side-nav button svg{width:20px;height:20px;color:var(--primary)}
nav.tabs.side-nav button.on{background:var(--surface);color:var(--text);font-weight:600;box-shadow:var(--shadow)}
.sidebar-foot button{height:44px;border-radius:12px;color:var(--text);font-size:15px;padding:0 10px;gap:12px}
.sidebar-foot button svg{width:20px;height:20px;color:var(--primary)}
.app-picker-btn{height:44px;border-radius:12px;color:var(--text);padding:0 10px;gap:12px;font-size:15px}
.app-picker-btn .ap-icon{color:var(--primary)}
.app-picker-btn .ap-icon svg{width:20px;height:20px}
.app-picker-btn .ap-name{font-size:15px}
.app-picker:has(.app-panel.open) .app-picker-btn{background:var(--surface);box-shadow:var(--shadow)}
.app-panel{border-radius:16px;border-color:var(--border);box-shadow:0 12px 36px rgba(0,0,0,.14);padding:10px}
.app-opt{min-height:52px;border-radius:12px;padding:8px 10px}
.app-opt .ao-name{font-size:15px}
header.topbar{background:rgba(242,242,247,.78);-webkit-backdrop-filter:blur(18px) saturate(1.6);
  backdrop-filter:blur(18px) saturate(1.6);border-bottom:1px solid var(--border)}
@media (prefers-color-scheme:dark){header.topbar{background:rgba(0,0,0,.72)}}
.topbar-inner{height:56px;padding:0 28px}
.crumb,.topbar-title{font-size:15px}
.global-search input{height:40px;border-radius:12px;background:var(--input-bg);font-size:14px}
.burger{width:40px;height:40px;min-height:40px;border-radius:12px;border-color:var(--border);background:var(--surface)}
main{padding:28px 28px 64px}
.page-head{margin:0 0 20px}
.page-title{font-size:28px;font-weight:700}
.page-sub{font-size:14px;color:var(--muted);margin-top:4px}
.group-title{font-size:13px;font-weight:600;color:var(--muted);margin:28px 4px 10px}
.card{border-radius:18px;padding:20px;margin-bottom:16px}
.card h2{font-size:17px}
.card .card-sub{font-size:14px;color:var(--muted)}
.stat .t{font-size:13px;color:var(--muted)}
.stat .n{font-size:26px;font-weight:700}
.stat.hero .n{font-size:30px}
button{height:48px;border-radius:16px;padding:0 20px;font-size:15px;font-weight:600}
button.ghost{background:var(--surface);color:var(--primary);border-color:var(--border)}
button.danger{background:var(--surface);border-color:var(--border)}
button.small{height:36px;border-radius:12px;padding:0 14px;font-size:13px}
input,select{height:48px;padding:0 16px;border:1px solid transparent;border-radius:14px;
  font-size:15px;background:var(--input-bg)}
textarea{border:1px solid transparent;border-radius:14px;padding:14px 16px;font-size:15px;background:var(--input-bg)}
input:focus,select:focus,textarea:focus{border-color:var(--primary);box-shadow:none}
label{font-size:13px;font-weight:600;color:var(--muted);margin-bottom:8px}
.field{margin-bottom:16px}
.check-row{min-height:56px}
.check-row .cr-title{font-size:15px}
.check-row .cr-sub{font-size:13px;color:var(--muted)}
.seg{border:0;border-radius:12px;padding:3px;background:var(--input-bg)}
.seg button{height:36px;border-radius:10px;font-size:14px;padding:0 16px}
.seg button.on{background:var(--surface);box-shadow:var(--shadow);font-weight:600}
table.tbl{font-size:14px}
table.tbl th{font-size:12px;color:var(--muted);padding:12px 16px;background:transparent}
table.tbl td{padding:12px 16px;color:var(--text)}
table.tbl .sub{font-size:12px;color:var(--muted)}
.srow{min-height:64px;padding:12px 20px;gap:12px}
.icon-box{width:44px;height:44px;border-radius:14px;background:rgba(0,122,255,.12);color:var(--primary);font-size:16px}
.srow .sr-title{font-size:15px;font-weight:500}
.srow .sr-sub{font-size:13px;color:var(--muted)}
.srow .sr-value{font-size:14px;color:var(--muted)}
.item{padding:16px 20px}
.item-title{font-size:15px}
.item-sub{font-size:13px;color:var(--muted)}
.tag{padding:2px 10px;border-radius:20px;font-size:12px;font-weight:600;line-height:1.7;border:0;background:var(--input-bg);color:var(--muted)}
.tag.green{background:rgba(52,199,89,.14);color:#248A3D}
.tag.red{background:rgba(255,59,48,.12);color:#D70015}
.tag.orange{background:rgba(255,149,0,.14);color:#B25E00}
.tag.gray{background:var(--input-bg);color:var(--muted)}
@media (prefers-color-scheme:dark){.tag.green{color:#30D158}.tag.red{color:#FF453A}.tag.orange{color:#FF9F0A}}
.empty{padding:44px 16px;font-size:14px;color:var(--muted)}
.muted{font-size:13px;color:var(--muted)}
.count-line{font-size:13px;color:var(--muted);padding:14px 20px}
.bulk-bar{padding:12px 20px;background:var(--bg)}
.cmp .cmp-t{font-size:13px;color:var(--muted)}
.cmp .cmp-n{font-size:26px;font-weight:700}
.cmp .cmp-d{font-size:13px;color:var(--muted)}
.modal-scrim{background:rgba(0,0,0,.32)}
.modal-box{border-radius:20px;padding:24px;border-color:var(--border)}
.modal-box h3{font-size:18px}
.kv{font-size:14px;padding:10px 0}
.login-wrap{max-width:400px}
.login-wrap .card{padding:32px 28px}
.login-icon{width:72px;height:72px;border-radius:20px;background:rgba(0,122,255,.12);color:var(--primary);margin-bottom:20px}
.login-icon svg{width:34px;height:34px}
.login-wrap h2{font-size:28px;font-weight:700}
.login-wrap .login-sub{font-size:14px;color:var(--muted)}
.warn,.bad,.okbox{border-radius:14px;padding:12px 16px;font-size:14px}
.skel{border-radius:6px}
table.tbl.skel-tbl td{height:48px}
table.tbl.skel-tbl.tall td{height:64px}

.undo-toast{position:fixed;left:50%;transform:translateX(-50%);bottom:24px;z-index:90;background:#1c1c1e;color:#fff;border-radius:14px;padding:12px 16px;display:flex;gap:14px;align-items:center;box-shadow:0 8px 28px rgba(0,0,0,.25);font-size:14px;max-width:calc(100vw - 32px)}
.undo-toast button{background:transparent;color:#5AC8FA;border:0;font-weight:600;padding:4px 2px;height:auto}
.pager{display:flex;gap:10px;align-items:center;justify-content:space-between;padding:12px 20px;flex-wrap:wrap}
.pager .pg-info{font-size:13px;color:var(--muted)}
.pager select{width:auto}
html[data-theme="dark"]{color-scheme:dark;--bg:#000000;--surface:#1C1C1E;--surface-2:#2C2C2E;--sidebar:rgba(0,0,0,.72);--topbar:rgba(0,0,0,.72);--text:#F5F5F7;--muted:#98989F;--faint:#636366;--primary:#0A84FF;--on-primary:#ffffff;--accent:#0A84FF;--border:rgba(255,255,255,.08);--divider:rgba(255,255,255,.08);--hover:rgba(255,255,255,.06);--selected:rgba(10,132,255,.18);--nav-on:#2C2C2E;--seg-on:#48484A;--input-bg:#2C2C2E;--input-border:transparent;--green:#30D158;--orange:#FF9F0A;--red:#FF453A;--shadow:0 4px 12px rgba(0,0,0,.30);--panel-shadow:0 12px 36px rgba(0,0,0,.55);--modal-shadow:0 16px 48px rgba(0,0,0,.60);--scrim:rgba(0,0,0,.55);--skel:#2C2C2E;--skel-hi:#3A3A3C;--tint-primary:rgba(10,132,255,.18);--tag-green-bg:rgba(48,209,88,.16);--tag-green:#30D158;--tag-red-bg:rgba(255,69,58,.16);--tag-red:#FF453A;--tag-orange-bg:rgba(255,159,10,.16);--tag-orange:#FF9F0A;--warn-bg:rgba(255,159,10,.14);--warn-border:rgba(255,159,10,.30);--warn-text:#FFD60A;--bad-bg:rgba(255,69,58,.14);--bad-border:rgba(255,69,58,.30);--bad-text:#FF6961;--ok-bg:rgba(48,209,88,.14);--ok-border:rgba(48,209,88,.30);--ok-text:#30D158;--danger-hover:rgba(255,69,58,.12);--chart-primary:#0A84FF;--chart-bar:#48484A;--chart-grid:rgba(255,255,255,.08);--chart-label:#98989F;--chart-1:#0A84FF;--chart-2:#98989F;--chart-3:#AEAEB2;--chart-4:#636366;--chart-5:#48484A;--chart-6:#8E8E93;--chart-7:#64D2FF;--chart-8:#3A3A3C;--funnel-1:#48484A;--funnel-2:#636366;--funnel-3:#AEAEB2;--funnel-4:#0A84FF;--toast-bg:#2C2C2E;--toast-text:#F5F5F7;--toast-action:#64D2FF;--toast-border:rgba(255,255,255,.08)}
html[data-theme="light"]{color-scheme:light;--bg:#F2F2F7;--surface:#ffffff;--surface-2:#F2F2F7;--sidebar:rgba(242,242,247,.78);--topbar:rgba(242,242,247,.78);--text:#1C1C1E;--muted:#8E8E93;--faint:#AEAEB2;--primary:#007AFF;--on-primary:#ffffff;--accent:#007AFF;--border:rgba(0,0,0,.06);--divider:rgba(0,0,0,.06);--hover:rgba(0,0,0,.04);--selected:rgba(0,122,255,.10);--nav-on:#ffffff;--seg-on:#ffffff;--input-bg:#F2F2F7;--input-border:transparent;--green:#15803d;--orange:#b45309;--red:#b91c1c;--shadow:0 4px 12px rgba(0,0,0,.05);--panel-shadow:0 12px 36px rgba(0,0,0,.14);--modal-shadow:0 16px 48px rgba(0,0,0,.18);--scrim:rgba(0,0,0,.32);--skel:#E5E5EA;--skel-hi:#F7F7FA;--tint-primary:rgba(0,122,255,.12);--tag-green-bg:rgba(52,199,89,.14);--tag-green:#248A3D;--tag-red-bg:rgba(255,59,48,.12);--tag-red:#D70015;--tag-orange-bg:rgba(255,149,0,.14);--tag-orange:#B25E00;--warn-bg:#fffbeb;--warn-border:#fde68a;--warn-text:#92400e;--bad-bg:#fef2f2;--bad-border:#fecaca;--bad-text:#991b1b;--ok-bg:#f0fdf4;--ok-border:#bbf7d0;--ok-text:#166534;--danger-hover:#fef2f2;--chart-primary:#007AFF;--chart-bar:#D1D1D6;--chart-grid:#E5E5EA;--chart-label:#8E8E93;--chart-1:#007AFF;--chart-2:#8E8E93;--chart-3:#AEAEB2;--chart-4:#C7C7CC;--chart-5:#D1D1D6;--chart-6:#636366;--chart-7:#5AC8FA;--chart-8:#E5E5EA;--funnel-1:#C7C7CC;--funnel-2:#8E8E93;--funnel-3:#48484A;--funnel-4:#007AFF;--toast-bg:#1C1C1E;--toast-text:#ffffff;--toast-action:#5AC8FA;--toast-border:transparent}

.side-group-toggle{display:flex;justify-content:space-between;align-items:center;width:100%;background:transparent;border:0;cursor:pointer;font-size:12px;font-weight:600;color:var(--muted);margin:22px 10px 8px;padding:0 2px;text-align:left}
.side-group-toggle .sg-chev{transition:transform .18s;color:var(--faint)}
.side-group-toggle.closed .sg-chev{transform:rotate(-90deg)}
.side-items.closed{display:none}
nav.tabs.side-nav .side-items{display:flex;flex-direction:column;gap:1px}
nav.tabs.side-nav .side-items.closed{display:none}
@media (max-width:899px){
  main{padding:20px 20px 56px}
  .topbar-inner{padding:0 20px}
  .card{padding:16px}
  .card.flush{padding:0}
  .srow{padding:12px 16px}
  .item{padding:16px}
  .count-line,.bulk-bar{padding-left:16px;padding-right:16px}
  .page-title{font-size:28px}
  .app-panel{border-radius:20px}
}

/* 深浅协调层：组件颜色全部走令牌，手动切换与系统深浅一致，无浅色残留 */
html{background:var(--bg)}
body{background:var(--bg);color:var(--text)}
aside.sidebar{background:var(--sidebar);border-right-color:var(--border)}
header.topbar{background:var(--topbar);border-bottom-color:var(--border)}
.brand-mark,.icon-box,.login-icon{background:var(--tint-primary);color:var(--primary)}
nav.tabs.side-nav button,.sidebar-foot button,.app-picker-btn{color:var(--text)}
nav.tabs.side-nav button.on{background:var(--nav-on);box-shadow:var(--shadow)}
nav.tabs.side-nav button svg,.sidebar-foot button svg,.app-picker-btn .ap-icon{color:var(--primary)}
.app-picker:has(.app-panel.open) .app-picker-btn{background:var(--nav-on);box-shadow:var(--shadow)}
.app-panel{background:var(--surface);border-color:var(--border);box-shadow:var(--panel-shadow)}
label{color:var(--muted)}
table.tbl th{background:transparent;color:var(--muted)}
table.tbl td{color:var(--text)}
.tag{background:var(--input-bg);color:var(--muted);border-color:transparent}
.tag.green{background:var(--tag-green-bg);color:var(--tag-green)}
.tag.red{background:var(--tag-red-bg);color:var(--tag-red)}
.tag.orange{background:var(--tag-orange-bg);color:var(--tag-orange)}
.tag.gray{background:var(--input-bg);color:var(--muted)}
.warn{background:var(--warn-bg);border-color:var(--warn-border);color:var(--warn-text)}
.bad{background:var(--bad-bg);border-color:var(--bad-border);color:var(--bad-text)}
.okbox{background:var(--ok-bg);border-color:var(--ok-border);color:var(--ok-text)}
button.danger{color:var(--red)}
button.danger:hover{background:var(--danger-hover)}
input,select,textarea{background:var(--input-bg);color:var(--text)}
input:focus,select:focus,textarea:focus{border-color:var(--primary);box-shadow:none}
.seg{background:var(--input-bg)}
.seg button{color:var(--muted)}
.seg button.on{background:var(--seg-on);color:var(--text)}
.bulk-bar{background:var(--surface-2)}
.modal-scrim,.scrim{background:var(--scrim)}
.modal-box{background:var(--surface);border-color:var(--border);box-shadow:var(--modal-shadow)}
.undo-toast{background:var(--toast-bg);color:var(--toast-text);border:1px solid var(--toast-border)}
.undo-toast button{color:var(--toast-action)}
.burger{background:var(--surface);color:var(--text);border-color:var(--border)}
.global-search input{background:var(--input-bg)}
.funnel-track,.health-track{background:var(--divider)}
.skel{background:linear-gradient(100deg,var(--skel) 40%,var(--skel-hi) 50%,var(--skel) 60%);background-size:200% 100%}

/* ===== 视觉对齐层：统一边距/基线/控件高度，深浅色共用同一套几何 =====
   页面左右边距 --page-x，卡片内边距 --card-x，侧边栏左基线 --side-x。
   分组标题、卡片、表格首末列、列表行都贴同一条左边缘线。 */
:root{--page-x:28px;--card-x:20px;--side-x:10px;--ctl-h:48px;--ctl-sm-h:36px}
@media (max-width:899px){:root{--page-x:20px;--card-x:16px}}
main{padding:28px var(--page-x) 64px}
.topbar-inner{padding:0 var(--page-x);gap:12px}
.page-head{margin:0 0 20px}
.group-title{margin:28px 0 10px}
section>div.group-title:first-child{margin-top:0}
.card{padding:var(--card-x)}
.card.flush{padding:0}
.srow,.item{padding-left:var(--card-x);padding-right:var(--card-x)}
.card:not(.flush) .srow{padding-left:0;padding-right:0}
.count-line{margin:0;padding:14px var(--card-x)}
.bulk-bar{padding:12px var(--card-x);min-height:60px}
.pager{padding:12px var(--card-x)}
.load-error{padding:18px var(--card-x)}
.empty{padding:44px var(--card-x)}
/* 表格：内列统一 12px，首末列与卡片内边距对齐；非 flush 卡内表格贴内容边缘 */
table.tbl th,table.tbl td{padding:12px;vertical-align:middle}
.card.flush table.tbl th:first-child,.card.flush table.tbl td:first-child{padding-left:var(--card-x)}
.card.flush table.tbl th:last-child,.card.flush table.tbl td:last-child{padding-right:var(--card-x)}
.card:not(.flush) table.tbl th:first-child,.card:not(.flush) table.tbl td:first-child{padding-left:0}
.card:not(.flush) table.tbl th:last-child,.card:not(.flush) table.tbl td:last-child{padding-right:0}
table.tbl .num,.stat .n,.cmp .cmp-n,.funnel-val,.donut-legend .dl-val{font-variant-numeric:tabular-nums}
table.tbl .acts button{margin:0 0 0 6px;vertical-align:middle}
table.tbl .acts button:first-child{margin-left:0}
.health-track{max-width:min(140px,100%)}
/* 控件：普通 48 / 小号 36 / 顶栏 40，同排同高同基线 */
button{height:var(--ctl-h)}
button.small{height:var(--ctl-sm-h)}
input,select{height:var(--ctl-h)}
input,select,textarea{display:block}
input[type=checkbox]{display:inline-block;width:16px;height:16px;vertical-align:middle}
.check-row input[type=checkbox]{width:20px;height:20px;flex:none}
.topbar-inner select{height:40px;width:auto;border-radius:12px;padding:0 12px;font-size:14px}
#logoutBtnTop{height:40px;border-radius:12px}
.global-search input{height:40px;border-radius:12px}
.burger{width:40px;height:40px;min-height:40px}
.pager select{height:var(--ctl-sm-h);width:auto;border-radius:12px;padding:0 12px;font-size:13px}
.pager .row{flex:none;flex-wrap:nowrap;gap:8px;margin:0}
.pager .row>*{flex:none;min-width:0}
.seg{max-width:100%;overflow-x:auto;vertical-align:middle}
.seg button{height:var(--ctl-sm-h);flex:none}
.tag{display:inline-flex;align-items:center;height:24px;padding:0 10px;line-height:1;vertical-align:middle}
.field>label{display:flex;align-items:flex-end;min-height:18px}
.check-row{padding:10px 0}
.row{align-items:center}
.dash-trend .row>*{flex:none;min-width:0}
textarea.codes{margin-bottom:12px}
/* 侧边栏：品牌/应用选择/导航/分组标题/退出共用左基线，图标列 20px、文字列同 x */
.brand{gap:12px;padding:0 var(--side-x)}
.brand-mark{width:20px;height:20px;border-radius:6px}
.brand-mark svg{width:13px;height:13px}
.side-group{margin:22px var(--side-x) 8px}
.side-group-toggle{width:auto;height:auto;min-height:20px;margin:22px var(--side-x) 8px;padding:0}
.side-group-toggle .sg-chev{width:20px;flex:none;text-align:center}
nav.tabs.side-nav button,.sidebar-foot button,.app-picker-btn{padding:0 var(--side-x);gap:12px}
nav.tabs.side-nav button svg,.sidebar-foot button svg,.app-picker-btn .ap-icon{width:20px;height:20px;flex:none}
.app-panel input{height:40px;border-radius:12px}
.app-opt{min-height:52px;padding:8px 10px}
/* KPI / 图表：标签与数值左对齐，图例圆点与文字居中对齐 */
.grid{align-items:start}
.stat .t{margin:0 0 4px;line-height:1.5}
.stat .n{line-height:1.25}
.cmp-grid{align-items:start}
.legend>span,.chart-legend>span{display:inline-flex;align-items:center;gap:6px}
.legend .dot,.chart-legend .dot{margin:0;flex:none}
.donut-legend .dl-row{gap:8px}
.funnel-row{align-items:center}
/* 弹窗 / 登录：内容贴同一左边缘 */
.modal-box .item{padding:16px 0}
.kv{align-items:baseline}
.modal-actions button{height:var(--ctl-h)}
.login-wrap{padding-left:20px;padding-right:20px}
/* 骨架屏与真实布局同尺寸：KPI/周期对比/漏斗/环形图例/表格行/设置行 */
.skel-stat .skel-label{height:13px;margin-bottom:11px}
.skel-stat .skel-num{height:32px}
.skel-cmp .skel-label{height:13px;margin-bottom:11px}
.skel-cmp .skel-num{height:32px;margin-bottom:11px}
.skel-cmp .skel-sub{height:13px}
.skel-funnel .skel{height:13px;margin:11px 0}
.skel-donut .skel-legend .skel{height:13px;margin:11px 0}
table.tbl.skel-tbl td{height:45px}
table.tbl.skel-tbl.tall td{height:64px}
.skel-srows .srow{min-height:66px}
.skel-srows .sr-main .skel:first-child{height:15px;margin-bottom:7px}
.skel-srows .sr-main .skel:last-child{height:13px}
/* 宽屏概览：收入细项也有网格区，不再自动排版挤占 */
@media (min-width:1280px){
  section#tab-dash{grid-template-areas:"alerts alerts" "gcmp gcmp" "cmp cmp" "gfunnel gtrend" "funnel trend" "grev gact" "revenue overview" "grevdetail grevdetail" "revdetail revdetail" "sync ginv" "gactivity inventory" "activity grecent" "activity recent"}
  .dash-g-revdetail{grid-area:grevdetail}
  .dash-revdetail{grid-area:revdetail}
}
/* 手机端：边距收紧但仍一条线，工具栏两列不挤压 */
@media (max-width:899px){
  main{padding:20px var(--page-x) 56px}
  .topbar-inner{gap:8px}
  .topbar-inner select{max-width:108px}
  #logoutBtnTop{padding:0 12px}
  .row>*{min-width:calc(50% - 5px)}
  .dash-trend .row>*{min-width:0}
  .pager{justify-content:flex-start;gap:8px}
  .pager .row{flex-wrap:wrap}
  .grid{gap:16px}
  .funnel-row{grid-template-columns:56px 1fr 68px;gap:10px}
  .donut-row,.skel-donut{gap:16px}
  .modal-box{padding:20px}
  .login-wrap .card{padding:28px 20px}
}

/* ===== 响应式层：手机<640 / 平板640-899 / 桌面900-1279 / 宽屏>=1280 =====
   手机宽松不挤、桌面利用宽度；全站无横向溢出，触控目标>=40px。 */
html,body{overflow-x:clip;max-width:100%}
.layout,.content,main,section,.card{min-width:0;max-width:100%}
img,svg{max-width:100%}
.tbl-wrap{max-width:100%;overflow-x:auto;-webkit-overflow-scrolling:touch;overscroll-behavior-x:contain;scrollbar-width:thin}
.chart-wrap{max-width:100%}
button.small,.seg button,.pager select{min-height:40px}
button.small{height:40px}
.seg button{height:40px}
.pager select{height:40px}
.side-group-toggle{min-height:40px;align-items:center}
table.tbl .acts button{min-height:40px}
input[type=checkbox]{width:20px;height:20px}
.kv .v{min-width:0}
.modal-actions{flex-wrap:wrap}
.undo-toast{bottom:calc(24px + env(safe-area-inset-bottom))}
.login-seg-full{width:100%}
/* 平板：抽屉导航保留，搜索恢复，KPI 三列，表单两列 */
@media (min-width:640px) and (max-width:899px){
  :root{--page-x:24px;--card-x:20px}
  main{max-width:860px;padding:24px var(--page-x) 56px}
  .global-search{display:block;flex:1;max-width:300px;min-width:140px}
  .global-search input{width:100%}
  #meInfo{display:none}
  .grid{grid-template-columns:repeat(3,1fr);gap:18px 20px}
  .fields{grid-template-columns:1fr 1fr}
  .fields-3{grid-template-columns:1fr 1fr}
  .cmp-grid{grid-template-columns:repeat(3,1fr);gap:16px}
  .cmp{border-top:0;padding-top:0;border-left:1px solid var(--divider);padding-left:16px}
  .cmp:first-child{border-left:0;padding-left:0}
  aside.sidebar{width:min(300px,72vw)}
  .modal-box{max-width:560px}
  /* 平板表格列优先级：藏次要列，详情里仍可看 */
  #codesList table.tbl th:nth-child(6),#codesList table.tbl td:nth-child(6),
  #ordersList table.tbl th:nth-child(6),#ordersList table.tbl td:nth-child(6),
  #recentOrders table.tbl th:nth-child(6),#recentOrders table.tbl td:nth-child(6),
  #appsList table.tbl th:nth-child(2),#appsList table.tbl td:nth-child(2),
  #auditList table.tbl th:nth-child(3),#auditList table.tbl td:nth-child(3){display:none}
}
/* 桌面：内容限宽舒适，KPI 四列，表单三列 */
@media (min-width:900px){
  main{max-width:1120px}
  .grid{grid-template-columns:repeat(4,1fr)}
  .fields-3{grid-template-columns:repeat(3,1fr)}
  .global-search{flex:0 1 300px;min-width:180px}
  .global-search input{width:100%}
  #meInfo{max-width:180px;overflow:hidden;text-overflow:ellipsis}
}
/* 宽屏：放宽内容区，概览双栏真正展开，KPI 五列减少孤行 */
@media (min-width:1280px){
  main{max-width:1240px;padding-left:36px;padding-right:36px}
  .topbar-inner{padding-left:36px;padding-right:36px}
  .grid{grid-template-columns:repeat(5,1fr);gap:20px 28px}
  #revenueDetail{grid-template-columns:repeat(4,1fr)}
  #orderSummary{grid-template-columns:repeat(5,1fr)}
  aside.sidebar{width:248px}
}
/* 手机：单列宽松，顶栏精简，弹窗底部式，表格只留核心列 */
@media (max-width:639px){
  :root{--page-x:20px;--card-x:16px}
  main{padding:20px var(--page-x) calc(56px + env(safe-area-inset-bottom))}
  .topbar-inner{height:56px;padding:0 16px;gap:8px}
  .crumb{min-width:0;flex:1}
  .topbar-title{white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
  .topbar-spacer{display:none}
  .global-search,#meInfo{display:none}
  .topbar-inner select{height:40px;max-width:96px;padding:0 8px;font-size:13px}
  #logoutBtnTop{height:40px;padding:0 10px;font-size:13px}
  .burger{width:44px;height:44px;min-height:44px}
  aside.sidebar{width:min(320px,86vw);padding:20px 14px calc(20px + env(safe-area-inset-bottom))}
  nav.tabs.side-nav button,.sidebar-foot button,.app-picker-btn{height:48px}
  .app-panel{left:12px;right:12px;bottom:calc(12px + env(safe-area-inset-bottom));max-height:76dvh}
  .page-title{font-size:26px}
  .card{padding:18px var(--card-x);border-radius:18px}
  .card.flush{padding:0}
  .grid{grid-template-columns:repeat(2,1fr);gap:18px 16px}
  .stat .n{font-size:23px}
  .stat.hero .n{font-size:26px}
  .fields,.fields-3{grid-template-columns:1fr}
  .field{margin-bottom:14px}
  .row{gap:10px}
  .row>*{flex:1 1 calc(50% - 5px);min-width:0}
  .row>button:only-child{flex-basis:100%}
  .dash-trend .row>*{flex:none}
  .seg{max-width:100%;overflow-x:auto;scrollbar-width:none}
  .seg::-webkit-scrollbar{display:none}
  #entSeg,#loginSeg{display:flex;width:100%}
  #entSeg button,#loginSeg button{flex:1}
  .srow{flex-wrap:wrap;padding:14px var(--card-x)}
  .srow .sr-main{flex:1 1 calc(100% - 56px)}
  .srow .sr-value{margin-left:56px;text-align:left}
  .srow>button{margin-left:56px}
  .item-actions button{flex:1 1 calc(50% - 4px)}
  .bulk-bar{gap:8px}
  .bulk-bar .bulk-n{flex-basis:100%;margin:0}
  .bulk-bar button{flex:1 1 calc(50% - 4px)}
  .pager{gap:10px}
  .pager .pg-info{flex-basis:100%}
  .pager .row{flex:1}
  .pager .row button{flex:1}
  .donut-row,.skel-donut{flex-direction:column;align-items:center;gap:14px}
  .donut-legend,.skel-donut .skel-legend{width:100%;min-width:0}
  .funnel-row{grid-template-columns:52px 1fr 64px;gap:10px}
  .cmp-grid{grid-template-columns:1fr;gap:14px}
  table.tbl{min-width:560px}
  table.tbl th,table.tbl td{padding:12px 10px}
  .card.flush table.tbl th:first-child,.card.flush table.tbl td:first-child{padding-left:var(--card-x)}
  .card.flush table.tbl th:last-child,.card.flush table.tbl td:last-child{padding-right:var(--card-x)}
  /* 手机表格列优先级：核心列保留，次要列进详情看 */
  #codesList table.tbl th:nth-child(3),#codesList table.tbl td:nth-child(3),
  #codesList table.tbl th:nth-child(6),#codesList table.tbl td:nth-child(6),
  #codesList table.tbl th:nth-child(7),#codesList table.tbl td:nth-child(7),
  #codesList table.tbl th:nth-child(9),#codesList table.tbl td:nth-child(9),
  #ordersList table.tbl th:nth-child(2),#ordersList table.tbl td:nth-child(2),
  #ordersList table.tbl th:nth-child(6),#ordersList table.tbl td:nth-child(6),
  #ordersList table.tbl th:nth-child(8),#ordersList table.tbl td:nth-child(8),
  #recentOrders table.tbl th:nth-child(2),#recentOrders table.tbl td:nth-child(2),
  #recentOrders table.tbl th:nth-child(6),#recentOrders table.tbl td:nth-child(6),
  #recentOrders table.tbl th:nth-child(8),#recentOrders table.tbl td:nth-child(8),
  #appsList table.tbl th:nth-child(2),#appsList table.tbl td:nth-child(2),
  #appsList table.tbl th:nth-child(3),#appsList table.tbl td:nth-child(3),
  #appsList table.tbl th:nth-child(5),#appsList table.tbl td:nth-child(5),
  #appsList table.tbl th:nth-child(7),#appsList table.tbl td:nth-child(7),
  #devicesList table.tbl th:nth-child(2),#devicesList table.tbl td:nth-child(2),
  #devicesList table.tbl th:nth-child(5),#devicesList table.tbl td:nth-child(5),
  #auditList table.tbl th:nth-child(2),#auditList table.tbl td:nth-child(2),
  #auditList table.tbl th:nth-child(3),#auditList table.tbl td:nth-child(3),
  #usersList table.tbl th:nth-child(5),#usersList table.tbl td:nth-child(5),
  #entResult table.tbl th:nth-child(2),#entResult table.tbl td:nth-child(2),
  #entResult table.tbl th:nth-child(5),#entResult table.tbl td:nth-child(5),
  #entResult table.tbl th:nth-child(7),#entResult table.tbl td:nth-child(7){display:none}
  #codesList table.tbl,#ordersList table.tbl,#recentOrders table.tbl,
  #appsList table.tbl,#devicesList table.tbl,#auditList table.tbl,
  #usersList table.tbl,#entResult table.tbl{min-width:0}
  .modal-scrim{padding:12px;align-items:flex-end}
  .modal-box{max-width:100%;max-height:88dvh;padding:22px 20px calc(20px + env(safe-area-inset-bottom));border-radius:22px}
  .modal-actions{display:grid;grid-template-columns:1fr 1fr;gap:10px}
  .modal-actions button{min-width:0;width:100%}
  .modal-actions button:only-child{grid-column:1/-1}
  .kv{gap:12px}
  .login-wrap{max-width:440px;padding:40px 16px calc(32px + env(safe-area-inset-bottom))}
  .login-wrap .card{padding:28px 20px}
  #loginSeg{display:flex}
  #loginSeg button{flex:1}
  .undo-toast{left:16px;right:16px;transform:none;bottom:calc(16px + env(safe-area-inset-bottom));justify-content:space-between}
  .undo-toast button{min-height:40px;padding:0 8px}
}
@media (max-width:380px){
  .grid{grid-template-columns:1fr 1fr;gap:16px 12px}
  .stat .n{font-size:21px}
  .topbar-inner select{display:none}
  .row>*{flex-basis:100%}
  .bulk-bar button,.item-actions button{flex-basis:calc(50% - 4px)}
}

/* ===== 布局舒适度层（参考 Stripe/Linear/Vercel/Cloudflare/Apple 设置） =====
   桌面按钮内容宽度不拉长；表单操作区与内容分离右对齐；工具栏筛选左操作右；
   弹窗独立 overlay 层、固定最大宽、内部滚动、背景锁滚动不被挤压。 */
button{flex:none;width:auto;max-width:100%}
.row>*{flex:none;min-width:0}
.row>button{flex:0 1 auto;min-width:112px;max-width:280px}
.row.toolbar{justify-content:flex-start;row-gap:10px}
.toolbar-spacer{flex:1 1 auto;min-width:0}
.toolbar-divider{width:1px;align-self:stretch;background:var(--divider);margin:4px 2px;flex:none}
.form-actions{display:flex;justify-content:flex-end;align-items:center;gap:10px;
  margin-top:18px;padding-top:16px;border-top:1px solid var(--divider)}
.form-actions .btn-main{min-width:176px;max-width:320px}
.card .field{max-width:560px}
.fields .field,.modal-box .field{max-width:none}
.card .field:has(textarea){max-width:none}
.page-head{display:flex;align-items:flex-end;justify-content:space-between;gap:16px}
.page-head-main{min-width:0}
.card{margin-bottom:20px}
.group-title{margin-top:32px}
section>.group-title:first-child{margin-top:0}
.empty{max-width:440px;margin:0 auto}
.bulk-bar button,.item-actions button{flex:none}
table.tbl .acts button.danger{margin-left:14px}
.srow>button{flex:none}
.seg{width:fit-content;max-width:100%}
body.modal-open{overflow:hidden}
.modal-scrim{padding:24px;overscroll-behavior:contain}
.modal-box{width:min(560px,100%);max-width:560px;max-height:min(86dvh,760px);
  overscroll-behavior:contain;scrollbar-gutter:stable}
.modal-actions{position:sticky;bottom:-24px;margin:20px -24px -24px;
  padding:16px 24px;background:var(--surface);border-top:1px solid var(--divider);
  justify-content:flex-end;flex-wrap:nowrap}
.modal-actions button{flex:none;min-width:104px;max-width:220px}
.modal-box .row>button{min-width:104px}
@media (max-width:639px){
  .form-actions{justify-content:stretch}
  .form-actions .btn-main{flex:1;min-width:0;max-width:none}
  .row>button{flex:1 1 calc(50% - 5px);min-width:0;max-width:none}
  .row>button:only-child{flex-basis:100%}
  .toolbar-spacer{display:none}
  .toolbar-divider{display:none}
  .bulk-bar button,.item-actions button{flex:1 1 calc(50% - 4px)}
  .modal-scrim{padding:12px}
  .modal-box{width:100%;max-width:100%}
  .modal-actions{bottom:calc(-20px - env(safe-area-inset-bottom));
    margin:20px -20px calc(-20px - env(safe-area-inset-bottom));
    padding:14px 20px calc(14px + env(safe-area-inset-bottom))}
  .modal-actions button{min-width:0;max-width:none}
  .card .field{max-width:none}
}

`;

// 状态栏颜色随深浅切换：浅 #F2F2F7、深 #000000（与顶栏/背景一致）；
// 首帧前按手动三档/系统定 data-theme，避免闪错色；系统变化时跟随。
const ADMIN_THEME_HEAD = `<meta name="color-scheme" content="light dark">
<meta name="theme-color" id="themeColor" content="#F2F2F7">
<script>(function () {
  function pref() {
    try { return localStorage.getItem('admin-theme') || 'system'; }
    catch (e) { return 'system'; }
  }
  function resolvedDark() {
    var v = pref();
    return v === 'dark' || (v !== 'light' && window.matchMedia &&
      matchMedia('(prefers-color-scheme: dark)').matches);
  }
  function apply() {
    var dark = resolvedDark();
    document.documentElement.setAttribute('data-theme', dark ? 'dark' : 'light');
    document.documentElement.style.colorScheme = dark ? 'dark' : 'light';
    var meta = document.getElementById('themeColor');
    if (meta) meta.setAttribute('content', dark ? '#000000' : '#F2F2F7');
  }
  apply();
  if (window.matchMedia) {
    var mq = matchMedia('(prefers-color-scheme: dark)');
    var onChange = function () {
      var v = pref();
      if (v !== 'light' && v !== 'dark') apply();
    };
    if (mq.addEventListener) mq.addEventListener('change', onChange);
    else if (mq.addListener) mq.addListener(onChange);
  }
})();</script>`;

function adminLoginPage() {
  return `<!DOCTYPE html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
${ADMIN_THEME_HEAD}
<title>授权后台 · 登录</title><style>${ADMIN_CSS}</style></head><body>
<main class="login-wrap"><div class="card"><div class="login-icon"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><rect x="3" y="5" width="18" height="16" rx="3"/><path d="M3 10h18M8 3v4M16 3v4"/></svg></div><h2>授权后台</h2>
<p class="login-sub">管理员登录</p>
<div class="seg" id="loginSeg" style="margin-bottom:16px">
<button type="button" data-mode="secret" class="on">口令登录</button>
<button type="button" data-mode="account">账号登录</button></div>
<div id="secretFields">
<label>管理员口令</label>
<input id="secret" type="password" autocomplete="current-password" placeholder="输入管理员口令">
</div>
<div id="accountFields" style="display:none">
<label>用户名</label>
<input id="username" autocomplete="username" placeholder="输入用户名">
<label>密码</label>
<input id="password" type="password" autocomplete="current-password" placeholder="输入密码">
<div id="totpFields" style="display:none">
<label>两步验证</label>
<input id="totp" inputmode="numeric" autocomplete="one-time-code" placeholder="验证器 6 位码，或恢复码">
</div>
</div>
<div id="err" class="bad" style="display:none"></div>
<button id="loginBtn" style="width:100%">登录</button>
<p class="login-note">登录状态保持 12 小时。口令登录为 owner 兜底；账号开启两步验证后需输入验证器动态码。</p>
</div></main>
<script>
var loginMode = 'secret';
document.querySelectorAll('#loginSeg button').forEach(function (btn) {
  btn.addEventListener('click', function () {
    loginMode = btn.getAttribute('data-mode');
    document.querySelectorAll('#loginSeg button').forEach(function (b) {
      b.classList.toggle('on', b === btn);
    });
    document.getElementById('secretFields').style.display =
      loginMode === 'secret' ? '' : 'none';
    document.getElementById('accountFields').style.display =
      loginMode === 'account' ? '' : 'none';
  });
});
document.getElementById('loginBtn').addEventListener('click', async function () {
  var btn = this;
  if (btn.disabled) return;
  var err = document.getElementById('err');
  err.style.display = 'none';
  var body;
  if (loginMode === 'secret') {
    body = { secret: document.getElementById('secret').value };
  } else {
    body = { username: document.getElementById('username').value.trim(),
      password: document.getElementById('password').value };
    var code = document.getElementById('totp').value.trim();
    if (code) {
      if (/^\\d{6}$/.test(code)) body.totp = code;
      else body.recovery_code = code;
    }
  }
  btn.disabled = true; btn.setAttribute('aria-busy', 'true');
  btn.innerHTML = '<span class="btn-spin" aria-hidden="true"></span>登录中…';
  try {
    var resp = await fetch('/admin/login', {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-admin-request': '1' },
      body: JSON.stringify(body)
    });
    var data = await resp.json();
    if (resp.ok && data.ok) { location.reload(); return; }
    if (data.error === 'totp_required') {
      document.getElementById('totpFields').style.display = '';
      err.textContent = '该账号已开启两步验证，请输入验证器 6 位码（或恢复码）后再次登录。';
      document.getElementById('totp').focus();
    } else {
      err.textContent = data.error === 'rate_limited'
        ? '失败次数过多，已锁定，请 10 分钟后再试。'
        : data.error === 'totp_invalid' ? '两步验证码不正确。'
        : data.error === 'migration_required'
          ? '多用户表未建，先执行迁移 0005；或用口令登录。'
          : loginMode === 'account' ? '用户名或密码不正确，或账号已停用。'
          : '口令不正确。';
    }
    err.style.display = 'block';
  } catch (e) {
    err.textContent = '网络错误，请重试。';
    err.style.display = 'block';
  }
  btn.disabled = false; btn.removeAttribute('aria-busy');
  btn.textContent = '登录';
});
['secret', 'username', 'password', 'totp'].forEach(function (id) {
  document.getElementById(id).addEventListener('keydown', function (e) {
    if (e.key === 'Enter') document.getElementById('loginBtn').click();
  });
});
</script></body></html>`;
}

function adminAppPage() {
  return `<!DOCTYPE html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
${ADMIN_THEME_HEAD}
<title>授权后台</title><style>${ADMIN_CSS}</style></head><body>
<div class="layout">
<aside class="sidebar" id="sidebar">
<div class="brand"><span class="brand-mark"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><rect x="3" y="5" width="18" height="16" rx="3"/><path d="M3 10h18M8 3v4M16 3v4"/></svg></span>授权后台</div>
<div class="side-group">当前应用</div>
<div class="app-picker">
<button class="app-picker-btn" id="appPickerBtn" type="button">
<span class="ap-icon"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M12 3l9 5-9 5-9-5z"/><path d="M3 13l9 5 9-5"/></svg></span>
<span class="ap-main"><span class="ap-name" id="appPickerName">全部应用</span>
<span class="ap-sub" id="appPickerSub">汇总</span></span>
<span class="ap-chev"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M8 9l4-4 4 4M8 15l4 4 4-4"/></svg></span></button>
<div class="app-panel" id="appPanel">
<input id="appSearch" type="search" placeholder="搜索应用名称或 slug" autocomplete="off">
<div class="app-list" id="appPickerList"></div>
</div>
<select id="appSwitch" style="display:none" aria-hidden="true">
<option value="all">全部应用</option></select>
</div>
<nav class="tabs side-nav"><button type="button" class="side-group-toggle" data-group="overview" aria-expanded="true"><span>概览</span><span class="sg-chev">▾</span></button><div class="side-items" data-group-items="overview"><button data-tab="dash" class="on"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="3" y="3" width="7" height="9" rx="1"/><rect x="14" y="3" width="7" height="5" rx="1"/><rect x="14" y="12" width="7" height="9" rx="1"/><rect x="3" y="16" width="7" height="5" rx="1"/></svg>仪表盘</button><button data-tab="dash" data-anchor="dashAlerts" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M12 3l10 18H2z"/><path d="M12 10v5M12 18h.01"/></svg>待处理</button></div><button type="button" class="side-group-toggle" data-group="license" aria-expanded="true"><span>授权</span><span class="sg-chev">▾</span></button><div class="side-items" data-group-items="license"><button data-tab="codes" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><circle cx="8" cy="15" r="4"/><path d="M11 12l9-9M17 4l3 3M14 7l3 3"/></svg>激活码</button><button data-tab="ent" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M12 3l7 3v5c0 5-3 8-7 10-4-2-7-5-7-10V6z"/><path d="M9 12l2 2 4-4"/></svg>权益</button><button data-tab="devices" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="7" y="2" width="10" height="20" rx="2"/><path d="M11 18h2"/></svg>设备</button></div><button type="button" class="side-group-toggle" data-group="trade" aria-expanded="true"><span>交易</span><span class="sg-chev">▾</span></button><div class="side-items" data-group-items="trade"><button data-tab="orders" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M6 3h12v18l-2-1.5L14 21l-2-1.5L10 21l-2-1.5L6 21z"/><path d="M9 8h6M9 12h6"/></svg>订单</button><button data-tab="reports" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M4 20V10M10 20V4M16 20v-8M22 20H2"/></svg>报表</button><button data-tab="sync" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M21 12a9 9 0 1 1-2.6-6.4M21 3v6h-6"/></svg>爱发电同步</button></div><button type="button" class="side-group-toggle" data-group="apps" aria-expanded="true"><span>应用</span><span class="sg-chev">▾</span></button><div class="side-items" data-group-items="apps"><button data-tab="apps" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M12 3l9 5-9 5-9-5z"/><path d="M3 13l9 5 9-5"/></svg>应用管理</button><button data-tab="apps" data-anchor="appAnnouncement" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M3 11l14-6v14L3 13z"/><path d="M7 13v6"/></svg>公告与版本</button></div><button type="button" class="side-group-toggle" data-group="system" aria-expanded="true"><span>系统</span><span class="sg-chev">▾</span></button><div class="side-items" data-group-items="system"><button data-tab="system" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9l2.2 2.2M16.9 16.9l2.2 2.2M19.1 4.9l-2.2 2.2M7.1 16.9l-2.2 2.2"/></svg>系统状态</button><button data-tab="audit" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M8 6h13M8 12h13M8 18h13M3.5 6h.01M3.5 12h.01M3.5 18h.01"/></svg>审计日志</button><button data-tab="security" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="4" y="11" width="16" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/></svg>登录安全</button><button data-tab="users" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><circle cx="9" cy="8" r="3.5"/><path d="M3 20c0-3.3 2.7-5 6-5s6 1.7 6 5M16 5.5a3.5 3.5 0 0 1 0 5.6M18.5 15.4c1.6.7 2.5 2.2 2.5 4.6"/></svg>用户管理</button><button data-tab="sync" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M21 12a9 9 0 1 1-2.6-6.4M21 3v6h-6"/></svg>同步日志</button><button data-tab="selftest" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><circle cx="12" cy="12" r="9"/><path d="M8 12l3 3 5-6"/></svg>接口自测</button><button data-tab="maintenance" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="3" y="4" width="18" height="5" rx="1"/><path d="M5 9v11h14V9M10 13h4"/></svg>备份与清理</button><button data-tab="appearance" class=""><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M19.1 4.9l-1.4 1.4M6.3 17.7l-1.4 1.4"/></svg>外观设置</button></div></nav>
<div class="sidebar-foot"><button id="logoutBtn"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M9 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h4"/><path d="M16 17l5-5-5-5M21 12H9"/></svg>退出登录</button></div>
</aside>
<div class="scrim" id="sidebarScrim"></div>
<div class="content">
<header class="topbar"><div class="topbar-inner">
<button class="burger" id="burgerBtn" aria-label="打开菜单">☰</button>
<nav class="crumb"><span class="crumb-root">授权后台</span><span class="sep">/</span><span class="topbar-title" id="topbarTitle">仪表盘</span></nav>
<div class="topbar-spacer"></div>
<div class="global-search"><input id="globalSearch" type="search" placeholder="搜索激活码后四位 / 订单号" autocomplete="off"></div>
<select id="themeSel" aria-label="外观" style="width:auto">
<option value="system">跟随系统</option><option value="light">浅色</option>
<option value="dark">深色</option></select>
<span class="muted" id="meInfo" style="font-size:13px;white-space:nowrap"></span>
<button class="ghost small" id="logoutBtnTop">退出登录</button>
</div></header>
<main>
<div class="page-head"><div class="page-head-main"><h1 class="page-title" id="pageTitle">仪表盘</h1>
<p class="page-sub" id="pageSub">收入、库存与激活情况</p></div></div>
<section id="tab-dash">
<div id="dashAlerts" class="dash-alerts"></div>
<div class="group-title dash-g-rev">收入</div>
<div class="card dash-revenue"><div id="revenue" class="grid"></div>
<p class="muted" id="revenueNote" style="margin:12px 0 0"></p></div>
<div class="card flush dash-sync"><div class="srow"><div class="icon-box">↻</div>
<div class="sr-main"><div class="sr-title">立即同步爱发电</div>
<div class="sr-sub" id="syncInfo"></div></div>
<button class="ghost small" id="syncBtn">立即同步</button></div></div>
<div class="group-title dash-g-revdetail">收入细项</div>
<div class="card dash-revdetail"><div class="grid" id="revenueDetail"></div>
<p class="muted" id="revenueDetailNote" style="margin:12px 0 0"></p></div>
<div class="group-title dash-g-act">激活</div>
<div class="card dash-overview"><div id="overview" class="grid"></div>
<p class="muted" id="rateNote" style="margin:12px 0 0"></p></div>
<div class="group-title dash-g-inv">库存</div>
<div class="card flush dash-inventory"><div id="inventory"></div></div>
<div class="group-title dash-g-cmp">周期对比</div>
<div class="card dash-cmp"><div class="cmp-grid" id="periodCmp"></div>
<p class="muted" style="margin:12px 0 0">收入为已收款订单毛额；涨跌与上一周期比。</p></div>
<div class="group-title dash-g-funnel">转化与套餐占比</div>
<div class="card dash-funnel"><div id="funnelBox"></div>
<div style="height:14px"></div><div id="planDonut"></div></div>
<div class="group-title dash-g-trend">趋势</div>
<div class="card dash-trend"><div class="row" style="align-items:center">
<div class="seg" id="trendSeg"><button data-days="7">近 7 天</button><button data-days="30" class="on">近 30 天</button></div>
</div><div class="chart-wrap" id="trendChart"></div>
<div class="chart-legend"><span><span class="dot" style="background:var(--chart-primary)"></span>每日激活（个）</span>
<span><span class="dot" style="background:var(--chart-bar)"></span>每日收入（元）</span></div>
<p class="muted" id="trendSummary" style="margin:10px 0 0"></p></div>
<div class="group-title dash-g-activity">最近动态</div>
<div class="card flush dash-activity"><div id="recentActivity"></div></div>
<div class="group-title dash-g-recent">最近订单</div>
<div class="card flush dash-recent"><div id="recentOrders"></div></div>
</section>

<section id="tab-codes" style="display:none">
<div class="group-title">批量生成</div>
<div class="card"><div class="fields fields-3">
<div class="field"><label>应用</label><select id="genApp">
<option value="todays">Todays</option></select></div>
<div class="field"><label>套餐</label><select id="genPlan">
<option value="monthly">月付 31 天（¥6）</option>
<option value="yearly">年付 365 天（¥60）</option>
<option value="quarterly">季付 93 天</option>
<option value="lifetime">终身</option>
<option value="gift">赠送 31 天</option>
<option value="promo">活动 7 天</option>
<option value="trial">试用 7 天</option></select></div>
<div class="field"><label>数量（1–500）</label><input id="genCount" type="number" value="50" min="1" max="500"></div>
<div class="field"><label>批次（可空，自动生成）</label><input id="genBatch" placeholder="如 afdian-202612"></div>
<div class="field"><label>渠道标记</label><input id="genChannel" value="afdian"></div>
<div class="field"><label>未用码过期天数（可空 = 不过期）</label><input id="genExpireDays" type="number" min="1"></div>
<div class="field"><label>备注 / 标签（可空，如渠道、活动名）</label><input id="genNote" placeholder="如 春节活动"></div>
</div>
<label class="check-row"><span class="cr-text"><span class="cr-title">生成后补货到爱发电</span>
<span class="cr-sub" style="display:block">追加到对应方案的自动随机回复</span></span>
<input type="checkbox" id="genRestock"></label>
<div class="form-actions"><button id="genBtn" class="btn-main">生成激活码</button></div>
<div id="genResult" style="margin-top:14px"></div></div>
<div class="group-title">导入已有激活码</div>
<div class="card"><div class="field"><label>粘贴激活码（一行一个，可带说明文字）</label>
<textarea id="importCodes" rows="4" placeholder="TODAYS-M-XXXX-XXXX-XXXX"></textarea></div>
<div class="fields"><div class="field"><label>套餐（留空按码前缀识别）</label>
<select id="importPlan"><option value="">按前缀识别</option>
<option value="monthly">月付</option><option value="yearly">年付</option>
<option value="quarterly">季付</option><option value="lifetime">终身</option>
<option value="gift">赠送</option><option value="promo">活动</option>
<option value="trial">试用</option></select></div>
<div class="field"><label>备注（可空）</label><input id="importNote" placeholder="如 旧系统迁移"></div></div>
<div class="form-actions"><button id="importBtn" class="btn-main">导入并查重</button></div>
<div id="importResult" style="margin-top:12px"></div></div>
<div class="group-title">激活码列表</div>
<div class="card"><div class="fields">
<div class="field"><label>套餐</label><select id="fPlan"><option value="">全部套餐</option>
<option value="monthly">月付</option><option value="yearly">年付</option>
<option value="quarterly">季付</option><option value="lifetime">终身</option>
<option value="gift">赠送</option><option value="promo">活动</option>
<option value="trial">试用</option></select></div>
<div class="field"><label>状态</label><select id="fStatus"><option value="">全部状态</option>
<option value="unused">未激活</option><option value="used">已激活</option>
<option value="expired">已过期</option><option value="revoked">已作废</option></select></div></div>
<div class="fields"><div class="field"><label>搜索</label><input id="fQ" placeholder="后四位 / 设备 / 订单号 / 批次 / 备注"></div>
<div class="field"><label>批次</label><input id="fBatch" placeholder="输入批次号精确筛选"></div></div>
<div class="row toolbar"><button id="searchCodesBtn">查询</button>
<span class="toolbar-spacer"></span>
<button class="ghost" id="exportBtn">导出 CSV</button>
<button class="ghost" id="cleanupCodesBtn">一键清理已作废</button>
<button class="ghost" id="saveCodesFilterBtn">保存常用筛选</button>
<span class="toolbar-divider" aria-hidden="true"></span>
<button class="danger" id="revokeBatchBtn">整批作废</button></div>
<p class="muted" style="margin:10px 0 0">已作废、已过期的记录可以删除；未使用和有效权益不能直接删，先作废再删。</p></div>
<div class="card flush"><div class="bulk-bar" id="bulkBar">
<span class="bulk-n" id="bulkN"></span>
<button class="danger small" id="bulkRevokeBtn">作废选中</button>
<button class="danger small" id="bulkDeleteBtn">删除选中</button>
<button class="ghost small" id="bulkExportBtn">导出选中</button>
<button class="ghost small" id="bulkClearBtn">取消选择</button></div>
<div id="codesList"></div><div class="pager" id="codesPager"></div></div>
</section>

<section id="tab-orders" style="display:none">
<div class="group-title">筛选</div>
<div class="card"><div class="field"><label>搜索</label>
<input id="orderQ" placeholder="订单号 / 买家昵称"></div>
<div class="fields"><div class="field"><label>状态</label><select id="orderFilter">
<option value="all">全部</option><option value="unmatched">未关联码</option>
<option value="unactivated">已发码未激活</option>
<option value="activated">已激活</option>
<option value="refunded">已标记退款</option></select></div>
<div class="field"><label>套餐</label><select id="orderPlan">
<option value="">全部套餐</option><option value="monthly">月付</option>
<option value="yearly">年付</option><option value="quarterly">季付</option>
<option value="lifetime">终身</option><option value="gift">赠送</option>
<option value="promo">活动</option><option value="trial">试用</option></select></div></div>
<div class="row toolbar"><button id="searchOrdersBtn">查询订单</button>
<span class="toolbar-spacer"></span>
<button class="ghost" id="saveOrdersFilterBtn">保存常用筛选</button></div></div>
<div class="group-title">对账汇总（当前筛选）</div>
<div class="card"><div class="grid" id="orderSummary"></div>
<p class="muted" style="margin:12px 0 0">手续费与到手为按爱发电 6% 估算，实际以爱发电结算为准。</p></div>
<div class="group-title">订单列表</div>
<div class="card flush"><div id="ordersList"></div><div class="pager" id="ordersPager"></div></div>
</section>

<section id="tab-ent" style="display:none">
<div class="group-title">查询</div>
<div class="card"><div class="field"><label>查询方式</label>
<select id="entType"><option value="device">按 device_id</option>
<option value="last4">按激活码后四位</option></select></div>
<div class="field"><label>查询内容</label>
<input id="entQ" placeholder="输入 device_id 或后四位"></div>
<div class="form-actions"><button id="entBtn" class="btn-main">查询权益</button></div>
<div style="height:14px"></div>
<div class="seg" id="entSeg"><button data-filter="expiring">7 天内到期</button><button data-filter="expiring30">30 天内到期</button><button data-filter="active">当前有效</button><button data-filter="expired">已过期</button><button data-filter="unrenewed">过期未续费</button></div>
</div>
<div id="entResult"></div>
</section>

<section id="tab-devices" style="display:none">
<div class="group-title">设备搜索</div>
<div class="card"><div class="fields">
<div class="field"><label>device_id 关键词</label>
<input id="deviceQ" placeholder="输入设备 ID 的一部分"></div>
<div class="field"><label>只看异常</label><select id="deviceFlagged">
<option value="">全部设备</option><option value="1">转移频繁 / 多码 / 多应用</option>
</select></div></div>
<div class="form-actions"><button id="deviceSearchBtn" class="btn-main">查询设备</button></div></div>
<div class="group-title">设备列表</div>
<div class="card flush"><div id="devicesList"></div><div class="pager" id="devicesPager"></div></div>
<div id="deviceDetail"></div>
</section>

<section id="tab-apps" style="display:none">
<div class="group-title">全部应用</div>
<div class="card" style="padding-bottom:6px"><div class="field">
<label>搜索应用</label>
<input id="appsSearch" type="search" placeholder="按名称或 slug 过滤" autocomplete="off">
</div></div>
<div class="card flush"><div id="appsList"></div></div>
<div class="group-title">新建 / 编辑应用</div>
<div class="card"><div class="fields fields-3">
<div class="field"><label>应用 slug（小写字母/数字/连字符）</label>
<input id="appId" placeholder="example"></div>
<div class="field"><label>名称</label><input id="appName" placeholder="Example"></div>
<div class="field"><label>包名</label><input id="appPackage" placeholder="com.example.app"></div>
<div class="field"><label>平台</label><input id="appPlatform" placeholder="android"></div>
<div class="field"><label>爱发电购买链接</label>
<input id="appAfdian" placeholder="https://afdian.com/a/..."></div>
<div class="field"><label>状态</label><select id="appStatus">
<option value="active">启用</option><option value="disabled">停用</option></select></div>
<div class="field"><label>月付价格（元）</label><input id="appMonthlyPrice" type="number" step="0.01"></div>
<div class="field"><label>月付天数</label><input id="appMonthlyDays" type="number"></div>
<div class="field"><label>年付价格（元）</label><input id="appYearlyPrice" type="number" step="0.01"></div>
<div class="field"><label>年付天数</label><input id="appYearlyDays" type="number"></div>
<div class="field"><label>月付爱发电 plan_id（可空）</label><input id="appMonthlyPlanId"></div>
<div class="field"><label>年付爱发电 plan_id（可空）</label><input id="appYearlyPlanId"></div>
<div class="field"><label>公告（可空）</label><input id="appAnnouncement"></div>
<div class="field"><label>最低版本（可空，低于此版强制更新）</label><input id="appMinVersion"></div>
<div class="field"><label>最新版本（可空）</label><input id="appLatestVersion"></div>
<div class="field"><label>强制更新提示文案（可空）</label><input id="appForceMsg" placeholder="如 请更新到最新版后继续使用"></div>
</div>
<div class="form-actions"><button id="appSaveBtn" class="btn-main">保存应用</button></div>
<div id="appSaveResult" style="margin-top:12px"></div>
<p class="muted" style="margin:12px 0 0">新软件接入：这里建应用 → 激活码页选该应用生成码 →
App 里填 app slug 与 API 地址 https://api.afdian.kusteo.com 即可。</p></div>
</section>

<section id="tab-audit" style="display:none">
<div class="group-title">筛选</div>
<div class="card"><div class="fields">
<div class="field"><label>操作类型</label><select id="auditAction"><option value="">全部类型</option><option value="delete_codes">删除激活码记录</option></select></div>
<div class="field"><label>搜索</label><input id="auditQ" placeholder="目标 / 详情关键词"></div></div>
<div class="form-actions"><button id="auditSearchBtn" class="btn-main">查询</button></div></div>
<div class="group-title">最近操作</div>
<div class="card flush"><div id="auditList"></div><div class="pager" id="auditPager"></div></div>
</section>

<section id="tab-reports" style="display:none">
<div class="group-title">月度报表</div>
<div class="card"><div class="fields">
<div class="field"><label>月份</label><input id="reportMonth" type="month"></div></div>
<div class="form-actions"><button id="reportBtn" class="btn-main">下载月报 CSV</button></div>
<p class="muted" style="margin:12px 0 0">按应用汇总订单、收入、手续费估算、退款、激活与生成数。</p></div>
</section>
<section id="tab-sync" style="display:none">
<div class="group-title">同步状态与日志</div>
<div class="card flush"><div id="syncLog"></div></div>
</section>
<section id="tab-security" style="display:none">
<div class="group-title">登录记录与锁定</div>

<div class="card flush"><div id="loginHistory"></div></div>
</section>
<section id="tab-selftest" style="display:none">
<div class="group-title">接口自测</div>
<div class="card"><p class="muted" style="margin:0 0 12px">检查数据库、套餐配置、激活校验路径、密钥与同步状态。测试码只做格式与哈希校验，不消耗真实码。</p>
<div class="form-actions"><button id="selftestBtn" class="btn-main">开始自测</button></div>
<div id="selftestResult" style="margin-top:12px"></div></div>
</section>
<section id="tab-maintenance" style="display:none">
<div class="group-title">数据保留与清理</div>
<div class="card"><div class="fields">
<div class="field"><label>审计日志保留天数</label>
<input id="auditKeepDays" type="number" value="180" min="7"></div></div>
<label class="check-row"><span class="cr-text"><span class="cr-title">过期码自动归档</span>
<span class="cr-sub" style="display:block">默认关。开启后定时任务清理过期/作废超过 90 天的记录，审计里留痕。</span></span>
<input type="checkbox" id="autoArchive"></label>
<div class="row toolbar"><button class="danger" id="cleanupBtn">按保留天数清理</button>
<button class="ghost" id="archiveNowBtn">立即归档过期码</button></div>
<div id="cleanupResult" style="margin-top:12px"></div></div>
<div class="group-title">数据导出</div>
<div class="card">
<div class="row toolbar"><button id="backupBtn">下载全量备份 JSON</button>
<button class="ghost" id="sysExportBtn">导出激活码 CSV</button></div>
<p class="muted" style="margin:12px 0 0">备份含应用、套餐、激活码（只有哈希，还原不出原文）、订单与审计记录，不含任何密钥。建议定期下载一份存好。</p></div>
</section>
<section id="tab-appearance" style="display:none">
<div class="group-title">外观</div>
<div class="card"><div class="field"><label>主题</label>
<select id="themeSelPage"><option value="system">跟随系统</option>
<option value="light">浅色</option><option value="dark">深色</option></select></div>
<p class="muted" style="margin:12px 0 0">选择会保存在本机浏览器。快捷键：按 / 聚焦搜索，按 g 再按字母切页（d 仪表盘、c 激活码、o 订单、e 权益、v 设备、a 应用、l 审计、s 系统）。</p></div>
</section>
<section id="tab-users" style="display:none">
<div class="group-title">我的账号</div>
<div class="card"><div id="accountInfo"></div>
<div id="accountActions"></div>
<div id="accountResult" style="margin-top:12px"></div></div>
<div id="usersManage">
<div class="group-title">新建用户</div>
<div class="card"><div class="fields fields-3">
<div class="field"><label>用户名（小写字母/数字/._-，3–32 位）</label>
<input id="newUsername" placeholder="example" autocomplete="off"></div>
<div class="field"><label>初始密码（至少 8 位）</label>
<input id="newUserPassword" type="password" autocomplete="new-password"></div>
<div class="field"><label>角色</label><select id="newUserRole">
<option value="viewer">viewer 只读</option>
<option value="admin">admin 日常运营</option>
<option value="owner">owner 全权</option></select></div>
</div>
<div class="form-actions"><button id="createUserBtn" class="btn-main">创建用户</button></div>
<p class="muted" style="margin:12px 0 0">owner 全权（含用户管理）；admin 可运营激活码、订单、权益与应用；viewer 只读。初始密码请通过安全渠道告知本人，登录后在「我的账号」修改并开启两步验证。</p></div>
<div class="group-title">全部用户</div>
<div class="card flush"><div id="usersList"></div></div>
</div>
</section>
<section id="tab-system" style="display:none">
<div class="group-title">运行状态</div>
<div class="card flush"><div id="systemInfo"></div></div>
</section>
</main>
</div></div>
<div id="undoToast" class="undo-toast" style="display:none"></div>
<div class="modal-scrim" id="modalScrim"><div class="modal-box" id="modalBox"></div></div>
<script>
var lastGenerated = null;
var currentApp = 'all';
var appsCache = [];
function appQuery() {
  return currentApp && currentApp !== 'all'
    ? 'app=' + encodeURIComponent(currentApp) : '';
}
function withApp(path) {
  var q = appQuery();
  if (!q) return path;
  return path + (path.indexOf('?') >= 0 ? '&' : '?') + q;
}
async function loadAppsInner() {
  var r = await api('/admin/apps');
  appsCache = r.data.apps || [];
  var sw = document.getElementById('appSwitch');
  var cur = sw.value || 'all';
  sw.innerHTML = '<option value="all">全部应用</option>' + appsCache.map(function (a) {
    return '<option value="' + esc(a.id) + '">' + esc(a.name) +
      (a.status === 'disabled' ? '（已停用）' : '') + '</option>';
  }).join('');
  sw.value = appsCache.some(function (a) { return a.id === cur; }) ? cur : 'all';
  currentApp = sw.value;
  var gen = document.getElementById('genApp');
  gen.innerHTML = appsCache.filter(function (a) { return a.status !== 'disabled'; })
    .map(function (a) {
      return '<option value="' + esc(a.id) + '">' + esc(a.name) + '</option>';
    }).join('');
  if (currentApp !== 'all') gen.value = currentApp;
  updateAppPickerLabel();
  renderAppPicker();
  renderAppsList();
}
function updateAppPickerLabel() {
  var a = appsCache.filter(function (x) { return x.id === currentApp; })[0];
  document.getElementById('appPickerName').textContent =
    currentApp === 'all' ? '全部应用' : (a ? a.name : currentApp);
  document.getElementById('appPickerSub').textContent =
    currentApp === 'all' ? '汇总' : currentApp;
}
function renderAppPicker() {
  var q = (document.getElementById('appSearch').value || '').trim().toLowerCase();
  var list = appsCache.filter(function (a) {
    return !q || a.name.toLowerCase().indexOf(q) >= 0 ||
      a.id.toLowerCase().indexOf(q) >= 0;
  });
  var html = '';
  if (!q || '全部应用'.indexOf(q) >= 0) {
    html += '<button type="button" class="app-opt' +
      (currentApp === 'all' ? ' on' : '') + '" data-pick-app="all">' +
      '<span class="ao-main"><span class="ao-name">全部应用</span>' +
      '<span class="ao-slug">汇总查看全部软件</span></span></button>';
  }
  html += list.map(function (a) {
    return '<button type="button" class="app-opt' +
      (currentApp === a.id ? ' on' : '') + '" data-pick-app="' + esc(a.id) + '">' +
      '<span class="ao-main"><span class="ao-name">' + esc(a.name) + '</span>' +
      '<span class="ao-slug">' + esc(a.id) + '</span></span>' +
      (a.status === 'disabled'
        ? '<span class="tag red">已停用</span>'
        : '<span class="tag green">启用中</span>') + '</button>';
  }).join('');
  document.getElementById('appPickerList').innerHTML =
    html || '<div class="app-empty">没有匹配的应用，换个关键词试试。</div>';
  document.querySelectorAll('[data-pick-app]').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var sw = document.getElementById('appSwitch');
      sw.value = btn.getAttribute('data-pick-app');
      sw.dispatchEvent(new Event('change'));
      closeAppPanel();
    });
  });
}
function closeAppPanel() {
  document.getElementById('appPanel').classList.remove('open');
}
function renderAppsList() {
  var box = document.getElementById('appsList');
  if (!box) return;
  var qEl = document.getElementById('appsSearch');
  var q = qEl ? qEl.value.trim().toLowerCase() : '';
  var shown = appsCache.filter(function (a) {
    return !q || a.name.toLowerCase().indexOf(q) >= 0 ||
      a.id.toLowerCase().indexOf(q) >= 0;
  });
  box.innerHTML = shown.length
    ? '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>应用</th><th>包名 / 平台</th>' +
      '<th>套餐价格</th><th class="num">未用库存</th><th class="num">已激活</th>' +
      '<th class="num">当前有效</th><th class="num">收入</th><th>状态</th><th></th>' +
      '</tr></thead><tbody>' + shown.map(function (a) {
        var monthly = (a.plans || []).filter(function (x) { return x.plan === 'monthly'; })[0] || {};
        var yearly = (a.plans || []).filter(function (x) { return x.plan === 'yearly'; })[0] || {};
        var st = a.stats || {};
        return '<tr><td><b>' + esc(a.name) + '</b><span class="sub mono">' + esc(a.id) +
          '</span></td>' +
          '<td>' + esc(a.package_name || '-') + '<span class="sub">' +
          esc(a.platform || '-') + ' · ' + esc(a.afdian_url || '未填爱发电链接') + '</span></td>' +
          '<td>月付 ' + money(monthly.price_cny) + ' / ' + (monthly.duration_days || '-') +
          ' 天<span class="sub">年付 ' + money(yearly.price_cny) + ' / ' +
          (yearly.duration_days || '-') + ' 天</span></td>' +
          '<td class="num">' + (st.unused || 0) + '</td>' +
          '<td class="num">' + (st.activated || 0) + '</td>' +
          '<td class="num">' + (st.active_entitlements || 0) + '</td>' +
          '<td class="num">' + money(st.revenue_cny) +
          '<span class="sub">' + (st.orders || 0) + ' 单</span></td>' +
          '<td>' + (a.status === 'disabled'
            ? '<span class="tag red">已停用</span>'
            : '<span class="tag green">启用中</span>') + '</td>' +
          '<td class="acts"><button class="ghost small" data-edit-app="' + esc(a.id) +
          '">编辑</button>' + (a.id === 'todays' ? '' :
          '<button class="ghost small" data-toggle-app="' + esc(a.id) + '">' +
          (a.status === 'disabled' ? '启用' : '停用') + '</button>') + '</td></tr>';
      }).join('') + '</tbody></table></div>'
    : emptyBox(q ? '没有匹配的应用。' : '暂无应用。');
  box.querySelectorAll('[data-toggle-app]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      var a = appsCache.filter(function (x) {
        return x.id === btn.getAttribute('data-toggle-app');
      })[0];
      if (!a) return;
      var disabling = a.status !== 'disabled';
      if (!await confirmBox(disabling ? '停用 ' + a.name + '？' : '启用 ' + a.name + '？',
        disabling ? '停用后该应用的激活码不能再激活，已开通权益不受影响。'
          : '启用后该应用的激活码可以正常激活。',
        disabling ? '确认停用' : '确认启用')) return;
      var monthly = (a.plans || []).filter(function (x) { return x.plan === 'monthly'; })[0] || {};
      var yearly = (a.plans || []).filter(function (x) { return x.plan === 'yearly'; })[0] || {};
      await busyBtn(btn, disabling ? '停用中…' : '启用中…', function () {
        return api('/admin/apps', { method: 'POST', body: JSON.stringify({
        id: a.id, name: a.name, package_name: a.package_name,
        platform: a.platform, afdian_url: a.afdian_url,
        announcement: a.announcement, min_app_version: a.min_app_version,
        latest_version: a.latest_version,
        force_update_message: a.force_update_message,
        status: disabling ? 'disabled' : 'active',
        plans: [
          { plan: 'monthly', price_cny: monthly.price_cny,
            price_display: monthly.price_display,
            duration_days: monthly.duration_days || 31,
            purchasable: monthly.purchasable !== false,
            afdian_plan_id: monthly.afdian_plan_id },
          { plan: 'yearly', price_cny: yearly.price_cny,
            price_display: yearly.price_display,
            duration_days: yearly.duration_days || 365,
            purchasable: yearly.purchasable !== false,
            afdian_plan_id: yearly.afdian_plan_id },
        ] }) });
      });
      await loadApps(); loadDash();
    });
  });
  box.querySelectorAll('[data-edit-app]').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var a = appsCache.filter(function (x) {
        return x.id === btn.getAttribute('data-edit-app');
      })[0];
      if (!a) return;
      var monthly = (a.plans || []).filter(function (x) { return x.plan === 'monthly'; })[0] || {};
      var yearly = (a.plans || []).filter(function (x) { return x.plan === 'yearly'; })[0] || {};
      document.getElementById('appId').value = a.id;
      document.getElementById('appName').value = a.name || '';
      document.getElementById('appPackage').value = a.package_name || '';
      document.getElementById('appPlatform').value = a.platform || '';
      document.getElementById('appAfdian').value = a.afdian_url || '';
      document.getElementById('appStatus').value = a.status || 'active';
      document.getElementById('appMonthlyPrice').value = monthly.price_cny == null ? '' : monthly.price_cny;
      document.getElementById('appMonthlyDays').value = monthly.duration_days || '';
      document.getElementById('appYearlyPrice').value = yearly.price_cny == null ? '' : yearly.price_cny;
      document.getElementById('appYearlyDays').value = yearly.duration_days || '';
      document.getElementById('appMonthlyPlanId').value = monthly.afdian_plan_id || '';
      document.getElementById('appYearlyPlanId').value = yearly.afdian_plan_id || '';
      document.getElementById('appAnnouncement').value = a.announcement || '';
      document.getElementById('appMinVersion').value = a.min_app_version || '';
      document.getElementById('appLatestVersion').value = a.latest_version || '';
      document.getElementById('appForceMsg').value = a.force_update_message || '';
      window.scrollTo({ top: document.body.scrollHeight, behavior: 'smooth' });
    });
  });
}
function esc(s) {
  return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) {
    return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
  });
}
function fmtTime(s) { return s ? String(s).slice(0, 16).replace('T', ' ') : '-'; }
function money(n) { return '¥' + Number(n || 0).toFixed(2); }
async function api(path, opts) {
  opts = opts || {};
  opts.headers = Object.assign(
    { 'content-type': 'application/json', 'x-admin-request': '1' }, opts.headers || {});
  var resp = await fetch(path, opts);
  if (resp.status === 401) { location.reload(); throw new Error('unauthorized'); }
  return { status: resp.status, data: await resp.json() };
}

// ---------- 骨架屏与加载状态 ----------
function skelBlock(w, h) {
  return '<span class="skel" style="width:' + w + (h ? ';height:' + h : '') +
    '"></span>';
}
function skelStats(n) {
  var out = '';
  for (var i = 0; i < n; i++) {
    out += '<div class="stat skel-stat"><span class="skel skel-label"></span>' +
      '<span class="skel skel-num"></span></div>';
  }
  return out;
}
function skelTable(heads, rows, tall) {
  var widths = ['72%', '54%', '64%', '44%', '58%', '66%', '48%', '60%', '40%', '52%'];
  var body = '';
  for (var r = 0; r < rows; r++) {
    body += '<tr>';
    for (var c = 0; c < heads.length; c++) {
      body += '<td>' + skelBlock(widths[(r + c) % widths.length]) + '</td>';
    }
    body += '</tr>';
  }
  return '<div class="tbl-wrap" aria-hidden="true"><table class="tbl skel-tbl' +
    (tall ? ' tall' : '') + '"><thead><tr>' +
    heads.map(function (h) { return '<th>' + h + '</th>'; }).join('') +
    '</tr></thead><tbody>' + body + '</tbody></table></div>';
}
function skelSrows(n) {
  var out = '<div class="skel-srows" aria-hidden="true">';
  for (var i = 0; i < n; i++) {
    out += '<div class="srow"><div class="sr-main">' + skelBlock('') +
      skelBlock('') + '</div><div class="sr-value">' + skelBlock('') +
      '</div></div>';
  }
  return out + '</div>';
}
function setBusy(id, busy) {
  var el = document.getElementById(id);
  if (!el) return;
  if (busy) el.setAttribute('aria-busy', 'true');
  else el.removeAttribute('aria-busy');
}
function loadErrorHtml(retry) {
  return '<div class="load-error" role="alert"><div class="le-text">' +
    '<b>加载失败</b>数据没拉下来，检查网络后重试。</div>' +
    '<button class="ghost small" data-retry="' + retry + '">重试</button></div>';
}
function dashSkeleton() {
  document.getElementById('dashAlerts').innerHTML =
    '<span class="sr-only" role="status">正在加载仪表盘…</span>';
  document.getElementById('revenue').innerHTML = skelStats(9);
  document.getElementById('revenueNote').innerHTML = skelBlock('46%', '12px');
  document.getElementById('syncInfo').innerHTML = skelBlock('62%', '12px');
  document.getElementById('overview').innerHTML = skelStats(7);
  document.getElementById('rateNote').innerHTML = skelBlock('38%', '12px');
  document.getElementById('inventory').innerHTML = skelTable(
    ['套餐', '未用库存', '爱发电待发', '本地未上架', '状态', ''], 7, true);
  document.getElementById('periodCmp').innerHTML = [0, 1, 2].map(function () {
    return '<div class="cmp skel-cmp"><span class="skel skel-label"></span>' +
      '<span class="skel skel-num"></span><span class="skel skel-sub"></span></div>';
  }).join('');
  document.getElementById('funnelBox').innerHTML =
    '<div class="skel-funnel" aria-hidden="true">' +
    skelBlock('88%') + skelBlock('72%') + skelBlock('56%') + skelBlock('44%') +
    '</div>';
  document.getElementById('planDonut').innerHTML =
    '<div class="skel-donut" aria-hidden="true"><span class="skel skel-ring"></span>' +
    '<div class="skel-legend">' + skelBlock('82%') + skelBlock('68%') +
    skelBlock('54%') + '</div></div>';
  document.getElementById('trendChart').innerHTML =
    '<span class="skel skel-chart" aria-hidden="true"></span>';
  document.getElementById('trendSummary').innerHTML = skelBlock('52%', '12px');
  document.getElementById('recentActivity').innerHTML =
    skelTable(['操作', '详情', '时间'], 5);
  document.getElementById('recentOrders').innerHTML = skelTable(
    ['买家 / 订单号', '应用', '套餐', '金额', '状态', '下单时间', '发出码', '到期', ''],
    5, true);
}
function codesSkeleton() {
  document.getElementById('codesList').innerHTML =
    '<span class="sr-only" role="status">正在加载激活码…</span>' +
    '<p class="count-line">' + skelBlock('120px', '12px') + '</p>' +
    skelTable(['', '激活码', '应用', '套餐', '状态', '批次 / 渠道', '设备',
      '到期', '转移', ''], 8, true);
  updateBulkBar();
}
function ordersSkeleton() {
  document.getElementById('orderSummary').innerHTML = skelStats(5);
  document.getElementById('ordersList').innerHTML =
    '<span class="sr-only" role="status">正在加载订单…</span>' +
    skelTable(['买家 / 订单号', '应用', '套餐', '金额', '状态', '下单时间',
      '发出码', '到期', ''], 8, true);
}
function entSkeleton() {
  document.getElementById('entResult').innerHTML =
    '<div class="group-title">' + skelBlock('140px', '15px') + '</div>' +
    '<div class="card flush"><span class="sr-only" role="status">' +
    '正在加载权益…</span>' +
    skelTable(['激活码', '应用', '套餐', '状态', '设备', '到期', '转移', ''],
      6, true) + '</div>';
}
function appsSkeleton() {
  document.getElementById('appsList').innerHTML =
    '<span class="sr-only" role="status">正在加载应用…</span>' +
    skelTable(['应用', '包名 / 平台', '套餐价格', '未用库存', '已激活',
      '当前有效', '收入', '状态', ''], 4, true);
  document.getElementById('appPickerList').innerHTML =
    '<div class="skel-srows" aria-hidden="true">' +
    [0, 1, 2].map(function () {
      return '<div class="srow" style="min-height:52px;padding:8px 10px">' +
        '<div class="sr-main">' + skelBlock('') + skelBlock('') +
        '</div></div>';
    }).join('') + '</div>';
}
function auditSkeleton() {
  document.getElementById('auditList').innerHTML =
    '<span class="sr-only" role="status">正在加载审计记录…</span>' +
    skelTable(['操作', '操作人', '应用', '详情', '时间'], 8);
}
function systemSkeleton() {
  document.getElementById('systemInfo').innerHTML =
    '<span class="sr-only" role="status">正在加载系统状态…</span>' +
    skelSrows(5);
}
var PAGE_ERROR = {
  dash: function () {
    ['revenue', 'overview', 'inventory', 'periodCmp', 'funnelBox',
      'planDonut', 'trendChart', 'recentActivity', 'recentOrders']
      .forEach(function (id) { document.getElementById(id).innerHTML = ''; });
    document.getElementById('revenueNote').textContent = '';
    document.getElementById('rateNote').textContent = '';
    document.getElementById('trendSummary').textContent = '';
    document.getElementById('syncInfo').textContent = '';
    document.getElementById('dashAlerts').innerHTML =
      '<div class="card flush">' + loadErrorHtml('loadDash') + '</div>';
  },
  codes: function () {
    document.getElementById('codesList').innerHTML = loadErrorHtml('loadCodes');
    updateBulkBar();
  },
  orders: function () {
    document.getElementById('orderSummary').innerHTML = '';
    document.getElementById('ordersList').innerHTML = loadErrorHtml('loadOrders');
  },
  ent: function () {
    document.getElementById('entResult').innerHTML =
      '<div class="card flush">' + loadErrorHtml('loadEnt') + '</div>';
  },
  apps: function () {
    document.getElementById('appsList').innerHTML = loadErrorHtml('loadApps');
    document.getElementById('appPickerList').innerHTML =
      '<div class="app-empty">应用列表加载失败。</div>';
  },
  audit: function () {
    document.getElementById('auditList').innerHTML = loadErrorHtml('loadAudit');
  },
  system: function () {
    document.getElementById('systemInfo').innerHTML = loadErrorHtml('loadSystem');
  }
};
async function runLoad(tab, skeleton, inner) {
  setBusy('tab-' + tab, true);
  skeleton();
  try {
    return await inner();
  } catch (e) {
    if (e && e.message === 'unauthorized') throw e;
    PAGE_ERROR[tab]();
    return undefined;
  } finally {
    setBusy('tab-' + tab, false);
  }
}
async function loadApps() { return runLoad('apps', appsSkeleton, loadAppsInner); }
async function loadDash() { return runLoad('dash', dashSkeleton, loadDashInner); }
async function loadCodes() { return runLoad('codes', codesSkeleton, loadCodesInner); }
async function loadOrders() { return runLoad('orders', ordersSkeleton, loadOrdersInner); }
async function loadEntList(filter) {
  window._entFilter = filter;
  return runLoad('ent', entSkeleton, function () { return loadEntListInner(filter); });
}
async function loadSystem() { return runLoad('system', systemSkeleton, loadSystemInner); }
async function loadAudit() { return runLoad('audit', auditSkeleton, loadAuditInner); }
async function busyBtn(btn, label, fn) {
  if (!btn || btn.disabled) return undefined;
  var old = btn.innerHTML;
  btn.disabled = true;
  btn.setAttribute('aria-busy', 'true');
  btn.innerHTML = '<span class="btn-spin" aria-hidden="true"></span>' + label;
  try {
    return await fn();
  } finally {
    btn.disabled = false;
    btn.removeAttribute('aria-busy');
    btn.innerHTML = old;
  }
}
document.addEventListener('click', function (e) {
  var btn = e.target.closest ? e.target.closest('[data-retry]') : null;
  if (!btn) return;
  var name = btn.getAttribute('data-retry');
  var loaders = { loadDash: loadDash, loadCodes: loadCodes,
    loadOrders: loadOrders, loadApps: loadApps, loadAudit: loadAudit,
    loadSystem: loadSystem, loadUsers: loadUsers,
    loadEnt: function () {
      return window._entFilter ? loadEntList(window._entFilter)
        : document.getElementById('entBtn').click();
    } };
  if (loaders[name]) busyBtn(btn, '重试中…', loaders[name]);
});
var ACT_NAMES = { generate: '生成激活码', revoke: '作废激活码',
  revoke_batch: '整批作废', revoke_selected: '批量作废',
  delete_codes: '删除激活码记录', unbind: '解绑权益',
  extend: '手动延期', sync: '同步爱发电', restock: '补货到爱发电',
  export: '导出激活码', backup_export: '导出备份', app_create: '新建应用',
  app_update: '编辑应用', order_refund: '标记退款',
  order_refund_cancel: '取消退款标记', login_success: '管理员登录',
  login_failed: '登录失败', login_rate_limited: '登录被锁定拦截',
  logout: '退出登录', undo: '撤销操作', import_codes: '导入激活码',
  renewal_code: '生成续费码', monthly_report: '导出月报',
  selftest: '接口自测', cleanup_audit: '清理审计日志',
  archive_expired: '归档过期码', setting_auto_archive: '自动归档设置',
  user_create: '新建用户', user_update: '修改用户',
  user_reset_password: '重置用户密码', user_reset_2fa: '重置用户两步验证',
  user_delete: '删除用户', user_rename: '修改用户名',
  account_username_change: '修改本人用户名', login_recovery_code: '恢复码登录',
  account_password_change: '修改本人密码',
  account_totp_setup: '开始设置两步验证',
  account_totp_enable: '开启两步验证',
  account_totp_disable: '关闭两步验证',
  account_recovery_regenerate: '重新生成恢复码' };
function statusTag(c) {
  var map = { unused: ['未激活', 'orange'], used: ['已激活', 'green'],
    expired: ['已过期', 'gray'], expired_unused: ['未用已过期', 'gray'],
    revoked: ['已作废', 'red'] };
  var m = map[c.display_status || c.status] || [c.status, 'gray'];
  return '<span class="tag ' + m[1] + '">' + m[0] + '</span>';
}
function planName(p) {
  return { monthly: '月付', yearly: '年付', quarterly: '季付', lifetime: '终身',
    gift: '赠送', promo: '活动', trial: '试用', unknown: '未知方案' }[p] || p || '-';
}
var CHART_COLORS = ['var(--chart-1)', 'var(--chart-2)', 'var(--chart-3)',
  'var(--chart-4)', 'var(--chart-5)', 'var(--chart-6)', 'var(--chart-7)',
  'var(--chart-8)'];
function statCard(n, t, i, hero) {
  return '<div class="stat' + (hero ? ' hero' : '') + '">' +
    '<div class="t">' + esc(t) + '</div>' +
    '<div class="n">' + esc(n) + '</div></div>';
}
function emptyBox(text) {
  return '<div class="empty"><div class="empty-icon">○</div><p>' + esc(text) +
    '</p></div>';
}
function barsHtml(days, key) {
  var max = 1;
  days.forEach(function (d) { if (d[key] > max) max = d[key]; });
  return days.map(function (d) {
    var h = Math.max(3, Math.round(d[key] / max * 100));
    return '<div class="bar' + (key === 'revenue_cny' ? ' rev' : '') +
      '" style="height:' + h + '%" title="' + d.date + ' ' + d[key] + '"></div>';
  }).join('');
}
var modalResolve = null;
function closeModal() {
  document.getElementById('modalScrim').classList.remove('open');
  document.body.classList.remove('modal-open');
  if (modalResolve) { var r = modalResolve; modalResolve = null; r(false); }
}
function openModal(html) {
  document.getElementById('modalBox').innerHTML = html;
  document.getElementById('modalScrim').classList.add('open');
  document.body.classList.add('modal-open');
  document.getElementById('modalBox').scrollTop = 0;
}
function confirmBox(title, sub, okText) {
  return new Promise(function (resolve) {
    modalResolve = resolve;
    openModal('<h3>' + esc(title) + '</h3><p class="modal-sub">' + esc(sub) +
      '</p><div class="modal-actions"><button class="ghost" id="mCancel">取消</button>' +
      '<button id="mOk">' + esc(okText || '确认') + '</button></div>');
    document.getElementById('mCancel').addEventListener('click', closeModal);
    document.getElementById('mOk').addEventListener('click', function () {
      document.getElementById('modalScrim').classList.remove('open');
      document.body.classList.remove('modal-open');
      var r = modalResolve; modalResolve = null; if (r) r(true);
    });
  });
}
function promptBox(title, label, initial, type) {
  return new Promise(function (resolve) {
    openModal('<h3>' + esc(title) + '</h3>' +
      '<div class="field"><label>' + esc(label) + '</label>' +
      '<input id="mInput" type="' + (type || 'text') + '" value="' +
      esc(initial || '') + '" autocomplete="off"></div>' +
      '<div class="modal-actions"><button class="ghost" id="mCancel">取消</button>' +
      '<button id="mOk">确认</button></div>');
    var input = document.getElementById('mInput');
    input.focus(); input.select();
    document.getElementById('mCancel').addEventListener('click', function () {
      document.getElementById('modalScrim').classList.remove('open');
      document.body.classList.remove('modal-open');
      resolve(null);
    });
    document.getElementById('mOk').addEventListener('click', function () {
      var v = input.value;
      document.getElementById('modalScrim').classList.remove('open');
      document.body.classList.remove('modal-open');
      resolve(v);
    });
    input.addEventListener('keydown', function (e) {
      if (e.key === 'Enter') document.getElementById('mOk').click();
    });
  });
}
function detailModal(title, rows, actionsHtml) {
  openModal('<h3>' + esc(title) + '</h3><div>' + rows.map(function (r) {
    return '<div class="kv"><span class="k">' + esc(r[0]) + '</span>' +
      '<span class="v">' + esc(r[1]) + '</span></div>';
  }).join('') + '</div>' + (actionsHtml || '') +
  '<div class="modal-actions"><button class="ghost" id="mClose">关闭</button></div>');
  document.getElementById('mClose').addEventListener('click', closeModal);
}
function trendChart(days) {
  var W = 720, H = 240, L = 44, R = 44, T = 18, B = 34;
  var iw = W - L - R, ih = H - T - B;
  var maxA = 1, maxR = 1;
  days.forEach(function (d) {
    if (d.activations > maxA) maxA = d.activations;
    if (d.revenue_cny > maxR) maxR = d.revenue_cny;
  });
  var step = days.length > 1 ? iw / (days.length - 1) : iw;
  var bw = Math.max(4, Math.min(22, step * 0.55));
  var out = '<svg viewBox="0 0 ' + W + ' ' + H + '" role="img" aria-label="趋势图">';
  for (var g = 0; g <= 3; g++) {
    var y = T + ih - ih * g / 3;
    out += '<line x1="' + L + '" y1="' + y + '" x2="' + (W - R) + '" y2="' + y +
      '" style="stroke:var(--chart-grid)" stroke-width="1"/>' +
      '<text x="' + (L - 6) + '" y="' + (y + 4) + '" font-size="11" style="fill:var(--chart-label)" text-anchor="end">' +
      Math.round(maxA * g / 3) + '</text>' +
      '<text x="' + (W - R + 6) + '" y="' + (y + 4) + '" font-size="11" style="fill:var(--chart-label)">' +
      Math.round(maxR * g / 3) + '</text>';
  }
  days.forEach(function (d, i) {
    var x = L + step * i;
    var bh = d.revenue_cny / maxR * ih;
    out += '<rect x="' + (x - bw / 2) + '" y="' + (T + ih - bh) + '" width="' + bw +
      '" height="' + Math.max(bh, d.revenue_cny > 0 ? 3 : 0) + '" rx="1" style="fill:var(--chart-bar)">' +
      '<title>' + d.date + ' 收入 ¥' + d.revenue_cny + '</title></rect>';
    if (i % Math.ceil(days.length / 6) === 0 || i === days.length - 1) {
      out += '<text x="' + x + '" y="' + (H - 10) + '" font-size="11" style="fill:var(--chart-label)" text-anchor="middle">' +
        d.date.slice(5) + '</text>';
    }
  });
  var pts = days.map(function (d, i) {
    return (L + step * i) + ',' + (T + ih - d.activations / maxA * ih);
  }).join(' ');
  out += '<polyline points="' + pts + '" fill="none" style="stroke:var(--chart-primary)" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round"/>';
  days.forEach(function (d, i) {
    if (days.length <= 7 || d.activations > 0) {
      out += '<circle cx="' + (L + step * i) + '" cy="' +
        (T + ih - d.activations / maxA * ih) + '" r="2.5" style="fill:var(--chart-primary)">' +
        '<title>' + d.date + ' 激活 ' + d.activations + ' 个</title></circle>';
    }
  });
  return out + '</svg>';
}
function donutChart(items) {
  var total = items.reduce(function (a, x) { return a + x.value; }, 0);
  if (!total) return emptyBox('暂无数据。');
  var cx = 80, cy = 80, r = 62, sw = 26, acc = -Math.PI / 2, out = '';
  items.forEach(function (x) {
    if (!x.value) return;
    var frac = x.value / total;
    var a0 = acc, a1 = acc + frac * Math.PI * 2;
    acc = a1;
    if (frac >= 0.999) {
      out += '<circle cx="' + cx + '" cy="' + cy + '" r="' + r + '" fill="none" style="stroke:' +
        x.color + '" stroke-width="' + sw + '"/>';
      return;
    }
    var large = frac > 0.5 ? 1 : 0;
    out += '<path d="M ' + (cx + r * Math.cos(a0)) + ' ' + (cy + r * Math.sin(a0)) +
      ' A ' + r + ' ' + r + ' 0 ' + large + ' 1 ' + (cx + r * Math.cos(a1)) + ' ' +
      (cy + r * Math.sin(a1)) + '" fill="none" style="stroke:' + x.color +
      '" stroke-width="' + sw + '"><title>' + esc(x.label) + ' ' + x.value + '</title></path>';
  });
  var legend = items.map(function (x) {
    var pct = total ? Math.round(x.value / total * 100) : 0;
    return '<div class="dl-row"><span class="dot" style="background:' + x.color +
      '"></span>' + esc(x.label) + '<span class="dl-val">' + x.value +
      ' 个 · ' + pct + '%</span></div>';
  }).join('');
  return '<div class="donut-row"><svg viewBox="0 0 160 160" width="160" height="160">' +
    out + '<text x="80" y="76" font-size="22" font-weight="700" fill="currentColor" text-anchor="middle">' +
    total + '</text><text x="80" y="96" font-size="12" style="fill:var(--chart-label)" text-anchor="middle">激活码总数</text></svg>' +
    '<div class="donut-legend">' + legend + '</div></div>';
}
function pctDelta(cur, prev) {
  if (!prev) return cur ? '上期为 0' : '与上期持平';
  var d = Math.round((cur - prev) / prev * 100);
  return (d >= 0 ? '涨 ' : '跌 ') + Math.abs(d) + '%';
}
function orderRow(o) {
  var state = !o.matched
    ? '<span class="tag red">未关联码</span>'
    : o.activated
      ? '<span class="tag green">已激活</span>'
      : o.code_status === 'revoked'
        ? '<span class="tag red">已作废</span>'
        : '<span class="tag orange">已发码未激活</span>';
  var ageDays = Math.floor((Date.now() - Date.parse(o.order_time)) / 86400000);
  var remind = o.matched && !o.activated && !o.refunded && ageDays >= 1
    ? '<span class="sub">已发码 ' + ageDays + ' 天未激活</span>' : '';
  return '<tr><td>' + esc(o.buyer_name || '未知买家') +
    '<span class="sub mono">' + esc(o.out_trade_no) + '</span></td>' +
    '<td>' + esc(o.app_id || 'todays') + '</td>' +
    '<td>' + planName(o.internal_plan || o.code_plan) + '</td>' +
    '<td class="num">' + money(o.total_amount) + '</td>' +
    '<td>' + (o.refunded ? '<span class="tag gray">已标记退款</span>' : state) + remind + '</td>' +
    '<td>' + fmtTime(o.order_time) + '</td>' +
    '<td class="mono">' + (o.code_last4 ? '****' + esc(o.code_last4) : '-') + '</td>' +
    '<td>' + fmtTime(o.expires_at) + '</td>' +
    '<td class="acts"><button class="ghost small" data-order-detail="' +
    esc(o.out_trade_no) + '">详情</button>' +
    '<button class="ghost small" data-order-refund="' + esc(o.out_trade_no) +
    '" data-refunded="' + (o.refunded ? '1' : '') + '">' +
    (o.refunded ? '取消退款标记' : '标记退款') + '</button></td></tr>';
}
function ordersTable(orders) {
  if (!orders.length) return emptyBox('暂无订单，配置爱发电凭据后点“立即同步”。');
  return '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>买家 / 订单号</th>' +
    '<th>应用</th><th>套餐</th><th class="num">金额</th><th>状态</th>' +
    '<th>下单时间</th><th>发出码</th><th>到期</th><th></th></tr></thead><tbody>' +
    orders.map(orderRow).join('') + '</tbody></table></div>';
}

var pageState = { codes: { page: 0, size: 50 }, orders: { page: 0, size: 50 },
  audit: { page: 0, size: 50 }, devices: { page: 0, size: 50 } };
function renderPager(elId, key, total, reload) {
  var el = document.getElementById(elId);
  if (!el) return;
  var st = pageState[key];
  var pages = Math.max(1, Math.ceil((total || 0) / st.size));
  if (st.page >= pages) st.page = pages - 1;
  el.innerHTML = '<span class="pg-info">共 ' + (total || 0) + ' 条 · 第 ' +
    (st.page + 1) + ' / ' + pages + ' 页</span>' +
    '<span class="row" style="margin:0"><select data-pg-size="' + key + '">' +
    [20, 50, 100].map(function (n) {
      return '<option value="' + n + '"' + (st.size === n ? ' selected' : '') +
        '>每页 ' + n + '</option>';
    }).join('') + '</select>' +
    '<button class="ghost small" data-pg-prev="' + key + '"' +
    (st.page <= 0 ? ' disabled' : '') + '>上一页</button>' +
    '<button class="ghost small" data-pg-next="' + key + '"' +
    (st.page >= pages - 1 ? ' disabled' : '') + '>下一页</button></span>';
  el.querySelector('[data-pg-size]').addEventListener('change', function () {
    st.size = Number(this.value); st.page = 0; reload();
  });
  var prev = el.querySelector('[data-pg-prev]');
  var next = el.querySelector('[data-pg-next]');
  if (prev) prev.addEventListener('click', function () { st.page--; reload(); });
  if (next) next.addEventListener('click', function () { st.page++; reload(); });
}
var undoTimer = null;
function showUndo(data, label) {
  if (!data || !data.undo_id) return;
  var toast = document.getElementById('undoToast');
  var left = data.undo_window_seconds || 60;
  toast.style.display = 'flex';
  toast.innerHTML = '<span>' + esc(label) + '</span>' +
    '<button type="button" id="undoBtn">撤销（' + left + 's）</button>';
  clearInterval(undoTimer);
  undoTimer = setInterval(function () {
    left--;
    var btn = document.getElementById('undoBtn');
    if (!btn || left <= 0) {
      clearInterval(undoTimer);
      toast.style.display = 'none';
      return;
    }
    btn.textContent = '撤销（' + left + 's）';
  }, 1000);
  document.getElementById('undoBtn').addEventListener('click', async function () {
    clearInterval(undoTimer);
    var r = await api('/admin/undo', { method: 'POST',
      body: JSON.stringify({ undo_id: data.undo_id }) });
    toast.innerHTML = '<span>' + (r.data.ok
      ? '已撤销，恢复 ' + r.data.restored + ' 条。'
      : '撤销失败：' + esc(r.data.error)) + '</span>';
    setTimeout(function () { toast.style.display = 'none'; }, 2500);
    loadCodes(); loadDash();
  });
}
async function loadDevicesInner() {
  var params = new URLSearchParams();
  var q = document.getElementById('deviceQ').value.trim();
  if (q) params.set('q', q);
  if (document.getElementById('deviceFlagged').value) params.set('flagged', '1');
  params.set('limit', String(pageState.devices.size));
  params.set('offset', String(pageState.devices.page * pageState.devices.size));
  if (currentApp !== 'all') params.set('app', currentApp);
  var r = await api('/admin/devices?' + params.toString());
  renderPager('devicesPager', 'devices', r.data.total, loadDevices);
  document.getElementById('devicesList').innerHTML = r.data.devices.length
    ? '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>设备</th>' +
      '<th class="num">应用</th><th class="num">码</th><th class="num">有效</th>' +
      '<th class="num">转移</th><th>最近到期</th><th>标记</th><th></th></tr></thead><tbody>' +
      r.data.devices.map(function (d) {
        return '<tr><td class="mono">' + esc(d.device_id) + '</td>' +
          '<td class="num">' + d.apps + '</td><td class="num">' + d.codes + '</td>' +
          '<td class="num">' + d.active + '</td>' +
          '<td class="num">' + (d.transfer_count || 0) + '</td>' +
          '<td>' + fmtTime(d.latest_expires_at) + '</td>' +
          '<td>' + (d.flags.length
            ? d.flags.map(function (f) {
              return '<span class="tag orange">' + esc(f) + '</span>';
            }).join(' ')
            : '<span class="tag gray">正常</span>') + '</td>' +
          '<td class="acts"><button class="ghost small" data-device="' +
          esc(d.device_id) + '">查看</button></td></tr>';
      }).join('') + '</tbody></table></div>'
    : emptyBox('没有符合条件的设备。');
  document.querySelectorAll('[data-device]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      var d = await api('/admin/devices/detail?device_id=' +
        encodeURIComponent(btn.getAttribute('data-device')));
      var s = d.data.summary;
      document.getElementById('deviceDetail').innerHTML =
        '<div class="group-title">设备详情</div><div class="card flush">' +
        '<p class="count-line">设备 ' + esc(d.data.device_id) + ' · 应用 ' +
        esc(s.apps.join('、')) + ' · 有效权益 ' + s.active +
        ' · 转移 ' + s.transfer_count + ' 次' +
        (s.flags.length ? ' · ' + esc(s.flags.join('、')) : '') + '</p>' +
        '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>激活码</th>' +
        '<th>应用</th><th>套餐</th><th>状态</th><th>激活</th><th>到期</th>' +
        '<th class="num">转移</th></tr></thead><tbody>' +
        d.data.results.map(function (c) {
          return '<tr><td class="mono">****' + esc(c.code_last4 || '????') +
            '</td><td>' + esc(c.app_id) + '</td><td>' + planName(c.plan) +
            '</td><td>' + statusTag(c) + '</td><td>' + fmtTime(c.activated_at) +
            '</td><td>' + fmtTime(c.expires_at) + '</td>' +
            '<td class="num">' + c.transfer_count + '</td></tr>';
        }).join('') + '</tbody></table></div></div>';
      document.getElementById('deviceDetail')
        .scrollIntoView({ behavior: 'smooth' });
    });
  });
}
function devicesSkeleton() {
  document.getElementById('devicesList').innerHTML =
    '<span class="sr-only" role="status">正在加载设备…</span>' +
    skelTable(['设备', '应用', '码', '有效', '转移', '最近到期', '标记', ''], 6, true);
}
async function loadDevices() {
  return runLoad('devices', devicesSkeleton, loadDevicesInner);
}
async function loadSystemExtras() {
  try {
    var lh = await api('/admin/login-history');
    var twoFa = (lh.data.users_2fa || []).map(function (u) {
      return esc(u.username) + '（' + esc(u.role) + '，两步验证' +
        (u.totp_enabled ? '已开启' : '未开启') + '）';
    }).join('、');
    document.getElementById('loginHistory').innerHTML =
      '<p class="count-line">登录安全 · ' + esc(lh.data.lock.note) +
      ' 近 10 分钟失败尝试 ' + lh.data.lock.recent_ip_failures + ' 次。' +
      (lh.data.migrated
        ? (twoFa ? ' 账号两步验证：' + twoFa + '。' : '')
        : ' 多用户表未建，先执行迁移 0005。') + '</p>' +
      (lh.data.history.length
        ? '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>结果</th>' +
          '<th>用户</th><th>IP</th><th>时间</th></tr></thead><tbody>' +
          lh.data.history.map(function (h) {
            return '<tr><td>' + esc(h.result) + '</td><td>' +
              esc(h.actor || '-') + '</td><td class="mono">' +
              esc(h.ip || '-') + '</td><td>' + fmtTime(h.created_at) +
              '</td></tr>';
          }).join('') + '</tbody></table></div>'
        : emptyBox('暂无登录记录。'));
  } catch (e) { /* 系统页主体已加载，附属区失败不阻断 */ }
  try {
    var sl = await api('/admin/sync-log');
    var st = sl.data.state || {};
    document.getElementById('syncLog').innerHTML =
      '<p class="count-line">爱发电同步 · 上次成功 ' +
      fmtTime(st.last_success_at) +
      (st.last_error ? ' · 上次失败 ' + esc(st.last_error) : '') + '</p>' +
      (sl.data.log.length
        ? '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>操作</th>' +
          '<th>详情</th><th>时间</th></tr></thead><tbody>' +
          sl.data.log.map(function (x) {
            return '<tr><td>' + esc(ACT_NAMES[x.action] || x.action) +
              '</td><td>' + esc(x.detail || '-') + '</td><td>' +
              fmtTime(x.created_at) + '</td></tr>';
          }).join('') + '</tbody></table></div>'
        : emptyBox('暂无同步记录。')) +
      '<div style="padding:12px var(--card-x)"><button class="ghost small" ' +
      'id="syncRetryBtn">手动重试同步</button></div>';
    var retry = document.getElementById('syncRetryBtn');
    if (retry) retry.addEventListener('click', async function () {
      var r = await busyBtn(retry, '同步中…', function () {
        return api('/admin/sync', { method: 'POST', body: '{}' });
      });
      alert(r.data.ok ? '同步完成。' : '同步失败：' +
        (r.data.detail || r.data.error));
      loadSystemExtras(); loadDash();
    });
  } catch (e) {}
  try {
    var m = await api('/admin/maintenance');
    document.getElementById('autoArchive').checked = !!m.data.auto_archive;
  } catch (e) {}
}
async function loadDashInner() {
  var r = await api(withApp('/admin/codes/stats'));
  var s = r.data;
  var alerts = '';
  if (!s.afdian.configured) {
    alerts += '<div class="bad">未配置爱发电凭据（AFDIAN_TOKEN / AFDIAN_USER_ID），' +
      '订单同步与补货不可用。凭据只填 Cloudflare secret，不要发到聊天。</div>';
  }
  if (s.afdian.auto_issue) {
    alerts += '<div class="warn">当前开启模式 B（webhook 自动发码）。' +
      '不要同时往爱发电自动随机回复里填预生成码，否则买家可叠加两份时长。</div>';
  }
  (s.alerts || []).forEach(function (a) {
    if (a.type === 'afdian_not_configured' || a.type === 'sync_failed') return;
    alerts += '<div class="' + (a.level === 'bad' ? 'bad' : 'warn') + '">' +
      esc(a.text) + '</div>';
  });
  document.getElementById('dashAlerts').innerHTML = alerts;
  var rev = s.revenue;
  var byPlanText = Object.keys(rev.by_plan).map(function (p) {
    return planName(p) + ' ' + money(rev.by_plan[p]);
  }).join(' / ') || '-';
  document.getElementById('revenue').innerHTML =
    statCard(money(rev.gross_total_cny), '累计已收款（毛额）', 2, true) +
    statCard(money(rev.gross_today_cny), '今日收入 · ' + rev.orders_today + ' 单', 0) +
    statCard(money(rev.gross_month_cny), '本月收入 · ' + rev.orders_month + ' 单', 1) +
    statCard(rev.order_count, '累计订单数', 3) +
    statCard(money(rev.avg_order_cny), '客单价', 4) +
    statCard(money(rev.net_estimate_total_cny), '估算到手（扣 ' +
      Math.round(rev.fee_rate * 100) + '% 手续费）', 5) +
    statCard(money(rev.withdrawable_estimate_cny), '估算可提现（本月之前）', 6) +
    statCard(money(rev.pending_current_month_estimate_cny), '本月待结算估算', 7) +
    statCard(byPlanText, '按套餐拆分', 1);
  document.getElementById('revenueNote').textContent = rev.note;
  var rd = s.revenue_detail || {};
  var rankText = (rd.plan_ranking || []).map(function (x) {
    return planName(x.plan) + ' ' + money(x.amount_cny);
  }).join(' / ') || '-';
  document.getElementById('revenueDetail').innerHTML =
    statCard(money(rd.avg_order_cny), '客单价', 4) +
    statCard(rd.repeat_device_rate == null ? '-'
      : Math.round(rd.repeat_device_rate * 100) + '%',
      '续费率（多码设备 ' + (rd.repeat_devices || 0) + '/' +
      (rd.buyer_devices || 0) + '）', 1) +
    statCard(rd.expiry_renewal_rate == null ? '-'
      : Math.round(rd.expiry_renewal_rate * 100) + '%',
      '到期续费转化（' + (rd.renewed_devices || 0) + '/' +
      (rd.expired_devices || 0) + '）', 0) +
    statCard(rankText, '按套餐收入排行', 2);
  document.getElementById('revenueDetailNote').textContent = rd.note || '';
  var sync = s.afdian.sync;
  document.getElementById('syncInfo').textContent = sync
    ? '上次成功：' + fmtTime(sync.last_success_at) +
      (sync.last_result ? '，拉取 ' + sync.last_result.fetched +
        ' 单 / 新增 ' + sync.last_result.inserted +
        ' / 关联码 ' + sync.last_result.matched : '')
    : '尚未同步过';
  var ov = s.overview;
  document.getElementById('overview').innerHTML =
    statCard(ov.active_entitlements, '当前有效权益', 1, true) +
    statCard(s.total, '激活码总数', 2) +
    statCard(ov.activated, '已激活', 1) +
    statCard(ov.unactivated, '未激活', 5) +
    statCard(ov.expired, '已过期', 6) +
    statCard(ov.revoked, '已作废', 4) +
    statCard(ov.activation_rate == null ? '-'
      : Math.round(ov.activation_rate * 100) + '%', '激活率', 0);
  document.getElementById('rateNote').textContent =
    '激活率口径：' + ov.activation_rate_note + '（已发 ' + ov.issued + ' 个）。';
  document.getElementById('inventory').innerHTML =
    '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>套餐</th>' +
    '<th class="num">未用库存</th><th class="num">爱发电待发</th>' +
    '<th class="num">本地未上架</th><th>状态</th><th></th></tr></thead><tbody>' +
    ['monthly', 'yearly', 'quarterly', 'lifetime', 'gift', 'promo', 'trial']
      .map(function (p) {
        var inv = s.inventory[p];
        var low = s.low_stock.indexOf(p) >= 0;
        return '<tr><td>' + planName(p) + '</td>' +
          '<td class="num"><b>' + inv.unused + '</b>' +
          '<div class="health-track" style="margin-left:auto"><div class="health-fill" style="width:' +
          Math.min(100, inv.unused / Math.max(1, s.low_stock_threshold * 2) * 100) +
          '%;background:' + (low ? 'var(--tag-red)' : 'var(--primary)') + '"></div></div></td>' +
          '<td class="num">' + inv.afdian_pending + '</td>' +
          '<td class="num">' + inv.local_unlisted + '</td>' +
          '<td>' + (low ? '<span class="tag red">低库存</span>'
            : '<span class="tag gray">正常</span>') + '</td>' +
          '<td class="acts">' + (low
            ? '<button class="ghost small" data-restock-plan="' + p + '">补码</button>'
            : '') + '</td></tr>';
      }).join('') + '</tbody></table></div>' +
    '<p class="muted" style="padding:10px var(--card-x) 14px;margin:0">爱发电待发为估算：已补货但未关联订单的未用码，同步滞后时可能偏高。</p>';
  document.getElementById('trendSummary').textContent =
    '近 7 天激活 ' + s.trends.last_7d.activations + '、订单 ' + s.trends.last_7d.orders +
    '；近 30 天激活 ' + s.trends.last_30d.activations + '、订单 ' + s.trends.last_30d.orders + '。';
  var per = s.periods || {};
  function cmpCard(title, cur, prev) {
    if (!cur) return '';
    var cls = cur.revenue_cny >= (prev ? prev.revenue_cny : 0) ? 'up' : 'down';
    return '<div class="cmp"><div class="cmp-t">' + title + '</div>' +
      '<div class="cmp-n">' + money(cur.revenue_cny) + '</div>' +
      '<div class="cmp-d">' + cur.orders + ' 单 · 激活 ' + cur.activations +
      ' · <span class="' + cls + '">' +
      pctDelta(cur.revenue_cny, prev ? prev.revenue_cny : 0) + '</span></div></div>';
  }
  document.getElementById('periodCmp').innerHTML =
    cmpCard('今日（比昨日）', per.today, per.yesterday) +
    cmpCard('近 7 天（比前 7 天）', per.last_7d, per.prev_7d) +
    cmpCard('本月（比上月）', per.this_month, per.prev_month);
  var fn = s.funnel || {};
  var funnelRows = [['生成', fn.generated, 'var(--funnel-1)'],
    ['已发出', fn.issued, 'var(--funnel-2)'],
    ['已激活', fn.activated, 'var(--funnel-3)'],
    ['当前有效', fn.active, 'var(--funnel-4)']];
  var fMax = Math.max(1, fn.generated || 0);
  document.getElementById('funnelBox').innerHTML = funnelRows.map(function (r) {
    var pct = fn.generated ? Math.round((r[1] || 0) / fn.generated * 100) : 0;
    return '<div class="funnel-row"><span>' + r[0] + '</span>' +
      '<span class="funnel-track"><span class="funnel-fill" style="display:block;width:' +
      Math.max(2, (r[1] || 0) / fMax * 100) + '%;background:' + r[2] + '"></span></span>' +
      '<span class="funnel-val">' + (r[1] || 0) + ' · ' + pct + '%</span></div>';
  }).join('');
  document.getElementById('planDonut').innerHTML = donutChart(
    ['monthly', 'yearly', 'quarterly', 'lifetime', 'gift', 'promo', 'trial']
      .map(function (pl, i) {
        var b = s.by_plan[pl] || {};
        return { label: planName(pl), color: CHART_COLORS[i % CHART_COLORS.length],
          value: (b.unused || 0) + (b.used || 0) + (b.revoked || 0) };
      }).filter(function (x) { return x.value > 0; }));
  window._trendDays = s.trends.days;
  var segBtn = document.querySelector('#trendSeg button.on');
  var showDays = segBtn ? Number(segBtn.getAttribute('data-days')) : 30;
  document.getElementById('trendChart').innerHTML =
    trendChart(s.trends.days.slice(-showDays));
  var actNames = ACT_NAMES;
  document.getElementById('recentActivity').innerHTML =
    (s.recent_activity || []).length
      ? '<div class="tbl-wrap"><table class="tbl" style="min-width:0"><thead><tr>' +
        '<th>操作</th><th>详情</th><th>时间</th></tr></thead><tbody>' +
        s.recent_activity.map(function (a) {
          return '<tr><td>' + esc(actNames[a.action] || a.action) + '</td>' +
            '<td>' + esc(a.detail || a.target || '-') + '</td>' +
            '<td>' + fmtTime(a.created_at) + '</td></tr>';
        }).join('') + '</tbody></table></div>'
      : emptyBox('暂无动态。');
  document.getElementById('recentOrders').innerHTML = ordersTable(s.recent_orders);
  bindOrderActions(document.getElementById('recentOrders'), s.recent_orders);
}
async function loadCodesInner() {
  var params = new URLSearchParams();
  var plan = document.getElementById('fPlan').value;
  var status = document.getElementById('fStatus').value;
  var q = document.getElementById('fQ').value.trim();
  if (plan) params.set('plan', plan);
  if (status) params.set('status', status);
  if (q) params.set('q', q);
  var batch = document.getElementById('fBatch').value.trim();
  if (batch) params.set('batch_id', batch);
  params.set('limit', String(pageState.codes.size));
  params.set('offset', String(pageState.codes.page * pageState.codes.size));
  if (currentApp !== 'all') params.set('app', currentApp);
  var r = await api('/admin/codes?' + params.toString());
  renderPager('codesPager', 'codes', r.data.total, loadCodes);
  window._codesCache = r.data.codes;
  var rows = r.data.codes.map(function (c) {
    return '<tr><td><input type="checkbox" class="code-check" data-code-check="' + c.id + '"></td>' +
      '<td class="mono">****' + esc(c.code_last4 || '????') + '</td>' +
      '<td>' + esc(c.app_id || 'todays') + '</td>' +
      '<td>' + planName(c.plan) + '</td>' +
      '<td>' + statusTag(c) + (c.restocked_at ? '<span class="sub">已补货</span>' : '') + '</td>' +
      '<td>' + esc(c.batch_id || '-') + '<span class="sub">' + esc(c.channel || '-') +
      (c.note ? ' · ' + esc(c.note) : '') + '</span></td>' +
      '<td class="mono">' + esc(c.device_id || '-') + '</td>' +
      '<td>' + fmtTime(c.expires_at) + '</td>' +
      '<td class="num">' + c.transfer_count + '</td>' +
      '<td class="acts">' +
      '<button class="ghost small" data-code-detail="' + c.id + '">详情</button>' +
      '<button class="ghost small" data-code-copy="' + esc(c.code_last4 || '') +
      '">复制后四位</button>' +
      (c.display_status === 'revoked' ? '' :
        '<button class="danger small" data-revoke="' + c.id + '">作废</button>') +
      (['revoked', 'expired', 'expired_unused'].indexOf(c.display_status) >= 0
        ? '<button class="danger small" data-delete="' + c.id + '">删除</button>'
        : '') +
      (c.device_id ? '<button class="ghost small" data-unbind="' + c.id +
        '">解绑</button>' : '') + '</td></tr>';
  }).join('');
  document.getElementById('codesList').innerHTML =
    '<p class="count-line">共 ' + r.data.total + ' 个</p>' +
    (rows ? '<div class="tbl-wrap"><table class="tbl"><thead><tr><th></th><th>激活码</th>' +
      '<th>应用</th><th>套餐</th><th>状态</th><th>批次 / 渠道</th><th>设备</th>' +
      '<th>到期</th><th class="num">转移</th><th></th></tr></thead><tbody>' + rows +
      '</tbody></table></div>' : emptyBox('没有符合条件的激活码。'));
  bindCodeActions(document.getElementById('codesList'));
  updateBulkBar();
}
function selectedCodeIds() {
  return Array.prototype.map.call(
    document.querySelectorAll('[data-code-check]:checked'),
    function (el) { return el.getAttribute('data-code-check'); });
}
function updateBulkBar() {
  var n = selectedCodeIds().length;
  var bar = document.getElementById('bulkBar');
  if (!bar) return;
  bar.classList.toggle('show', n > 0);
  document.getElementById('bulkN').textContent = '已选 ' + n + ' 个';
}
function bindCodeActions(root) {
  root.querySelectorAll('[data-code-check]').forEach(function (el) {
    el.addEventListener('change', updateBulkBar);
  });
  root.querySelectorAll('[data-code-detail]').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var c = (window._codesCache || []).filter(function (x) {
        return x.id === btn.getAttribute('data-code-detail');
      })[0];
      if (!c) return;
      detailModal(planName(c.plan) + ' ****' + (c.code_last4 || '????'), [
        ['应用', c.app_id || 'todays'], ['状态', c.display_status || c.status],
        ['时长', c.duration_days + ' 天'], ['批次', c.batch_id || '-'],
        ['渠道', c.channel || '-'], ['备注', c.note || '-'],
        ['生成时间', fmtTime(c.created_at)],
        ['激活时间', fmtTime(c.activated_at)], ['到期时间', fmtTime(c.expires_at)],
        ['未用过期', fmtTime(c.expires_unused_at)],
        ['绑定设备', c.device_id || '-'], ['关联订单', c.order_no || '-'],
        ['转移次数', c.transfer_count + ' 次'],
        ['最近转移', fmtTime(c.last_transfer_at)],
        ['补货时间', fmtTime(c.restocked_at)],
        ['作废时间', fmtTime(c.revoked_at)],
      ], '<p class="muted" style="margin:14px 0 0">数据库只存哈希，原文生成时只显示一次，这里看不到完整激活码。</p>');
    });
  });
  root.querySelectorAll('[data-code-copy]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      try { await navigator.clipboard.writeText(btn.getAttribute('data-code-copy')); }
      catch (e) { /* 剪贴板不可用时忽略 */ }
      btn.textContent = '已复制';
      setTimeout(function () { btn.textContent = '复制后四位'; }, 1200);
    });
  });
  root.querySelectorAll('[data-extend]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      var days = Number(btn.getAttribute('data-days'));
      if (!await confirmBox('延期 ' + days + ' 天',
        '到期日往后加 ' + days + ' 天，已过期的从今天起算。', '确认延期')) return;
      await busyBtn(btn, '延期中…', function () {
        return api('/admin/codes/extend', { method: 'POST',
          body: JSON.stringify({ id: btn.getAttribute('data-extend'), days: days }) });
      });
      loadDash();
      var seg = document.querySelector('#entSeg button.on');
      if (seg) loadEntList(seg.getAttribute('data-filter'));
    });
  });
  root.querySelectorAll('[data-revoke]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      if (!await confirmBox('作废这个激活码？',
        '已激活的权益会立即失效，退款处理时用这个。', '确认作废')) return;
      await busyBtn(btn, '作废中…', function () {
        return api('/admin/codes/revoke', { method: 'POST',
          body: JSON.stringify({ id: btn.getAttribute('data-revoke') }) });
      });
      loadCodes(); loadDash();
    });
  });
  root.querySelectorAll('[data-delete]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      if (!await confirmBox('删除这条记录？',
        '记录删掉后不可恢复。关联订单会保留，只解除与这条码的关联。',
        '确认删除')) return;
      var r = await busyBtn(btn, '删除中…', function () {
        return api(withApp('/admin/codes/delete'), { method: 'POST',
          body: JSON.stringify({ ids: [btn.getAttribute('data-delete')], mode: 'single' }) });
      });
      if (!r.data.deleted) {
        await confirmBox('没有删除',
          '只有已作废、已过期的记录能删，未使用和有效权益请先作废。', '知道了');
      }
      loadCodes(); loadDash();
    });
  });
  root.querySelectorAll('[data-renewal]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      var r = await busyBtn(btn, '生成中…', function () {
        return api('/admin/expiry/renewal-code', { method: 'POST',
          body: JSON.stringify({ code_id: btn.getAttribute('data-renewal') }) });
      });
      if (!r.data.ok) { alert('生成失败：' + r.data.error); return; }
      detailModal('续费码已生成', [
        ['激活码', r.data.code], ['套餐', planName(r.data.plan)],
      ], '<div class="field"><label>发给用户的话术（可直接复制）</label>' +
        '<textarea id="renewalMsg" rows="4" readonly>' +
        esc(r.data.message) + '</textarea></div>' +
        '<div class="row"><button id="copyRenewal">复制话术</button></div>');
      document.getElementById('copyRenewal').addEventListener('click', async function () {
        try { await navigator.clipboard.writeText(r.data.message); } catch (e) {}
        this.textContent = '已复制';
      });
    });
  });
  root.querySelectorAll('[data-unbind]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      if (!await confirmBox('解绑该权益？',
        '原设备将失效，用户凭激活码在新设备重新绑定，不加时长。', '确认解绑')) return;
      await busyBtn(btn, '解绑中…', function () {
        return api('/admin/codes/unbind', { method: 'POST',
          body: JSON.stringify({ id: btn.getAttribute('data-unbind') }) });
      });
      loadCodes(); loadDash();
    });
  });
}
function bindOrderActions(root, orders) {
  if (!root) return;
  root.querySelectorAll('[data-order-detail]').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var o = (orders || []).filter(function (x) {
        return x.out_trade_no === btn.getAttribute('data-order-detail');
      })[0];
      if (!o) return;
      detailModal('订单详情', [
        ['买家', o.buyer_name || '未知买家'], ['应用', o.app_id || 'todays'],
        ['套餐', planName(o.internal_plan || o.code_plan)],
        ['金额', money(o.total_amount)], ['下单时间', fmtTime(o.order_time)],
        ['订单号', o.out_trade_no], ['爱发电方案', o.plan_title || o.plan_id || '-'],
        ['购买月数', o.month == null ? '-' : o.month],
        ['发出码', o.code_last4 ? '****' + o.code_last4 : '未关联'],
        ['激活状态', o.activated ? '已激活' : o.matched ? '已发码未激活' : '未关联码'],
        ['绑定设备', o.device_id || '-'], ['到期时间', fmtTime(o.expires_at)],
        ['退款标记', o.refunded ? '已标记退款' : '无'],
        ['来源', o.source || '-'],
      ]);
    });
  });
  root.querySelectorAll('[data-order-refund]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      var refunded = btn.getAttribute('data-refunded') === '1';
      if (!await confirmBox(refunded ? '取消退款标记？' : '标记为已退款？',
        refunded ? '取消后订单恢复正常显示。'
          : '只是后台标记，方便对账；要停用权益请到激活码页作废对应码。',
        refunded ? '取消标记' : '标记退款')) return;
      await busyBtn(btn, '处理中…', function () {
        return api('/admin/orders/refund', { method: 'POST',
          body: JSON.stringify({ out_trade_no: btn.getAttribute('data-order-refund'),
            refunded: !refunded }) });
      });
      loadOrders(); loadDash();
    });
  });
}
async function loadOrdersInner() {
  var params = new URLSearchParams();
  var q = document.getElementById('orderQ').value.trim();
  if (q) params.set('q', q);
  params.set('filter', document.getElementById('orderFilter').value);
  var plan = document.getElementById('orderPlan').value;
  if (plan) params.set('plan', plan);
  if (currentApp !== 'all') params.set('app', currentApp);
  params.set('limit', String(pageState.orders.size));
  params.set('offset', String(pageState.orders.page * pageState.orders.size));
  var r = await api('/admin/orders?' + params.toString());
  renderPager('ordersPager', 'orders', Math.max(r.data.total || 0,
    pageState.orders.page * pageState.orders.size + r.data.orders.length),
    loadOrders);
  var sm = r.data.summary || {};
  document.getElementById('orderSummary').innerHTML =
    statCard(money(sm.gross_cny), '筛选内毛收入 · ' + (sm.count || 0) + ' 单', 2, true) +
    statCard(money(sm.fee_estimate_cny), '手续费估算', 5) +
    statCard(money(sm.net_estimate_cny), '预计到手', 1) +
    statCard(sm.unactivated || 0, '已发码未激活', 0) +
    statCard(sm.refunded || 0, '已标记退款', 4);
  document.getElementById('ordersList').innerHTML = ordersTable(r.data.orders);
  bindOrderActions(document.getElementById('ordersList'), r.data.orders);
}
async function loadEntListInner(filter) {
  var box = document.getElementById('entResult');
  var titles = { expiring: '7 天内到期', expiring30: '30 天内到期',
    active: '当前有效', expired: '已过期', unrenewed: '过期未续费' };
  var results;
  if (filter === 'expiring30' || filter === 'unrenewed') {
    var er = await api(withApp('/admin/expiry?days=30'));
    results = filter === 'expiring30' ? er.data.expiring
      : er.data.expired_unrenewed;
  } else {
    var r = await api(withApp('/admin/entitlements?type=list&filter=' + filter));
    results = r.data.results;
  }
  var r = { data: { results: results } };
  box.innerHTML = '<div class="group-title">' + titles[filter] + '（' +
    r.data.results.length + '）</div><div class="card flush">' +
    (r.data.results.length
      ? '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>激活码</th><th>应用</th>' +
        '<th>套餐</th><th>状态</th><th>设备</th><th>到期</th>' +
        '<th class="num">转移</th><th></th></tr></thead><tbody>' +
        r.data.results.map(function (c) {
          return '<tr><td class="mono">****' + esc(c.code_last4 || '????') + '</td>' +
            '<td>' + esc(c.app_id || 'todays') + '</td>' +
            '<td>' + planName(c.plan) + '</td><td>' + statusTag(c) + '</td>' +
            '<td class="mono">' + esc(c.device_id || '-') + '</td>' +
            '<td>' + fmtTime(c.expires_at) + '</td>' +
            '<td class="num">' + c.transfer_count + '</td>' +
            '<td class="acts">' +
            '<button class="ghost small" data-renewal="' + c.id + '">生成续费码</button>' +
            '<button class="ghost small" data-extend="' + c.id + '" data-days="7">延期 7 天</button>' +
            '<button class="ghost small" data-extend="' + c.id + '" data-days="31">延期 31 天</button>' +
            '<button class="danger small" data-revoke="' + c.id + '">作废</button>' +
            (c.device_id ? '<button class="ghost small" data-unbind="' + c.id + '">解绑</button>' : '') +
            '</td></tr>';
        }).join('') + '</tbody></table></div>'
      : emptyBox('这一类暂时没有权益。')) + '</div>';
  bindCodeActions(box);
}
async function loadSystemInner() {
  var r = await api('/admin/system');
  var d = r.data;
  var t = d.tables || {};
  function row(title, sub, val) {
    return '<div class="srow"><div class="sr-main"><div class="sr-title">' + title +
      '</div><div class="sr-sub">' + sub + '</div></div>' +
      '<div class="sr-value">' + val + '</div></div>';
  }
  document.getElementById('systemInfo').innerHTML =
    row('数据库', '激活码 ' + t.codes + ' · 订单 ' + t.orders + ' · 应用 ' +
      (t.apps == null ? '未迁移' : t.apps) + ' · 审计 ' + t.audit_log,
      d.migrated ? '<span class="tag green">正常</span>' : '<span class="tag orange">待迁移</span>') +
    row('爱发电同步', d.afdian.configured
      ? '上次成功 ' + fmtTime(d.afdian.sync && d.afdian.sync.last_success_at) +
        (d.afdian.sync && d.afdian.sync.last_error
          ? ' · 上次失败 ' + esc(d.afdian.sync.last_error) : '')
      : '未配置凭据，订单同步与补货不可用',
      d.afdian.configured ? '<span class="tag green">已配置</span>' : '<span class="tag red">未配置</span>') +
    row('定时任务', esc(d.cron), '<span class="tag gray">每小时</span>') +
    row('低库存阈值', '未用码少于这个数时概览页提醒', '<b>' + d.low_stock_threshold + '</b> 个') +
    row('服务器时间', '后台时间以此为准', fmtTime(d.server_time));
}
async function loadAuditInner() {
  var params = new URLSearchParams();
  params.set('limit', String(pageState.audit.size));
  params.set('offset', String(pageState.audit.page * pageState.audit.size));
  var act = document.getElementById('auditAction').value;
  var q = document.getElementById('auditQ').value.trim();
  if (act) params.set('action', act);
  if (q) params.set('q', q);
  if (currentApp !== 'all') params.set('app', currentApp);
  var r = await api('/admin/audit?' + params.toString());
  renderPager('auditPager', 'audit', r.data.total, loadAudit);
  var sel = document.getElementById('auditAction');
  if (!sel.dataset.populated && r.data.actions) {
    sel.dataset.populated = '1';
    r.data.actions.forEach(function (a) {
      var existing = sel.querySelector('option[value="' + a.action + '"]');
      if (existing) {
        existing.textContent = (ACT_NAMES[a.action] || a.action) +
          '（' + a.n + '）';
        return;
      }
      var opt = document.createElement('option');
      opt.value = a.action;
      opt.textContent = (ACT_NAMES[a.action] || a.action) + '（' + a.n + '）';
      sel.appendChild(opt);
    });
  }
  document.getElementById('auditList').innerHTML = r.data.audit.length
    ? '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>操作</th><th>操作人</th><th>应用</th>' +
      '<th>详情</th><th>时间</th></tr></thead><tbody>' +
      r.data.audit.map(function (a) {
        return '<tr><td>' + esc(ACT_NAMES[a.action] || a.action) + '</td>' +
          '<td>' + esc(a.actor || '-') + '</td>' +
          '<td>' + esc(a.app_id || a.target || '-') + '</td>' +
          '<td>' + esc(a.detail || a.target || '-') + '</td>' +
          '<td>' + fmtTime(a.created_at) + '</td></tr>';
      }).join('') + '</tbody></table></div>'
    : emptyBox('暂无审计记录。');
}
var meCache = null;
async function loadMe() {
  try {
    var r = await api('/admin/api/me');
    meCache = r.data;
    document.getElementById('meInfo').textContent =
      r.data.username + ' · ' + r.data.role;
  } catch (e) {}
  return meCache;
}
function roleName(r) {
  return { owner: 'owner 全权', admin: 'admin 运营',
    viewer: 'viewer 只读' }[r] || r;
}
function usersSkeleton() {
  document.getElementById('usersList').innerHTML =
    '<span class="sr-only" role="status">正在加载用户…</span>' +
    skelTable(['用户名', '角色', '状态', '两步验证', '最近登录', ''], 4, true);
  document.getElementById('accountInfo').innerHTML = skelSrows(2);
}
async function loadUsersInner() {
  var me = meCache || await loadMe();
  var acc = await api('/admin/account');
  var u = acc.data.user || {};
  var isAccount = !u.fallback;
  document.getElementById('accountInfo').innerHTML =
    '<p class="count-line" style="padding-left:0">当前登录：' +
    esc(u.username || '-') + ' · ' + esc(roleName(u.role)) +
    (isAccount
      ? ' · 两步验证' + (u.totp_enabled ? '已开启' : '未开启') +
        (u.totp_enabled
          ? ' · 剩余恢复码 ' + (u.recovery_codes_left || 0) + ' 个' : '')
      : ' · 口令登录（owner 兜底）') + '</p>' +
    (!acc.data.migrated
      ? '<div class="warn">多用户表未建，先执行迁移 0005 后才能建账号与开启两步验证；口令登录不受影响。</div>'
      : !isAccount
        ? '<p class="muted" style="margin:0">先在下方建一个 owner 账号，退出后用账号登录，再回来改密码、开启两步验证。</p>'
        : '');
  document.getElementById('accountActions').innerHTML = isAccount
    ? '<div class="fields"><div class="field"><label>用户名（ID）</label>' +
      '<input id="accUsername" value="' + esc(u.username || '') +
      '" autocomplete="username"></div>' +
      '<div class="field"><label>修改用户名需验当前密码</label>' +
      '<input id="accUsernamePw" type="password" ' +
      'autocomplete="current-password"></div></div>' +
      '<div class="row" style="margin-bottom:12px">' +
      '<button class="ghost" id="accUsernameBtn">修改用户名</button></div>' +
      '<div class="fields"><div class="field"><label>当前密码</label>' +
      '<input id="accCurPw" type="password" autocomplete="current-password"></div>' +
      '<div class="field"><label>新密码（至少 8 位）</label>' +
      '<input id="accNewPw" type="password" autocomplete="new-password"></div></div>' +
      '<div class="row"><button class="ghost" id="accPwBtn">修改密码</button>' +
      (u.totp_enabled
        ? '<button class="ghost" id="accTotpDisableBtn">关闭两步验证</button>' +
          '<button class="ghost" id="accRecoveryBtn">重新生成恢复码</button>'
        : '<button id="accTotpSetupBtn">开启两步验证</button>') +
      '</div><div id="totpSetupBox" style="margin-top:12px"></div>'
    : '';
  bindAccountActions(u);
  var manage = document.getElementById('usersManage');
  if (!me || me.role !== 'owner') {
    manage.style.display = 'none';
    return;
  }
  manage.style.display = '';
  var r = await api('/admin/users');
  if (!r.data.migrated) {
    document.getElementById('usersList').innerHTML =
      '<div class="warn" style="margin:12px var(--card-x)">多用户表未建，先执行迁移 0005。</div>';
    return;
  }
  document.getElementById('usersList').innerHTML = r.data.users.length
    ? '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>用户名</th>' +
      '<th>角色</th><th>状态</th><th>两步验证</th><th>最近登录</th><th></th>' +
      '</tr></thead><tbody>' +
      r.data.users.map(function (x) {
        return '<tr><td>' + esc(x.username) + '</td><td>' +
          esc(roleName(x.role)) + '</td><td>' +
          (x.status === 'active'
            ? '<span class="tag green">启用</span>'
            : '<span class="tag red">停用</span>') + '</td><td>' +
          (x.totp_enabled
            ? '<span class="tag green">已开启</span>'
            : '<span class="tag gray">未开启</span>') + '</td><td>' +
          fmtTime(x.last_login_at) + '</td>' +
          '<td class="acts">' +
          '<button class="ghost small" data-user-rename="' + esc(x.id) +
          '" data-name="' + esc(x.username) + '">改用户名</button>' +
          '<button class="ghost small" data-user-role="' + esc(x.id) +
          '" data-role="' + esc(x.role) + '">改角色</button>' +
          '<button class="ghost small" data-user-status="' + esc(x.id) +
          '" data-status="' + esc(x.status) + '">' +
          (x.status === 'active' ? '停用' : '启用') + '</button>' +
          '<button class="ghost small" data-user-resetpw="' + esc(x.id) +
          '">重置密码</button>' +
          '<button class="ghost small" data-user-reset2fa="' + esc(x.id) +
          '">重置两步验证</button>' +
          '<button class="danger small" data-user-delete="' + esc(x.id) +
          '" data-name="' + esc(x.username) + '">删除</button>' +
          '</td></tr>';
      }).join('') + '</tbody></table></div>'
    : emptyBox('还没有账号用户。先建一个 owner 账号，再用账号登录开启两步验证。');
  bindUserActions();
}
async function loadUsers() {
  setBusy('tab-users', true);
  usersSkeleton();
  try { await loadUsersInner(); }
  catch (e) {
    if (e && e.message === 'unauthorized') throw e;
    document.getElementById('usersList').innerHTML = loadErrorHtml('loadUsers');
  } finally { setBusy('tab-users', false); }
}
function accountResult(html) {
  document.getElementById('accountResult').innerHTML = html;
}
function showRecoveryCodes(codes) {
  accountResult('<div class="warn"><b>恢复码只显示这一次。</b>' +
    '请保存好；验证器丢失时可用恢复码登录，每个只能用一次。</div>' +
    '<textarea class="codes" readonly>' + esc(codes.join('\\n')) + '</textarea>');
}
function bindAccountActions(u) {
  var nameBtn = document.getElementById('accUsernameBtn');
  if (nameBtn) nameBtn.addEventListener('click', async function () {
    var r = await busyBtn(nameBtn, '修改中…', function () {
      return api('/admin/account/username', { method: 'POST',
        body: JSON.stringify({
          username: document.getElementById('accUsername').value.trim(),
          password: document.getElementById('accUsernamePw').value }) });
    });
    if (r.data.ok) {
      accountResult('<div class="okbox">用户名已修改，下次用新用户名登录。</div>');
      meCache = null; loadMe(); loadUsers();
    } else {
      accountResult('<div class="bad">修改失败：' +
        (r.data.error === 'username_taken' ? '用户名已存在。'
          : '当前密码不正确或用户名格式不正确。') + '</div>');
    }
  });
  var pwBtn = document.getElementById('accPwBtn');
  if (pwBtn) pwBtn.addEventListener('click', async function () {
    var r = await busyBtn(pwBtn, '修改中…', function () {
      return api('/admin/account/password', { method: 'POST',
        body: JSON.stringify({
          current_password: document.getElementById('accCurPw').value,
          new_password: document.getElementById('accNewPw').value }) });
    });
    accountResult(r.data.ok
      ? '<div class="okbox">密码已修改，其他设备会话已失效。</div>'
      : '<div class="bad">修改失败：当前密码不正确或新密码太短。</div>');
  });
  var setupBtn = document.getElementById('accTotpSetupBtn');
  if (setupBtn) setupBtn.addEventListener('click', async function () {
    var r = await busyBtn(setupBtn, '生成中…', function () {
      return api('/admin/account/totp/setup', { method: 'POST', body: '{}' });
    });
    if (!r.data.ok) {
      accountResult('<div class="bad">生成失败：' + esc(r.data.error) + '</div>');
      return;
    }
    document.getElementById('totpSetupBox').innerHTML =
      '<div class="warn">用验证器 App（如 Google Authenticator、' +
      'Microsoft Authenticator）手动添加密钥，或复制 otpauth 链接导入；' +
      '添加后输入验证器显示的 6 位码确认开启。</div>' +
      '<div class="field"><label>密钥（手动添加）</label>' +
      '<input readonly value="' + esc(r.data.secret) + '"></div>' +
      '<div class="field"><label>otpauth 链接</label>' +
      '<input readonly value="' + esc(r.data.otpauth_url) + '"></div>' +
      '<div class="field"><label>验证器 6 位码</label>' +
      '<input id="totpEnableCode" inputmode="numeric" ' +
      'autocomplete="one-time-code" placeholder="输入 6 位码"></div>' +
      '<div class="form-actions"><button id="totpEnableBtn" class="btn-main">确认开启两步验证</button></div>';
    document.getElementById('totpEnableBtn')
      .addEventListener('click', async function () {
        var btn = this;
        var rr = await busyBtn(btn, '验证中…', function () {
          return api('/admin/account/totp/enable', { method: 'POST',
            body: JSON.stringify({
              code: document.getElementById('totpEnableCode').value.trim() }) });
        });
        if (rr.data.ok) {
          showRecoveryCodes(rr.data.recovery_codes || []);
          loadUsers();
        } else {
          accountResult('<div class="bad">验证码不正确，确认手机时间准确后重试。</div>');
        }
      });
  });
  var disableBtn = document.getElementById('accTotpDisableBtn');
  if (disableBtn) disableBtn.addEventListener('click', async function () {
    if (!await confirmBox('关闭两步验证？',
      '需要当前密码与验证器动态码确认。', '继续')) return;
    var code = await promptBox('关闭两步验证', '验证器 6 位码（或恢复码）');
    if (!code) return;
    var body = { password: document.getElementById('accCurPw').value };
    if (/^\\d{6}$/.test(code.trim())) body.code = code.trim();
    else body.recovery_code = code.trim();
    var r = await api('/admin/account/totp/disable',
      { method: 'POST', body: JSON.stringify(body) });
    accountResult(r.data.ok
      ? '<div class="okbox">两步验证已关闭。</div>'
      : '<div class="bad">关闭失败：密码或验证码不正确。</div>');
    if (r.data.ok) loadUsers();
  });
  var recoveryBtn = document.getElementById('accRecoveryBtn');
  if (recoveryBtn) recoveryBtn.addEventListener('click', async function () {
    var code = await promptBox('重新生成恢复码', '验证器 6 位码（旧恢复码作废）');
    if (!code) return;
    var r = await api('/admin/account/recovery/regenerate',
      { method: 'POST', body: JSON.stringify({
        password: document.getElementById('accCurPw').value,
        code: code.trim() }) });
    if (r.data.ok) showRecoveryCodes(r.data.recovery_codes || []);
    else accountResult('<div class="bad">生成失败：密码或验证码不正确。</div>');
  });
}
function bindUserActions() {
  document.querySelectorAll('[data-user-rename]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      var next = await promptBox('修改用户名',
        '新用户名（小写字母/数字/._-，3–32 位）',
        btn.getAttribute('data-name'));
      if (!next) return;
      var r = await api('/admin/users/rename', { method: 'POST',
        body: JSON.stringify({ id: btn.getAttribute('data-user-rename'),
          username: next.trim() }) });
      alert(r.data.ok ? '用户名已修改，该用户需重新登录。'
        : r.data.error === 'username_taken' ? '用户名已存在。'
        : '修改失败：' + r.data.error);
      loadUsers();
    });
  });
  document.querySelectorAll('[data-user-role]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      var next = await promptBox('修改角色', '新角色：owner / admin / viewer',
        btn.getAttribute('data-role'));
      if (!next) return;
      var r = await api('/admin/users/update', { method: 'POST',
        body: JSON.stringify({ id: btn.getAttribute('data-user-role'),
          role: next.trim() }) });
      alert(r.data.ok ? '角色已更新。'
        : '更新失败：' + (r.data.detail || r.data.error));
      loadUsers();
    });
  });
  document.querySelectorAll('[data-user-status]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      var next = btn.getAttribute('data-status') === 'active'
        ? 'disabled' : 'active';
      var r = await api('/admin/users/update', { method: 'POST',
        body: JSON.stringify({ id: btn.getAttribute('data-user-status'),
          status: next }) });
      alert(r.data.ok ? '状态已更新。'
        : '更新失败：' + (r.data.detail || r.data.error));
      loadUsers();
    });
  });
  document.querySelectorAll('[data-user-resetpw]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      var pw = await promptBox('重置密码', '新密码（至少 8 位）', '', 'password');
      if (!pw) return;
      var r = await api('/admin/users/reset-password', { method: 'POST',
        body: JSON.stringify({ id: btn.getAttribute('data-user-resetpw'),
          password: pw }) });
      alert(r.data.ok ? '密码已重置，该用户旧会话已失效。'
        : '重置失败：' + r.data.error);
    });
  });
  document.querySelectorAll('[data-user-reset2fa]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      if (!await confirmBox('重置该用户两步验证？',
        '其验证器与恢复码将失效，下次登录只需密码。', '确认重置')) return;
      var r = await api('/admin/users/reset-2fa', { method: 'POST',
        body: JSON.stringify({ id: btn.getAttribute('data-user-reset2fa') }) });
      alert(r.data.ok ? '两步验证已重置。' : '重置失败：' + r.data.error);
      loadUsers();
    });
  });
  document.querySelectorAll('[data-user-delete]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      if (!await confirmBox('删除用户 ' + btn.getAttribute('data-name') + '？',
        '删除后该账号不能再登录，审计记录保留。', '确认删除')) return;
      var r = await api('/admin/users/delete', { method: 'POST',
        body: JSON.stringify({ id: btn.getAttribute('data-user-delete') }) });
      alert(r.data.ok ? '用户已删除。'
        : '删除失败：' + (r.data.detail || r.data.error));
      loadUsers();
    });
  });
}
document.getElementById('createUserBtn').addEventListener('click', async function () {
  var btn = this;
  var r = await busyBtn(btn, '创建中…', function () {
    return api('/admin/users', { method: 'POST', body: JSON.stringify({
      username: document.getElementById('newUsername').value.trim(),
      password: document.getElementById('newUserPassword').value,
      role: document.getElementById('newUserRole').value }) });
  });
  alert(r.data.ok ? '用户已创建。'
    : r.data.error === 'username_taken' ? '用户名已存在。'
    : r.data.error === 'migration_required'
      ? '多用户表未建，先执行迁移 0005。'
      : '创建失败：用户名格式或密码长度不正确。');
  if (r.data.ok) {
    document.getElementById('newUserPassword').value = '';
    loadUsers();
  }
});
document.querySelectorAll('nav.tabs button').forEach(function (btn) {
  btn.addEventListener('click', function () {
    document.querySelectorAll('nav.tabs button').forEach(function (b) {
      b.classList.remove('on');
    });
    btn.classList.add('on');
    ['dash', 'codes', 'orders', 'ent', 'devices', 'apps', 'audit', 'system',
      'reports', 'sync', 'security', 'users', 'selftest', 'maintenance', 'appearance'].forEach(function (t) {
      document.getElementById('tab-' + t).style.display =
        t === btn.getAttribute('data-tab') ? '' : 'none';
    });
    var tab = btn.getAttribute('data-tab');
    var heads = { dash: ['仪表盘', '收入、库存与激活情况'],
      codes: ['激活码', '生成、查询与作废兑换码'],
      orders: ['订单', '爱发电订单与发码状态'],
      ent: ['权益', '按设备或后四位查询开通状态'],
      devices: ['设备', '按设备看各应用订阅与异常标记'],
      apps: ['应用', '管理合集里的全部软件与套餐'],
      audit: ['审计日志', '后台关键操作记录'],
      system: ['系统状态', '运行状态'],
      reports: ['报表', '按月导出收入与激活报表'],
      sync: ['爱发电同步', '同步状态、日志与手动重试'],
      security: ['登录安全', '登录记录与失败锁定'],
      users: ['用户管理', '后台账号、角色与两步验证'],
      selftest: ['接口自测', '一键检查接口与配置'],
      maintenance: ['备份与清理', '数据保留、归档与导出'],
      appearance: ['外观设置', '主题与快捷键'] };
    document.getElementById('pageTitle').textContent = heads[tab][0];
    document.getElementById('pageSub').textContent = heads[tab][1];
    document.getElementById('topbarTitle').textContent = heads[tab][0];
    closeSidebar();
    if (tab === 'dash') loadDash();
    if (tab === 'codes') loadCodes();
    if (tab === 'orders') loadOrders();
    if (tab === 'apps') loadApps();
    if (tab === 'audit') loadAudit();
    if (tab === 'system') loadSystem();
    if (tab === 'sync' || tab === 'security' || tab === 'maintenance') {
      loadSystemExtras();
    }
    if (tab === 'devices') loadDevices();
    if (tab === 'users') loadUsers();
    var anchor = btn.getAttribute('data-anchor');
    if (anchor) {
      setTimeout(function () {
        var el = document.getElementById(anchor);
        if (el) el.scrollIntoView({ behavior: 'smooth', block: 'center' });
        if (el && el.tagName === 'INPUT') el.focus();
      }, 350);
    }
  });
});
document.getElementById('logoutBtn').addEventListener('click', async function () {
  await busyBtn(this, '退出中…', function () {
    return api('/admin/logout', { method: 'POST', body: '{}' });
  });
  location.reload();
});
document.getElementById('globalSearch').addEventListener('keydown', async function (e) {
  if (e.key !== 'Enter') return;
  var q = this.value.trim();
  if (!q) return;
  var codesR = await api(withApp('/admin/codes?limit=10&q=' +
    encodeURIComponent(q)));
  var ordersR = await api(withApp('/admin/orders?limit=10&q=' +
    encodeURIComponent(q)));
  var codes = codesR.data.codes || [];
  var orders = ordersR.data.orders || [];
  if (!codes.length && !orders.length) {
    detailModal('搜索结果', [['关键词', q], ['结果', '没有匹配的激活码或订单']]);
    return;
  }
  openModal('<h3>搜索结果</h3>' +
    codes.map(function (c, i) {
      return '<div class="item"><div class="item-top"><div class="item-title">' +
        planName(c.plan) + ' ****' + esc(c.code_last4 || '????') + '</div>' +
        statusTag(c) + '</div><div class="item-sub">' + esc(c.app_id) +
        ' · 设备 ' + esc(c.device_id || '-') + ' · 到期 ' +
        fmtTime(c.expires_at) + '</div><div class="item-actions">' +
        '<button class="ghost small" data-gs-code="' + i + '">查看详情</button>' +
        '</div></div>';
    }).join('') +
    orders.map(function (o, i) {
      return '<div class="item"><div class="item-top"><div class="item-title">订单 ' +
        esc(o.out_trade_no) + '</div></div><div class="item-sub">' +
        esc(o.buyer_name || '未知买家') + ' · ' + money(o.total_amount) +
        ' · ' + (o.activated ? '已激活' : '未激活') +
        '</div><div class="item-actions">' +
        '<button class="ghost small" data-gs-order="' + i + '">查看详情</button>' +
        '</div></div>';
    }).join('') +
    '<div class="row" style="margin-top:14px">' +
    '<button class="ghost" onclick="closeModal()">关闭</button></div>');
  document.querySelectorAll('[data-gs-code]').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var c = codes[Number(btn.getAttribute('data-gs-code'))];
      detailModal(planName(c.plan) + ' ****' + (c.code_last4 || '????'), [
        ['应用', c.app_id], ['状态', c.display_status || c.status],
        ['备注', c.note || '-'], ['批次', c.batch_id || '-'],
        ['设备', c.device_id || '-'], ['到期', fmtTime(c.expires_at)],
        ['订单', c.order_no || '-'], ['转移', c.transfer_count + ' 次']]);
    });
  });
  document.querySelectorAll('[data-gs-order]').forEach(function (btn) {
    btn.addEventListener('click', function () {
      var o = orders[Number(btn.getAttribute('data-gs-order'))];
      detailModal('订单详情', [
        ['买家', o.buyer_name || '未知买家'], ['应用', o.app_id],
        ['金额', money(o.total_amount)], ['订单号', o.out_trade_no],
        ['发出码', o.code_last4 ? '****' + o.code_last4 : '未关联'],
        ['激活状态', o.activated ? '已激活' : '未激活'],
        ['到期', fmtTime(o.expires_at)]]);
    });
  });
});
document.getElementById('syncBtn').addEventListener('click', async function () {
  var btn = this;
  await busyBtn(btn, '同步中…', async function () {
  try {
    var r = await api('/admin/sync', { method: 'POST', body: '{}' });
    if (r.data.ok) {
      alert('同步完成：拉取 ' + r.data.fetched + ' 单，新增 ' + r.data.inserted +
        '，关联码 ' + r.data.matched + '。');
    } else {
      alert('同步失败：' + (r.data.error === 'afdian_not_configured'
        ? '未配置爱发电凭据。' : (r.data.detail || r.data.error)));
    }
  } catch (e) { alert('同步请求失败，请重试。'); }
  });
  loadDash();
});
document.getElementById('genBtn').addEventListener('click', async function () {
  var restock = document.getElementById('genRestock').checked;
  if (restock && !await confirmBox('补货到爱发电？', '生成的码会追加到对应方案的自动随机回复。确认没有开启模式 B 自动发码，两者互斥。', '继续')) return;
  var body = {
    app: document.getElementById('genApp').value || 'todays',
    plan: document.getElementById('genPlan').value,
    count: Number(document.getElementById('genCount').value),
    channel: document.getElementById('genChannel').value || 'manual',
    restock: restock
  };
  var batch = document.getElementById('genBatch').value.trim();
  if (batch) body.batch_id = batch;
  var genNote = document.getElementById('genNote').value.trim();
  if (genNote) body.note = genNote;
  var expireDays = document.getElementById('genExpireDays').value;
  if (expireDays) body.expires_unused_days = Number(expireDays);
  var r = await busyBtn(document.getElementById('genBtn'), '生成中…', function () {
    return api('/admin/codes/generate', { method: 'POST', body: JSON.stringify(body) });
  });
  var box = document.getElementById('genResult');
  if (!r.data.ok) {
    box.innerHTML = '<div class="bad">生成失败：' + esc(r.data.error) + '</div>';
    return;
  }
  lastGenerated = r.data;
  var restockText = '';
  if (r.data.restock) {
    restockText = r.data.restock.ok
      ? '<div class="okbox">已补货到爱发电：append ' + r.data.restock.restocked + ' 个码。</div>'
      : '<div class="bad">补货失败：' + esc(r.data.restock.error) +
        '。码已生成，可手动复制粘贴，或稍后重试补货。</div>';
  }
  box.innerHTML = '<div class="warn"><b>激活码原文只显示这一次！</b>' +
    '关闭或刷新页面后不可再看（数据库只存哈希）。请立即复制保存，' +
    '或粘贴进爱发电方案自动随机回复（一行一个）。批次：' +
    esc(r.data.batch_id) + '</div>' + restockText +
    '<textarea class="codes" id="genCodes" readonly>' +
    esc(r.data.codes.join('\\n')) + '</textarea>' +
    '<div class="row"><button id="copyCodes">一键复制全部</button>' +
    '<button class="ghost" id="dlTxt">下载 txt</button>' +
    '<button class="ghost" id="dlCsv">下载 csv</button>' +
    (restock && !(r.data.restock && r.data.restock.ok)
      ? '<button id="retryRestock">重试补货 append</button>' : '') +
    '<button class="ghost" id="copyDeepLinks">复制深链</button></div>' +
    '<p class="muted" style="margin:10px 0 0">深链形如 ' +
    esc((r.data.app || 'todays')) + '://activate?code=激活码，' +
    '用户点开可直达激活页（需 App 已注册该 scheme）。' +
    (r.data.warning ? '注意：' + esc(r.data.detail) : '') + '</p>';
  document.getElementById('copyDeepLinks').addEventListener('click', async function () {
    var scheme = (lastGenerated.app || 'todays');
    var text = lastGenerated.codes.map(function (c) {
      return scheme + '://activate?code=' + encodeURIComponent(c);
    }).join('\\n');
    try { await navigator.clipboard.writeText(text); } catch (e) {}
    this.textContent = '已复制深链';
  });
  document.getElementById('copyCodes').addEventListener('click', async function () {
    var text = lastGenerated.codes.join('\\n');
    try { await navigator.clipboard.writeText(text); alert('已复制 ' +
      lastGenerated.codes.length + ' 个码。'); }
    catch (e) {
      var ta = document.getElementById('genCodes');
      ta.select(); document.execCommand('copy'); alert('已复制。');
    }
  });
  function download(name, text, type) {
    var a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([text], { type: type }));
    a.download = name; a.click();
    URL.revokeObjectURL(a.href);
  }
  document.getElementById('dlTxt').addEventListener('click', function () {
    download('todays-codes-' + lastGenerated.batch_id + '.txt',
      lastGenerated.codes.join('\\n'), 'text/plain');
  });
  document.getElementById('dlCsv').addEventListener('click', function () {
    download('todays-codes-' + lastGenerated.batch_id + '.csv',
      'code,plan,batch_id\\n' + lastGenerated.codes.map(function (c) {
        return c + ',' + (lastGenerated.app || 'todays') + ',' + lastGenerated.plan + ',' + lastGenerated.batch_id;
      }).join('\\n'), 'text/csv');
  });
  var retry = document.getElementById('retryRestock');
  if (retry) retry.addEventListener('click', async function () {
    if (!await confirmBox('补货到爱发电？', '把这批码追加到自动随机回复。', '确认补货')) return;
    var rr = await busyBtn(retry, '补货中…', function () {
      return api('/admin/afdian/restock', { method: 'POST',
        body: JSON.stringify({ app: lastGenerated.app || 'todays',
          plan: lastGenerated.plan,
          codes: lastGenerated.codes, mode: 'append', confirm: true }) });
    });
    alert(rr.data.ok ? '补货成功：' + rr.data.restocked + ' 个。'
      : '补货失败：' + (rr.data.detail || rr.data.error));
    loadDash();
  });
  loadDash();
});
document.getElementById('searchCodesBtn').addEventListener('click', function () {
  pageState.codes.page = 0;
  busyBtn(this, '查询中…', loadCodes);
});
document.getElementById('searchOrdersBtn').addEventListener('click', function () {
  pageState.orders.page = 0;
  busyBtn(this, '查询中…', loadOrders);
});
document.getElementById('exportBtn').addEventListener('click', function () {
  var btn = this;
  busyBtn(btn, '导出中…', function () {
    location.href = withApp('/admin/codes/export');
    return new Promise(function (res) { setTimeout(res, 800); });
  });
});
document.getElementById('revokeBatchBtn').addEventListener('click', async function () {
  var batch = document.getElementById('fBatch').value.trim();
  if (!batch) {
    await confirmBox('先填批次号', '在上面的批次输入框填要作废的批次，再点整批作废。', '知道了');
    return;
  }
  if (!await confirmBox('整批作废 ' + batch + '？',
    '该批未作废的码全部作废，已激活权益也会失效。', '确认作废')) return;
  var r = await busyBtn(document.getElementById('revokeBatchBtn'), '作废中…',
    function () {
      return api('/admin/codes/revoke-batch', { method: 'POST',
        body: JSON.stringify({ batch_id: batch }) });
    });
  showUndo(r.data, '整批已作废 ' + r.data.revoked + ' 个码');
  loadCodes(); loadDash();
});
document.getElementById('entBtn').addEventListener('click', async function () {
  var type = document.getElementById('entType').value;
  var q = document.getElementById('entQ').value.trim();
  var box = document.getElementById('entResult');
  if (!q) { box.innerHTML = '<div class="bad">请输入查询内容。</div>'; return; }
  window._entFilter = null;
  setBusy('tab-ent', true);
  entSkeleton();
  var r;
  try {
    r = await busyBtn(document.getElementById('entBtn'), '查询中…', function () {
      return api(withApp('/admin/entitlements?type=' + type + '&q=' +
        encodeURIComponent(q)));
    });
  } catch (e) {
    setBusy('tab-ent', false);
    if (e && e.message === 'unauthorized') throw e;
    PAGE_ERROR.ent();
    return;
  }
  setBusy('tab-ent', false);
  var htmlOut = '';
  if (!r.data.results.length) {
    htmlOut += '<div class="card flush">' + emptyBox('没有查到相关权益。') +
      '</div><p class="muted">' +
      (type === 'last4' && r.data.legacy_without_last4 > 0
        ? '注意：有 ' + r.data.legacy_without_last4 +
          ' 个旧码没有后四位记录（升级前生成），后四位查询不到它们，请用 device_id 查。'
        : '') + '</p>';
  } else {
    htmlOut += '<div class="group-title">查询结果</div><div class="card flush">' +
      r.data.results.map(function (c) {
        return '<div class="item"><div class="item-top">' +
          '<div class="item-title">' + planName(c.plan) + ' ****' +
          esc(c.code_last4 || '????') + '</div>' + statusTag(c) + '</div>' +
          '<div class="item-sub">设备 ' + esc(c.device_id || '-') +
          '<br>到期 ' + fmtTime(c.expires_at) + ' · 转移 ' + c.transfer_count +
          ' 次' + (c.last_transfer_at ? '，最近 ' + fmtTime(c.last_transfer_at) : '') +
          '</div><div class="item-actions">' +
          '<button class="danger small" data-revoke="' + c.id + '">作废</button>' +
          (c.device_id
            ? '<button class="ghost small" data-unbind="' + c.id + '">解绑</button>'
            : '') + '</div></div>';
      }).join('') + '</div>';
  }
  box.innerHTML = htmlOut;
  bindCodeActions(box);
});
document.getElementById('appSwitch').addEventListener('change', function () {
  currentApp = this.value;
  updateAppPickerLabel();
  renderAppPicker();
  if (currentApp !== 'all') document.getElementById('genApp').value = currentApp;
  loadDash(); loadCodes(); loadOrders(); loadAudit();
});
document.getElementById('appSaveBtn').addEventListener('click', async function () {
  function num(id) {
    var v = document.getElementById(id).value;
    return v === '' ? null : Number(v);
  }
  function txt(id) { return document.getElementById(id).value.trim() || null; }
  var body = {
    id: document.getElementById('appId').value.trim(),
    name: document.getElementById('appName').value.trim(),
    package_name: txt('appPackage'), platform: txt('appPlatform'),
    afdian_url: txt('appAfdian'),
    status: document.getElementById('appStatus').value,
    announcement: txt('appAnnouncement'),
    min_app_version: txt('appMinVersion'),
    latest_version: txt('appLatestVersion'),
    force_update_message: txt('appForceMsg'),
    plans: [
      { plan: 'monthly', price_cny: num('appMonthlyPrice'),
        price_display: num('appMonthlyPrice') == null ? '' : '¥' + num('appMonthlyPrice'),
        duration_days: num('appMonthlyDays') || 31, purchasable: true,
        afdian_plan_id: txt('appMonthlyPlanId') },
      { plan: 'yearly', price_cny: num('appYearlyPrice'),
        price_display: num('appYearlyPrice') == null ? '' : '¥' + num('appYearlyPrice'),
        duration_days: num('appYearlyDays') || 365, purchasable: true,
        afdian_plan_id: txt('appYearlyPlanId') }
    ]
  };
  var r = await busyBtn(document.getElementById('appSaveBtn'), '保存中…', function () {
    return api('/admin/apps', { method: 'POST', body: JSON.stringify(body) });
  });
  var box = document.getElementById('appSaveResult');
  box.innerHTML = r.data.ok
    ? '<div class="okbox">已保存应用 ' + esc(r.data.app.id) + '。</div>'
    : '<div class="bad">保存失败：' + esc(r.data.detail || r.data.error) + '</div>';
  if (r.data.ok) { await loadApps(); loadDash(); }
});
function closeSidebar() {
  document.getElementById('sidebar').classList.remove('open');
  document.getElementById('sidebarScrim').classList.remove('open');
}
document.getElementById('burgerBtn').addEventListener('click', function () {
  document.getElementById('sidebar').classList.add('open');
  document.getElementById('sidebarScrim').classList.add('open');
});
document.getElementById('sidebarScrim').addEventListener('click', closeSidebar);
document.getElementById('logoutBtnTop').addEventListener('click', function () {
  document.getElementById('logoutBtn').click();
});
document.getElementById('appPickerBtn').addEventListener('click', function (e) {
  e.stopPropagation();
  var panel = document.getElementById('appPanel');
  var opening = !panel.classList.contains('open');
  panel.classList.toggle('open');
  if (opening) {
    renderAppPicker();
    document.getElementById('appSearch').focus();
  }
});
document.getElementById('appPanel').addEventListener('click', function (e) {
  e.stopPropagation();
});
document.addEventListener('click', closeAppPanel);
document.getElementById('appSearch').addEventListener('input', renderAppPicker);
document.getElementById('appsSearch').addEventListener('input', renderAppsList);
document.getElementById('modalScrim').addEventListener('click', function (e) {
  if (e.target === this) closeModal();
});
document.querySelectorAll('#trendSeg button').forEach(function (btn) {
  btn.addEventListener('click', function () {
    document.querySelectorAll('#trendSeg button').forEach(function (b) {
      b.classList.remove('on');
    });
    btn.classList.add('on');
    if (window._trendDays) {
      document.getElementById('trendChart').innerHTML =
        trendChart(window._trendDays.slice(-Number(btn.getAttribute('data-days'))));
    }
  });
});
document.querySelectorAll('#entSeg button').forEach(function (btn) {
  btn.addEventListener('click', function () {
    document.querySelectorAll('#entSeg button').forEach(function (b) {
      b.classList.remove('on');
    });
    btn.classList.add('on');
    loadEntList(btn.getAttribute('data-filter'));
  });
});
document.getElementById('bulkClearBtn').addEventListener('click', function () {
  document.querySelectorAll('[data-code-check]:checked').forEach(function (el) {
    el.checked = false;
  });
  updateBulkBar();
});
document.getElementById('bulkRevokeBtn').addEventListener('click', async function () {
  var ids = selectedCodeIds();
  if (!ids.length) return;
  if (!await confirmBox('作废选中的 ' + ids.length + ' 个码？',
    '已激活的权益会立即失效。', '确认作废')) return;
  var r = await busyBtn(document.getElementById('bulkRevokeBtn'), '作废中…',
    function () {
      return api('/admin/codes/revoke-ids', { method: 'POST',
        body: JSON.stringify({ ids: ids }) });
    });
  showUndo(r.data, '已作废 ' + r.data.revoked + ' 个码');
  loadCodes(); loadDash();
});
document.getElementById('bulkDeleteBtn').addEventListener('click', async function () {
  var ids = selectedCodeIds();
  if (!ids.length) return;
  var cache = window._codesCache || [];
  var deletable = ids.filter(function (id) {
    var c = cache.filter(function (x) { return x.id === id; })[0];
    return c && ['revoked', 'expired', 'expired_unused']
      .indexOf(c.display_status) >= 0;
  }).length;
  var skip = ids.length - deletable;
  if (!deletable) {
    await confirmBox('选中的都不能删',
      '只有已作废、已过期的记录能删，未使用和有效权益请先作废。', '知道了');
    return;
  }
  if (!await confirmBox('删除选中的 ' + deletable + ' 条记录？',
    '删掉后不可恢复。' + (skip
      ? '另有 ' + skip + ' 条未使用/有效权益会跳过，不删除。' : '') +
    '关联订单会保留。', '确认删除')) return;
  var r = await busyBtn(document.getElementById('bulkDeleteBtn'), '删除中…',
    function () {
      return api(withApp('/admin/codes/delete'), { method: 'POST',
        body: JSON.stringify({ ids: ids, mode: 'bulk' }) });
    });
  showUndo(r.data, '已删除 ' + r.data.deleted + ' 条' +
    (r.data.skipped ? '，跳过 ' + r.data.skipped + ' 条' : ''));
  loadCodes(); loadDash();
});
document.getElementById('cleanupCodesBtn').addEventListener('click', async function () {
  var stats = await busyBtn(this, '统计中…', function () {
    return api(withApp('/admin/codes/stats'));
  });
  var ov = (stats.data && stats.data.overview) || {};
  var n = (ov.revoked || 0) + (ov.expired || 0);
  var scope = currentApp === 'all' ? '全部应用' : '当前应用';
  if (!await confirmBox('清理' + scope + '的已作废/已过期记录？',
    '预计删除约 ' + n + ' 条（未用已过期的也一并清理，实际以删除结果为准）。' +
    '删掉后不可恢复，未使用和有效权益不受影响，关联订单会保留。',
    '确认清理')) return;
  var r = await busyBtn(document.getElementById('cleanupCodesBtn'), '清理中…',
    function () {
      return api(withApp('/admin/codes/delete'), { method: 'POST',
        body: JSON.stringify({ cleanup: true }) });
    });
  showUndo(r.data, '已清理 ' + r.data.deleted + ' 条');
  loadCodes(); loadDash();
});
document.getElementById('bulkExportBtn').addEventListener('click', function () {
  var ids = selectedCodeIds();
  var rows = (window._codesCache || []).filter(function (c) {
    return ids.indexOf(c.id) >= 0;
  });
  var csv = 'app_id,plan,code_last4,status,batch_id,channel,device_id,expires_at\\n' +
    rows.map(function (c) {
      return [c.app_id, c.plan, c.code_last4, c.display_status || c.status,
        c.batch_id, c.channel, c.device_id, c.expires_at]
        .map(function (v) { return v == null ? '' : v; }).join(',');
    }).join('\\n');
  var a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv' }));
  a.download = 'selected-codes.csv'; a.click();
  URL.revokeObjectURL(a.href);
});
document.getElementById('auditSearchBtn').addEventListener('click', function () {
  busyBtn(this, '查询中…', loadAudit);
});
document.getElementById('backupBtn').addEventListener('click', function () {
  busyBtn(this, '导出中…', function () {
    location.href = '/admin/backup';
    return new Promise(function (res) { setTimeout(res, 800); });
  });
});
document.getElementById('sysExportBtn').addEventListener('click', function () {
  busyBtn(this, '导出中…', function () {
    location.href = withApp('/admin/codes/export');
    return new Promise(function (res) { setTimeout(res, 800); });
  });
});
document.addEventListener('click', function (e) {
  var btn = e.target.closest ? e.target.closest('[data-restock-plan]') : null;
  if (!btn) return;
  document.querySelector('[data-tab="codes"]').click();
  document.getElementById('genPlan').value = btn.getAttribute('data-restock-plan');
  document.getElementById('genRestock').checked = true;
  window.scrollTo({ top: 0, behavior: 'smooth' });
});

document.getElementById('deviceSearchBtn').addEventListener('click', function () {
  pageState.devices.page = 0;
  busyBtn(this, '查询中…', loadDevices);
});
document.getElementById('importBtn').addEventListener('click', async function () {
  var text = document.getElementById('importCodes').value;
  if (!text.trim()) { alert('先粘贴要导入的激活码。'); return; }
  var body = { text: text,
    app: document.getElementById('genApp').value || 'todays' };
  var plan = document.getElementById('importPlan').value;
  if (plan) body.plan = plan;
  var note = document.getElementById('importNote').value.trim();
  if (note) body.note = note;
  var r = await busyBtn(this, '导入中…', function () {
    return api('/admin/codes/import', { method: 'POST',
      body: JSON.stringify(body) });
  });
  var box = document.getElementById('importResult');
  box.innerHTML = r.data.ok
    ? '<div class="okbox">导入 ' + r.data.imported + ' 个，重复跳过 ' +
      r.data.duplicates + ' 个' +
      (r.data.duplicate_last4.length
        ? '（后四位 ' + esc(r.data.duplicate_last4.join('、')) + '）' : '') +
      '，无法识别 ' + r.data.invalid + ' 行。批次 ' +
      esc(r.data.batch_id) + '。</div>'
    : '<div class="bad">导入失败：' + esc(r.data.error) + '</div>';
  if (r.data.ok) { loadCodes(); loadDash(); }
});
document.getElementById('selftestBtn').addEventListener('click', async function () {
  var r = await busyBtn(this, '自测中…', function () {
    return api('/admin/selftest', { method: 'POST',
      body: JSON.stringify({ app: currentApp === 'all' ? 'todays' : currentApp }) });
  });
  document.getElementById('selftestResult').innerHTML =
    '<div class="tbl-wrap"><table class="tbl"><thead><tr><th>检查项</th>' +
    '<th>结果</th><th class="num">耗时</th><th>说明</th></tr></thead><tbody>' +
    (r.data.checks || []).map(function (c) {
      return '<tr><td>' + esc(c.name) + '</td><td>' +
        (c.ok ? '<span class="tag green">通过</span>'
          : '<span class="tag red">失败</span>') +
        '</td><td class="num">' + c.ms + ' ms</td><td>' + esc(c.detail) +
        '</td></tr>';
    }).join('') + '</tbody></table></div>';
});
document.getElementById('reportBtn').addEventListener('click', function () {
  var month = document.getElementById('reportMonth').value;
  var path = '/admin/reports/monthly' + (month ? '?month=' + month : '');
  location.href = withApp(path);
});
document.getElementById('cleanupBtn').addEventListener('click', async function () {
  var days = Number(document.getElementById('auditKeepDays').value);
  if (!await confirmBox('清理审计日志？',
    '删除 ' + days + ' 天前的审计记录，删掉后不可恢复。', '确认清理')) return;
  var r = await busyBtn(this, '清理中…', function () {
    return api('/admin/maintenance', { method: 'POST',
      body: JSON.stringify({ cleanup_audit_days: days,
        auto_archive: document.getElementById('autoArchive').checked }) });
  });
  document.getElementById('cleanupResult').innerHTML =
    '<div class="okbox">已清理审计记录 ' + (r.data.audit_deleted || 0) +
    ' 条，自动归档' + (r.data.auto_archive ? '已开启' : '已关闭') + '。</div>';
});
document.getElementById('archiveNowBtn').addEventListener('click', async function () {
  if (!await confirmBox('归档过期码？',
    '删除过期/作废超过 90 天的记录，审计里留痕。', '确认归档')) return;
  var r = await busyBtn(this, '归档中…', function () {
    return api('/admin/maintenance', { method: 'POST',
      body: JSON.stringify({ archive_now: true,
        auto_archive: document.getElementById('autoArchive').checked }) });
  });
  document.getElementById('cleanupResult').innerHTML =
    '<div class="okbox">已归档 ' + (r.data.archived || 0) + ' 条。</div>';
  loadDash();
});
document.getElementById('autoArchive').addEventListener('change', async function () {
  await api('/admin/maintenance', { method: 'POST',
    body: JSON.stringify({ auto_archive: this.checked }) });
});
// 常用筛选保存/恢复（本地）
function saveFilter(key, ids) {
  var data = {};
  ids.forEach(function (id) { data[id] = document.getElementById(id).value; });
  try { localStorage.setItem('admin-filter-' + key, JSON.stringify(data)); } catch (e) {}
  alert('常用筛选已保存，下次打开自动带上。');
}
function restoreFilter(key, ids) {
  try {
    var data = JSON.parse(localStorage.getItem('admin-filter-' + key) || 'null');
    if (!data) return;
    ids.forEach(function (id) {
      if (data[id] != null) document.getElementById(id).value = data[id];
    });
  } catch (e) {}
}
document.getElementById('saveCodesFilterBtn').addEventListener('click', function () {
  saveFilter('codes', ['fPlan', 'fStatus', 'fQ', 'fBatch']);
});
document.getElementById('saveOrdersFilterBtn').addEventListener('click', function () {
  saveFilter('orders', ['orderQ', 'orderFilter', 'orderPlan']);
});
restoreFilter('codes', ['fPlan', 'fStatus', 'fQ', 'fBatch']);
restoreFilter('orders', ['orderQ', 'orderFilter', 'orderPlan']);
// 外观三档
function applyTheme(v) {
  var dark = v === 'dark' || (v !== 'light' && window.matchMedia &&
    matchMedia('(prefers-color-scheme: dark)').matches);
  document.documentElement.setAttribute('data-theme', dark ? 'dark' : 'light');
  document.documentElement.style.colorScheme = dark ? 'dark' : 'light';
  var meta = document.getElementById('themeColor');
  if (meta) meta.setAttribute('content', dark ? '#000000' : '#F2F2F7');
  try { localStorage.setItem('admin-theme', v); } catch (e) {}
}
var savedTheme = 'system';
try { savedTheme = localStorage.getItem('admin-theme') || 'system'; } catch (e) {}
document.getElementById('themeSel').value = savedTheme;
applyTheme(savedTheme);
document.getElementById('themeSel').addEventListener('change', function () {
  applyTheme(this.value);
});
// 快捷键：/ 聚焦搜索，g+字母切页（输入框内不触发）
var gPending = false;
document.addEventListener('keydown', function (e) {
  var tag = (e.target.tagName || '').toLowerCase();
  if (tag === 'input' || tag === 'textarea' || tag === 'select' ||
      e.target.isContentEditable) return;
  if (e.key === '/') {
    e.preventDefault();
    document.getElementById('globalSearch').focus();
    return;
  }
  if (gPending) {
    gPending = false;
    var map = { d: 'dash', c: 'codes', o: 'orders', e: 'ent',
      v: 'devices', a: 'apps', l: 'audit', s: 'system' };
    var tab = map[e.key.toLowerCase()];
    if (tab) {
      var btn = document.querySelector('[data-tab="' + tab + '"]');
      if (btn) btn.click();
    }
    return;
  }
  if (e.key.toLowerCase() === 'g') {
    gPending = true;
    setTimeout(function () { gPending = false; }, 800);
  }
});
// 侧边栏分组折叠（记住展开状态）
(function () {
  var saved = {};
  try { saved = JSON.parse(localStorage.getItem('admin-nav-groups') || '{}'); }
  catch (e) {}
  document.querySelectorAll('.side-group-toggle').forEach(function (btn) {
    var key = btn.getAttribute('data-group');
    var items = document.querySelector('[data-group-items="' + key + '"]');
    function apply(closed) {
      btn.classList.toggle('closed', closed);
      btn.setAttribute('aria-expanded', closed ? 'false' : 'true');
      if (items) items.classList.toggle('closed', closed);
    }
    apply(saved[key] === 'closed');
    btn.addEventListener('click', function () {
      var closed = !btn.classList.contains('closed');
      apply(closed);
      saved[key] = closed ? 'closed' : 'open';
      try {
        localStorage.setItem('admin-nav-groups', JSON.stringify(saved));
      } catch (e) {}
    });
  });
})();
var themePage = document.getElementById('themeSelPage');
if (themePage) {
  themePage.value = savedTheme;
  themePage.addEventListener('change', function () {
    document.getElementById('themeSel').value = this.value;
    applyTheme(this.value);
  });
  document.getElementById('themeSel').addEventListener('change', function () {
    themePage.value = this.value;
  });
}
setBusy('tab-dash', true);
dashSkeleton(); codesSkeleton(); ordersSkeleton(); entSkeleton();
appsSkeleton(); auditSkeleton(); systemSkeleton();
loadMe();
loadApps().then(loadDash);
</script></body></html>`;
}

// ---------- 路由 ----------
// CORS 策略：App 是原生客户端，不需要 CORS，默认不开放跨域（无 CORS 头、
// OPTIONS 返回 405）。确需网页调用时设 env CORS_ALLOWED_ORIGIN 为单个域名
// （如 https://example.com），仅该 Origin 放行。

function applyCors(request, env, response) {
  const allowed = env.CORS_ALLOWED_ORIGIN;
  const origin = request.headers.get('origin');
  if (!allowed || !origin || origin !== allowed) return response;
  const headers = new Headers(response.headers);
  headers.set('access-control-allow-origin', allowed);
  headers.set('access-control-allow-methods', 'GET, POST, OPTIONS');
  headers.set('access-control-allow-headers', 'content-type, authorization');
  headers.set('vary', 'Origin');
  return new Response(response.body, { status: response.status, headers });
}

// Cron 定时对账入口（wrangler.toml [triggers] crons；与手动同步共用逻辑）
async function handleScheduled(env, deps = {}) {
  const nowMs = deps.now ? deps.now() : Date.now();
  const fetchFn = deps.fetch ?? ((...args) => fetch(...args));
  if (!env.DB || !env.CODE_PEPPER) return { ok: false, error: 'server_misconfigured' };
  const result = await syncAfdian(env, fetchFn, nowMs, { deps });
  if (await autoArchiveEnabled(env)) {
    const archived = await archiveExpiredCodes(env, nowMs, 90);
    if (archived) {
      await audit(env, 'archive_expired', null,
        `archived=${archived} older_than_days=90 auto=1`, null, nowMs);
    }
  }
  return result;
}

// deps: { now?: () => ms, fetch?: fetchFn, sleep?: fn }，测试注入
async function handleRequest(request, env, deps = {}) {
  const nowMs = deps.now ? deps.now() : Date.now();
  const fetchFn = deps.fetch ?? ((...args) => fetch(...args));
  const url = new URL(request.url);
  const path = url.pathname.replace(/\/+$/, '') || '/';
  const method = request.method.toUpperCase();

  try {
    if (method === 'OPTIONS') {
      const allowed = env.CORS_ALLOWED_ORIGIN;
      if (allowed && request.headers.get('origin') === allowed) {
        return applyCors(request, env, new Response(null, { status: 204 }));
      }
      return json({ ok: false, error: 'method_not_allowed' }, 405);
    }

    let response;
    if (path === '/health') {
      response = method === 'GET'
        ? json({ ok: true })
        : json({ ok: false, error: 'method_not_allowed' }, 405);
      return applyCors(request, env, response);
    }

    if (path === '/webhook/afdian') {
      if (method !== 'POST') return json({ ec: 405, em: 'method_not_allowed' }, 405);
      if (!env.DB || !env.CODE_PEPPER) {
        return json({ ec: 500, em: 'server_misconfigured' }, 500);
      }
      return await handleAfdianWebhook(request, env, nowMs, fetchFn, deps);
    }

    // 远程配置不依赖 DB/secret，单独放行
    if (path === '/api/v1/config') {
      if (method !== 'GET') return json({ ok: false, error: 'method_not_allowed' }, 405);
      return applyCors(request, env, await handleConfig(request, env, nowMs));
    }

    const isAdminPath = path === '/admin' || path.startsWith('/admin/');
    const isApiPath = path.startsWith('/api/');
    if (!isAdminPath && !isApiPath) {
      return json({ ok: false, error: 'not_found' }, 404);
    }
    if (!env.DB || !env.TOKEN_SECRET || !env.CODE_PEPPER) return serverMisconfigured();

    if (isAdminPath) {
      response = await routeAdmin(request, env, nowMs, path, method, fetchFn, deps);
      return applyCors(request, env, response);
    }

    if (method !== 'POST') return json({ ok: false, error: 'method_not_allowed' }, 405);
    // /api/* 与 /api/v1/* 同一处理函数，旧版保持兼容
    const apiPath = path.replace(/^\/api\/v1\//, '/api/');
    if (apiPath === '/api/activate') response = await handleActivate(request, env, nowMs);
    else if (apiPath === '/api/status') response = await handleStatus(request, env, nowMs);
    else if (apiPath === '/api/restore') response = await handleRestore(request, env, nowMs);
    else return json({ ok: false, error: 'not_found' }, 404);
    return applyCors(request, env, response);
  } catch (err) {
    // 错误不泄露内部细节给客户端；服务端日志只记错误类型
    console.error('unhandled error', String(err?.message ?? err));
    return json({ ok: false, error: 'internal_error' }, 500);
  }
}

async function routeAdmin(request, env, nowMs, path, method, fetchFn, deps) {
  if (path === '/admin/login' && method === 'POST') {
    return handleAdminLogin(request, env, nowMs);
  }
  const auth = await adminAuth(request, env, nowMs);
  const authKind = auth?.kind ?? null;

  if (path === '/admin' && method === 'GET') {
    // 未登录只给登录页；已登录给完整后台页（数据仍走鉴权接口）
    return html(authKind ? adminAppPage() : adminLoginPage());
  }
  if (!auth) return json({ ok: false, error: 'unauthorized' }, 401);
  // Cookie 鉴权的写操作要求自定义头，防 CSRF（SameSite=Strict 之外再加一层）；
  // Bearer 鉴权（脚本/curl）不受此限。
  if (authKind === 'cookie' && method !== 'GET' &&
      request.headers.get('x-admin-request') !== '1') {
    return json({ ok: false, error: 'csrf_check_failed' }, 403);
  }
  // 角色权限：viewer 只读（本人账号安全/退出除外）；
  // admin 日常运营，不可管用户、不可导出全量备份、不可改维护设置。
  const selfService = path === '/admin/logout' ||
    path.startsWith('/admin/account');
  if (auth.role === 'viewer' && method !== 'GET' && !selfService) {
    return json({ ok: false, error: 'forbidden', role: auth.role,
      detail: '只读账号不能执行写操作。' }, 403);
  }
  const ownerOnly = path.startsWith('/admin/users') ||
    path === '/admin/backup' ||
    (path === '/admin/maintenance' && method === 'POST');
  if (ownerOnly && auth.role !== 'owner') {
    return json({ ok: false, error: 'forbidden', role: auth.role,
      detail: '此操作仅 owner 可执行。' }, 403);
  }
  env = { ...env, __actor: auth.username }; // 审计带操作人

  if (path === '/admin/logout' && method === 'POST') {
    return handleAdminLogout(request, env, nowMs);
  }
  if (path === '/admin/api/me' && method === 'GET') {
    return json({ ok: true, auth: authKind, username: auth.username,
      role: auth.role, user_id: auth.userId,
      totp_enabled: !!auth.totpEnabled,
      migrated: await hasAdminUsersTable(env),
      server_time: iso(nowMs) });
  }
  if (path === '/admin/users' && method === 'GET') {
    return handleAdminUsersList(env);
  }
  if (path === '/admin/users' && method === 'POST') {
    return handleAdminUserCreate(request, env, nowMs);
  }
  if (path === '/admin/users/update' && method === 'POST') {
    return handleAdminUserUpdate(request, env, nowMs, auth);
  }
  if (path === '/admin/users/reset-password' && method === 'POST') {
    return handleAdminUserResetPassword(request, env, nowMs);
  }
  if (path === '/admin/users/reset-2fa' && method === 'POST') {
    return handleAdminUserReset2fa(request, env, nowMs);
  }
  if (path === '/admin/users/rename' && method === 'POST') {
    return handleAdminUserRename(request, env, nowMs);
  }
  if (path === '/admin/users/delete' && method === 'POST') {
    return handleAdminUserDelete(request, env, nowMs, auth);
  }
  if (path === '/admin/account' && method === 'GET') {
    return handleAdminAccount(request, env, nowMs, auth, 'get');
  }
  if (path === '/admin/account/username' && method === 'POST') {
    return handleAdminAccount(request, env, nowMs, auth, 'username');
  }
  if (path === '/admin/account/password' && method === 'POST') {
    return handleAdminAccount(request, env, nowMs, auth, 'password');
  }
  if (path === '/admin/account/totp/setup' && method === 'POST') {
    return handleAdminAccount(request, env, nowMs, auth, 'totp-setup');
  }
  if (path === '/admin/account/totp/enable' && method === 'POST') {
    return handleAdminAccount(request, env, nowMs, auth, 'totp-enable');
  }
  if (path === '/admin/account/totp/disable' && method === 'POST') {
    return handleAdminAccount(request, env, nowMs, auth, 'totp-disable');
  }
  if (path === '/admin/account/recovery/regenerate' && method === 'POST') {
    return handleAdminAccount(request, env, nowMs, auth, 'recovery-regenerate');
  }
  if (path === '/admin/codes/generate' && method === 'POST') {
    return handleAdminGenerate(request, env, nowMs, fetchFn, deps);
  }
  if (path === '/admin/codes/revoke' && method === 'POST') {
    return handleAdminRevoke(request, env, nowMs);
  }
  if (path === '/admin/codes/revoke-batch' && method === 'POST') {
    return handleAdminRevokeBatch(request, env, nowMs);
  }
  if (path === '/admin/codes/revoke-ids' && method === 'POST') {
    return handleAdminRevokeIds(request, env, nowMs);
  }
  if (path === '/admin/codes/delete' && method === 'POST') {
    return handleAdminDeleteCodes(request, env, nowMs);
  }
  if (path === '/admin/codes/extend' && method === 'POST') {
    return handleAdminExtend(request, env, nowMs);
  }
  if (path === '/admin/orders/refund' && method === 'POST') {
    return handleAdminOrderRefund(request, env, nowMs);
  }
  if (path === '/admin/system' && method === 'GET') {
    return handleAdminSystem(env, nowMs);
  }
  if (path === '/admin/backup' && method === 'GET') {
    return handleAdminBackup(request, env, nowMs);
  }
  if (path === '/admin/codes/unbind' && method === 'POST') {
    return handleAdminUnbind(request, env, nowMs);
  }
  if (path === '/admin/apps' && method === 'GET') {
    return handleAdminAppsList(env);
  }
  if (path === '/admin/apps' && method === 'POST') {
    return handleAdminAppSave(request, env, nowMs);
  }
  if (path === '/admin/codes/stats' && method === 'GET') {
    return handleAdminStats(request, env, nowMs);
  }
  if (path === '/admin/codes/export' && method === 'GET') {
    return handleAdminExport(request, env, nowMs);
  }
  if (path === '/admin/codes' && method === 'GET') {
    return handleAdminCodesList(request, env, nowMs);
  }
  if (path === '/admin/entitlements' && method === 'GET') {
    return handleAdminEntitlements(request, env, nowMs);
  }
  if (path === '/admin/orders' && method === 'GET') {
    return handleAdminOrders(request, env, nowMs);
  }
  if ((path === '/admin/sync' || path === '/admin/orders/reconcile') &&
      method === 'POST') {
    return handleAdminSync(request, env, nowMs, fetchFn, deps);
  }
  if (path === '/admin/afdian/restock' && method === 'POST') {
    return handleAdminRestock(request, env, nowMs, fetchFn, deps);
  }
  if (path === '/admin/sponsors' && method === 'GET') {
    return handleAdminSponsors(request, env, nowMs, fetchFn, deps);
  }
  if (path === '/admin/audit' && method === 'GET') {
    return handleAdminAudit(request, env);
  }
  if (path === '/admin/devices' && method === 'GET') {
    return handleAdminDevices(request, env, nowMs);
  }
  if (path === '/admin/devices/detail' && method === 'GET') {
    return handleAdminDeviceDetail(request, env, nowMs);
  }
  if (path === '/admin/expiry' && method === 'GET') {
    return handleAdminExpiry(request, env, nowMs);
  }
  if (path === '/admin/expiry/renewal-code' && method === 'POST') {
    return handleAdminRenewalCode(request, env, nowMs);
  }
  if (path === '/admin/reports/monthly' && method === 'GET') {
    return handleAdminMonthlyReport(request, env, nowMs);
  }
  if (path === '/admin/selftest' && method === 'POST') {
    return handleAdminSelftest(request, env, nowMs);
  }
  if (path === '/admin/undo' && method === 'POST') {
    return handleAdminUndo(request, env, nowMs);
  }
  if (path === '/admin/codes/import' && method === 'POST') {
    return handleAdminImportCodes(request, env, nowMs);
  }
  if (path === '/admin/login-history' && method === 'GET') {
    return handleAdminLoginHistory(request, env, nowMs, auth);
  }
  if (path === '/admin/sync-log' && method === 'GET') {
    return handleAdminSyncLog(request, env, nowMs);
  }
  if (path === '/admin/maintenance' &&
      (method === 'GET' || method === 'POST')) {
    return handleAdminMaintenance(request, env, nowMs);
  }
  return json({ ok: false, error: 'not_found' }, 404);
}

export default {
  fetch(request, env, ctx) {
    return handleRequest(request, env);
  },
  scheduled(event, env, ctx) {
    ctx.waitUntil(handleScheduled(env));
  },
};
