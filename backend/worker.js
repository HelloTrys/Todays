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

// 爱发电 plan_id -> 内部 plan（env 映射 + 通用 AFDIAN_PLAN_MAP JSON）
function planForAfdianPlanId(env, afdianPlanId) {
  if (!afdianPlanId) return null;
  for (const [plan, info] of Object.entries(PLANS)) {
    if (info.afdianPlanEnv && env[info.afdianPlanEnv] &&
        env[info.afdianPlanEnv] === afdianPlanId) return plan;
  }
  try {
    const map = JSON.parse(env.AFDIAN_PLAN_MAP || '{}');
    if (map && typeof map === 'object' && map[afdianPlanId] in PLANS) {
      return map[afdianPlanId];
    }
  } catch { /* 映射配置写错时忽略，不影响核心路径 */ }
  return null;
}

function afdianPlanIdForPlan(env, plan) {
  const info = PLANS[plan];
  if (info?.afdianPlanEnv && env[info.afdianPlanEnv]) return env[info.afdianPlanEnv];
  try {
    const map = JSON.parse(env.AFDIAN_PLAN_MAP || '{}');
    for (const [id, p] of Object.entries(map || {})) if (p === plan) return id;
  } catch { /* ignore */ }
  return null;
}

// ---------- 激活码 ----------

function generateCode(plan) {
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
  return `TODAYS-${info.prefix}-${s.slice(0, 4)}-${s.slice(4, 8)}-${s.slice(8, 12)}`;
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
  const re = new RegExp(`^TODAYS([${prefixes}])([${CODE_ALPHABET}]{12})$`);
  const m = cleaned.match(re);
  if (!m) return null;
  return `TODAYS${m[1]}${m[2]}`;
}

// 规范化形态 -> 带连字符展示形态
function formatCode(normalizedCode) {
  if (!normalizedCode || normalizedCode.length !== 19) return normalizedCode;
  const body = normalizedCode.slice(7);
  return `TODAYS-${normalizedCode[6]}-${body.slice(0, 4)}-${body.slice(4, 8)}-${body.slice(8, 12)}`;
}

// 从任意文本（爱发电随机回复内容）提取第一个激活码
function extractCode(text) {
  if (typeof text !== 'string') return null;
  const m = text.toUpperCase().match(
    /TODAYS-?[MYQFGPT]-?[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{4}-?[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{4}-?[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{4}/);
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

async function insertCode(db, row) {
  await dbRun(db,
    `INSERT INTO codes (id, code_hash, plan, duration_days, status, device_id,
       activated_at, expires_at, created_at, order_no, batch_id, channel,
       account_id, expires_unused_at, code_last4)
     VALUES (?, ?, ?, ?, 'unused', NULL, NULL, NULL, ?, ?, ?, ?, ?, ?, ?)`,
    row.id, row.codeHash, row.plan, row.durationDays, row.createdAt,
    row.orderNo ?? null, row.batchId ?? null, row.channel ?? null,
    row.accountId ?? null, row.expiresUnusedAt ?? null, row.codeLast4 ?? null);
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

async function deviceLatestEntitlement(db, deviceId) {
  return dbFirst(db,
    `SELECT * FROM codes WHERE device_id = ? AND status = 'used'
       AND expires_at IS NOT NULL ORDER BY expires_at DESC LIMIT 1`, deviceId);
}

// 管理员审计：只记动作/目标/简要详情，绝不记码原文与 secret；
// 审计失败不阻断主流程（但打日志）。
async function audit(env, action, target, detail, ip, nowMs) {
  try {
    await dbRun(env.DB,
      'INSERT INTO audit_log (action, target, detail, ip, created_at) VALUES (?, ?, ?, ?, ?)',
      action, target ?? null, detail ?? null, ip ?? null, iso(nowMs));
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

async function clearDeviceFailures(db, deviceId) {
  await dbRun(db, 'DELETE FROM attempts WHERE key = ?', `dev:${deviceId}`);
}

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

async function activateCodeRow(db, env, row, deviceId, nowMs, allowTransfer) {
  if (!row) return { status: 404, body: { ok: false, error: 'code_not_found' } };
  if (row.status === 'revoked') {
    return { status: 410, body: { ok: false, error: 'code_revoked' } };
  }
  const success = async (plan, expiresAt) => ({
    status: 200,
    body: {
      ok: true,
      token: await issueEntitlementToken(env, row, deviceId, plan, expiresAt, nowMs),
      plan, expires_at: expiresAt, server_time: iso(nowMs),
    },
  });

  if (row.status === 'used') {
    if (row.device_id === deviceId) {
      const latest = await deviceLatestEntitlement(db, deviceId);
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
  const latest = await deviceLatestEntitlement(db, deviceId);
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
    return activateCodeRow(db, env, fresh, deviceId, nowMs, allowTransfer);
  }
  return success(row.plan, expiresAt);
}

async function handleActivateLike(request, env, nowMs, resolveRow, deviceId, allowTransfer) {
  const ip = clientIp(request);
  if (await isRateLimited(env.DB, deviceId, ip, nowMs)) {
    return json({ ok: false, error: 'rate_limited' }, 429);
  }
  const resolved = await resolveRow();
  if (resolved.errorResult) {
    await recordFailure(env.DB, deviceId, ip, nowMs);
    return json(resolved.errorResult.body, resolved.errorResult.status);
  }
  const result = await activateCodeRow(env.DB, env, resolved.row, deviceId, nowMs, allowTransfer);
  if (result.body.ok) await clearDeviceFailures(env.DB, deviceId);
  else await recordFailure(env.DB, deviceId, ip, nowMs);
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
  return handleActivateLike(request, env, nowMs,
    () => resolveByCode(env, body.code), body.device_id, false);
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
  if (hasCode) {
    return handleActivateLike(request, env, nowMs,
      () => resolveByCode(env, body.code), body.device_id, true);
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
  }, body.device_id, true);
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
  const row = await getCodeById(env.DB, payload.code_id);
  if (!row) return json({ ok: false, error: 'invalid_token' }, 401);
  const base = { ok: true, plan: row.plan, server_time: iso(nowMs) };
  if (row.status === 'revoked') {
    return json({ ...base, status: 'revoked',
      expires_at: row.expires_at ?? payload.expires_at });
  }
  if (row.device_id !== body.device_id) {
    return json({ ...base, status: 'transferred',
      expires_at: row.expires_at ?? payload.expires_at });
  }
  const latest = await deviceLatestEntitlement(env.DB, body.device_id);
  const expiresAt = latest?.expires_at ?? row.expires_at ?? payload.expires_at;
  return json({
    ...base, plan: latest?.plan ?? row.plan, expires_at: expiresAt,
    status: Date.parse(expiresAt) > nowMs ? 'active' : 'expired',
  });
}

// 远程配置（无 secret）：App 拉价格展示/爱发电链接/维护公告/最低版本
function handleConfig(env, nowMs) {
  return json({
    ok: true,
    api_version: 'v1',
    server_time: iso(nowMs),
    plans: Object.entries(PLANS)
      .filter(([, info]) => info.purchasable)
      .map(([plan, info]) => ({
        plan, label: info.label,
        duration_days: planDurationDays(env, plan),
        price_cny: info.priceCny, price_display: info.priceDisplay,
      })),
    afdian_url: env.AFDIAN_PAGE_URL || 'https://afdian.com/a/Cr4sh',
    monthly_price: PLANS.monthly.priceCny,
    yearly_price: PLANS.yearly.priceCny,
    announcement: env.MAINTENANCE_NOTICE || '',
    maintenance_notice: env.MAINTENANCE_NOTICE || '',
    min_version: env.MIN_APP_VERSION || '',
    min_app_version: env.MIN_APP_VERSION || '',
  });
}

// ---------- 订单入库 / 同步 / 关联 ----------

// 订单 upsert（webhook 与同步共用）：out_trade_no 去重，保留首次入库时间，
// 后到信息补齐 buyer_name/plan_title/month/order_time 等字段。
async function upsertOrder(db, order, rawJson, source, nowMs) {
  const orderTime = orderTimeFromTradeNo(order.out_trade_no) ?? iso(nowMs);
  const changes = await dbRun(db,
    `INSERT INTO orders (out_trade_no, plan_id, total_amount, user_id,
       custom_order_id, raw_json, created_at, buyer_name, plan_title, month,
       order_time, source, updated_at)
     VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
     ON CONFLICT(out_trade_no) DO UPDATE SET
       plan_id = COALESCE(excluded.plan_id, orders.plan_id),
       total_amount = COALESCE(excluded.total_amount, orders.total_amount),
       user_id = COALESCE(excluded.user_id, orders.user_id),
       custom_order_id = COALESCE(excluded.custom_order_id, orders.custom_order_id),
       buyer_name = COALESCE(excluded.buyer_name, orders.buyer_name),
       plan_title = COALESCE(excluded.plan_title, orders.plan_title),
       month = COALESCE(excluded.month, orders.month),
       order_time = COALESCE(orders.order_time, excluded.order_time),
       updated_at = excluded.updated_at`,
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
    orderTime, source, iso(nowMs));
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
      await dbRun(env.DB,
        `UPDATE orders SET matched_code_id = COALESCE(matched_code_id, ?),
           reply_last4 = COALESCE(?, reply_last4), reply_checked_at = ?
         WHERE out_trade_no = ?`,
        matchedId, code ? codeLast4(code) : null, iso(nowMs), tradeNo);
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
        await upsertOrder(env.DB, order, JSON.stringify(order), 'sync', nowMs);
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
async function restockCodes(env, fetchFn, nowMs, plan, codes, mode, deps) {
  if (!afdianConfigured(env)) return { ok: false, error: 'afdian_not_configured' };
  const afdianPlanId = afdianPlanIdForPlan(env, plan);
  if (!afdianPlanId) return { ok: false, error: 'afdian_plan_not_configured' };
  const rows = [];
  for (const raw of codes) {
    const normalized = normalizeCode(raw);
    if (!normalized || PREFIX_TO_PLAN[normalized[6]] !== plan) {
      return { ok: false, error: 'invalid_request', detail: 'code plan mismatch' };
    }
    const row = await findCodeByPlaintext(env, normalized);
    if (!row) return { ok: false, error: 'code_not_found' };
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
  return { ok: true, restocked: rows.length, plan, mode };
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

  const existed = await dbFirst(env.DB,
    'SELECT out_trade_no FROM orders WHERE out_trade_no = ?', order.out_trade_no);
  await upsertOrder(env.DB, order, rawText, 'webhook', nowMs);

  // 模式 B 自动发码（与模式 A 预生成码自动回复互斥，见 README）
  if (!existed && env.AFDIAN_AUTO_ISSUE === 'true') {
    const plan = planForAfdianPlanId(env, order.plan_id);
    if (plan && !(await getCodeByOrderNo(env.DB, order.out_trade_no))) {
      const month = plan === 'monthly'
        ? Math.min(36, Math.max(1, Number(order.month) || 1)) : 1;
      const code = generateCode(plan);
      const id = crypto.randomUUID();
      await insertCode(env.DB, {
        id, codeHash: await hashCode(normalizeCode(code), env.CODE_PEPPER), plan,
        durationDays: planDurationDays(env, plan) * month,
        createdAt: iso(nowMs), orderNo: order.out_trade_no,
        batchId: 'afdian-auto', channel: 'afdian', codeLast4: codeLast4(code),
      });
      await dbRun(env.DB,
        'UPDATE orders SET matched_code_id = ? WHERE out_trade_no = ?',
        id, order.out_trade_no);
    }
  }
  return json({ ec: 200, em: '' });
}

// ---------- 管理员鉴权（Bearer ADMIN_SECRET 或签名会话 Cookie） ----------

function adminSessionSecret(env) {
  return env.ADMIN_SESSION_SECRET || env.TOKEN_SECRET;
}

async function makeAdminSession(env, nowMs) {
  return signToken(adminSessionSecret(env), {
    typ: 'admin_session', iat: iso(nowMs), exp: nowMs + ADMIN_SESSION_MS,
  });
}

async function verifyAdminSession(env, token, nowMs) {
  const decoded = decodeTokenPayload(token);
  if (!decoded) return false;
  const { payload, body, sig } = decoded;
  if (payload.typ !== 'admin_session' || typeof payload.exp !== 'number' ||
      payload.exp <= nowMs) return false;
  const expected = await hmacSign(adminSessionSecret(env), body);
  return timingSafeEqual(expected, sig);
}

function cookieValue(request, name) {
  const header = request.headers.get('cookie') ?? '';
  for (const part of header.split(';')) {
    const [k, ...rest] = part.trim().split('=');
    if (k === name) return rest.join('=');
  }
  return null;
}

// 返回 'bearer' | 'cookie' | null
async function adminAuthKind(request, env, nowMs) {
  const auth = request.headers.get('authorization') ?? '';
  const m = auth.match(/^Bearer\s+(.+)$/);
  if (m && env.ADMIN_SECRET && timingSafeEqual(m[1], env.ADMIN_SECRET)) return 'bearer';
  const cookie = cookieValue(request, ADMIN_COOKIE);
  if (cookie && (await verifyAdminSession(env, cookie, nowMs))) return 'cookie';
  return null;
}

async function handleAdminLogin(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || typeof body.secret !== 'string' || body.secret.length > 512) {
    return invalidRequest();
  }
  const ip = clientIp(request);
  if (await isRateLimited(env.DB, 'admin-login', ip, nowMs)) {
    await audit(env, 'login_rate_limited', null, null, ip, nowMs);
    return json({ ok: false, error: 'rate_limited' }, 429);
  }
  if (!env.ADMIN_SECRET || !timingSafeEqual(body.secret, env.ADMIN_SECRET)) {
    await recordFailure(env.DB, 'admin-login', ip, nowMs);
    await audit(env, 'login_failed', null, null, ip, nowMs);
    return json({ ok: false, error: 'unauthorized' }, 401);
  }
  await clearDeviceFailures(env.DB, 'admin-login');
  await audit(env, 'login_success', null, null, ip, nowMs);
  const token = await makeAdminSession(env, nowMs);
  const secure = new URL(request.url).protocol === 'https:' ? '; Secure' : '';
  return json({ ok: true, expires_at: iso(nowMs + ADMIN_SESSION_MS) }, 200, {
    'set-cookie': `${ADMIN_COOKIE}=${token}; Path=/admin; HttpOnly; SameSite=Strict; Max-Age=${ADMIN_SESSION_MS / 1000}${secure}`,
  });
}

async function handleAdminLogout(request, env, nowMs) {
  await audit(env, 'logout', null, null, clientIp(request), nowMs);
  const secure = new URL(request.url).protocol === 'https:' ? '; Secure' : '';
  return json({ ok: true }, 200, {
    'set-cookie': `${ADMIN_COOKIE}=; Path=/admin; HttpOnly; SameSite=Strict; Max-Age=0${secure}`,
  });
}

// ---------- 管理员：激活码 ----------

async function generateCodesBatch(env, nowMs, opts) {
  const batchId = opts.batchId ||
    `b${iso(nowMs).slice(0, 10).replace(/-/g, '')}-${crypto.randomUUID().slice(0, 8)}`;
  const codes = [];
  for (let i = 0; i < opts.count; i++) {
    let inserted = false;
    for (let attempt = 0; attempt < 5 && !inserted; attempt++) {
      const code = generateCode(opts.plan);
      try {
        await insertCode(env.DB, {
          id: crypto.randomUUID(),
          codeHash: await hashCode(normalizeCode(code), env.CODE_PEPPER),
          plan: opts.plan,
          durationDays: opts.durationDays ?? planDurationDays(env, opts.plan),
          createdAt: iso(nowMs), batchId,
          channel: opts.channel ?? null,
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
  const result = await generateCodesBatch(env, nowMs, {
    plan: body.plan, count: body.count, batchId: body.batch_id,
    channel: body.channel ?? 'manual', expiresUnusedAt, durationDays,
  });
  if (!result) return json({ ok: false, error: 'generate_failed' }, 500);
  await audit(env, 'generate', result.batchId,
    `plan=${body.plan} count=${body.count} channel=${body.channel ?? 'manual'}`,
    clientIp(request), nowMs);
  const response = {
    ok: true, codes: result.codes, batch_id: result.batchId,
    plan: body.plan, channel: body.channel ?? 'manual',
  };
  // 可选一键补货到爱发电自动随机回复（append 默认；overwrite 需显式传）
  if (body.restock === true) {
    if (env.AFDIAN_AUTO_ISSUE === 'true' && body.confirm_override !== true) {
      response.restock = { ok: false, error: 'auto_issue_conflict' };
    } else {
      const mode = body.restock_mode === 'overwrite' ? 'overwrite' : 'append';
      response.restock = await restockCodes(
        env, fetchFn, nowMs, body.plan, result.codes, mode, deps);
      if (response.restock.ok) {
        await audit(env, 'restock', result.batchId,
          `plan=${body.plan} count=${result.codes.length} mode=${mode}`,
          clientIp(request), nowMs);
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
    clientIp(request), nowMs);
  return json({ ok: true, revoked: true, id: row.id });
}

async function handleAdminRevokeBatch(request, env, nowMs) {
  const body = await readJsonBody(request);
  if (!body || !isValidShortText(body.batch_id ?? '', 64)) return invalidRequest();
  const reason = isValidShortText(body.reason ?? '', 200) ? body.reason : null;
  const changes = await dbRun(env.DB,
    `UPDATE codes SET status = 'revoked', revoked_at = ?, revoked_reason = ?
     WHERE batch_id = ? AND status != 'revoked'`,
    iso(nowMs), reason, body.batch_id);
  await audit(env, 'revoke_batch', body.batch_id, `revoked=${changes}`,
    clientIp(request), nowMs);
  return json({ ok: true, batch_id: body.batch_id, revoked: changes });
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
    id: row.id, hash_prefix: row.code_hash.slice(0, 8),
    code_last4: row.code_last4, plan: row.plan, status: row.status,
    display_status: displayStatus, duration_days: row.duration_days,
    device_id: row.device_id, batch_id: row.batch_id, channel: row.channel,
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
    // q 匹配后四位 / 设备 / 订单号 / 批次
    where.push('(code_last4 = ? OR device_id LIKE ? OR order_no LIKE ? OR batch_id LIKE ?)');
    params.push(q.toUpperCase().slice(-4), `%${q}%`, `%${q}%`, `%${q}%`);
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
  const type = url.searchParams.get('type') === 'last4' ? 'last4' : 'device';
  const q = (url.searchParams.get('q') ?? '').trim();
  if (!q || q.length > 128) return invalidRequest();
  let rows;
  if (type === 'last4') {
    rows = await dbAll(env.DB,
      'SELECT * FROM codes WHERE code_last4 = ? ORDER BY created_at DESC LIMIT 100',
      q.toUpperCase().slice(-4));
  } else {
    rows = await dbAll(env.DB,
      'SELECT * FROM codes WHERE device_id = ? ORDER BY expires_at DESC LIMIT 100', q);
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
  const rows = await dbAll(env.DB,
    `SELECT id, code_hash, code_last4, plan, status, batch_id, channel, device_id,
       created_at, activated_at, expires_at, order_no, transfer_count, restocked_at
     FROM codes ORDER BY created_at DESC LIMIT ?`, limit);
  const header = ['id', 'hash_prefix', 'code_last4', 'plan', 'status', 'batch_id',
    'channel', 'device_id', 'created_at', 'activated_at', 'expires_at',
    'order_no', 'transfer_count', 'restocked_at'];
  const lines = [header.join(',')];
  for (const r of rows) {
    lines.push([r.id, r.code_hash.slice(0, 8), r.code_last4, r.plan, r.status,
      r.batch_id, r.channel, r.device_id, r.created_at, r.activated_at,
      r.expires_at, r.order_no, r.transfer_count, r.restocked_at]
      .map(csvEscape).join(','));
  }
  await audit(env, 'export', null, `rows=${rows.length}`, clientIp(request), nowMs);
  return new Response(lines.join('\n'), {
    headers: {
      'content-type': 'text/csv; charset=utf-8',
      'content-disposition': 'attachment; filename="todays-codes.csv"',
    },
  });
}

// ---------- 管理员：统计 / 收入 / 订单 / 同步 / 补货 / 审计 ----------

async function handleAdminStats(env, nowMs) {
  const threshold = Math.max(0, envInt(env, 'LOW_STOCK_THRESHOLD', 20));
  const feeRate = Math.min(0.5, Math.max(0,
    Number(env.AFDIAN_FEE_RATE) || 0.06));
  const nowIso = iso(nowMs);

  const codeRows = await dbAll(env.DB,
    'SELECT plan, status, COUNT(*) AS n FROM codes GROUP BY plan, status');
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
     FROM codes GROUP BY batch_id, plan, status ORDER BY batch_id DESC LIMIT 200`);
  const channelRows = await dbAll(env.DB,
    `SELECT COALESCE(channel, '(未标记)') AS channel, status, COUNT(*) AS n
     FROM codes GROUP BY channel, status`);

  const activeRow = await dbFirst(env.DB,
    `SELECT COUNT(*) AS n FROM codes WHERE status = 'used' AND device_id IS NOT NULL
       AND expires_at > ?`, nowIso);
  const expiredRow = await dbFirst(env.DB,
    `SELECT COUNT(*) AS n FROM codes WHERE status = 'used'
       AND expires_at IS NOT NULL AND expires_at <= ?`, nowIso);
  // 激活率分母口径：已发到买家手里的码 = 已关联订单的码 + 已激活的码（去重）
  const issuedRow = await dbFirst(env.DB,
    `SELECT COUNT(*) AS n FROM codes
     WHERE order_no IS NOT NULL OR status = 'used'`);
  const issued = issuedRow?.n ?? 0;
  const activationRate = issued > 0 ? byStatus.used / issued : null;

  // 库存：爱发电侧待发估算 = 已补货(append)但未关联订单的未用码；
  // 本地未上架 = 未补货的未用码。同步滞后时待发估算会偏高，仅作参考。
  const inventoryRows = await dbAll(env.DB,
    `SELECT plan,
       SUM(CASE WHEN restocked_at IS NOT NULL AND order_no IS NULL THEN 1 ELSE 0 END) AS afdian_pending,
       SUM(CASE WHEN restocked_at IS NULL THEN 1 ELSE 0 END) AS local_unlisted
     FROM codes WHERE status = 'unused' GROUP BY plan`);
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
    `SELECT activated_at FROM codes WHERE activated_at IS NOT NULL
       AND activated_at >= ?`, iso(nowMs - 31 * DAY_MS));
  for (const r of activationRows) {
    const day = trendByDate.get(shanghaiDateKey(Date.parse(r.activated_at)));
    if (day) day.activations++;
  }

  // 收入：按订单 total_amount 毛额汇总；月/年拆分按内部 plan 映射，
  // 不按金额猜（未知方案单独归 unknown）。到手/可提现为按手续费率的估算。
  const orderRows = await dbAll(env.DB,
    'SELECT plan_id, total_amount, order_time, created_at FROM orders');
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

  const syncRow = await dbFirst(env.DB, 'SELECT * FROM sync_state WHERE id = 1');
  const recentOrders = await queryOrders(env, nowMs, { limit: 5 });

  return json({
    ok: true, server_time: nowIso,
    total, by_status: byStatus, by_plan: byPlan,
    by_batch: batchRows, by_channel: channelRows,
    overview: {
      activated: byStatus.used, unactivated: byStatus.unused,
      expired: expiredRow?.n ?? 0, revoked: byStatus.revoked,
      active_entitlements: activeRow?.n ?? 0,
      issued, activation_rate: activationRate,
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
  });
}

// 订单列表（带关联码状态）；filter: all|unmatched|unactivated|activated
async function queryOrders(env, nowMs, { q = '', filter = 'all', limit = 100, offset = 0 }) {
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
  const rows = await dbAll(env.DB,
    `SELECT o.out_trade_no, o.plan_id, o.total_amount, o.user_id,
       o.custom_order_id, o.created_at, o.buyer_name, o.plan_title, o.month,
       o.order_time, o.matched_code_id, o.reply_last4, o.source,
       c.id AS code_id, c.plan AS code_plan, c.status AS code_status,
       c.code_last4, c.device_id, c.expires_at, c.activated_at
     FROM orders o
     LEFT JOIN codes c ON c.id = COALESCE(o.matched_code_id,
       (SELECT id FROM codes WHERE order_no = o.out_trade_no
        ORDER BY created_at ASC LIMIT 1))
     ${where.length ? `WHERE ${where.join(' AND ')}` : ''}
     ORDER BY COALESCE(o.order_time, o.created_at) DESC LIMIT ? OFFSET ?`,
    ...params, limit, offset);
  return rows.map((r) => ({
    out_trade_no: r.out_trade_no, plan_id: r.plan_id,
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
    activated_at: r.activated_at,
  }));
}

async function handleAdminOrders(request, env, nowMs) {
  const url = new URL(request.url);
  const orders = await queryOrders(env, nowMs, {
    q: (url.searchParams.get('q') ?? '').slice(0, 128),
    filter: url.searchParams.get('filter') ?? 'all',
    limit: parseLimit(url), offset: parseOffset(url),
  });
  return json({ ok: true, orders });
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
  const mode = body.mode === 'overwrite' ? 'overwrite' : 'append';
  const result = await restockCodes(env, fetchFn, nowMs, body.plan, body.codes, mode, deps);
  if (result.ok) {
    await audit(env, 'restock', null,
      `plan=${body.plan} count=${result.restocked} mode=${mode}`,
      clientIp(request), nowMs);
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
  const rows = await dbAll(env.DB,
    'SELECT id, action, target, detail, ip, created_at FROM audit_log ORDER BY id DESC LIMIT ? OFFSET ?',
    parseLimit(url), parseOffset(url));
  return json({ ok: true, audit: rows });
}

// ---------- 管理员网页（/admin，自包含 HTML/CSS/JS，无外部 CDN） ----------

const ADMIN_CSS = `
:root{color-scheme:light dark;--bg:#F2F2F7;--surface:#FFFFFF;--text:#1C1C1E;--muted:#8E8E93;--primary:#007AFF;--border:rgba(0,0,0,.06);--divider:rgba(0,0,0,.08);--input-bg:#F2F2F7;--input-border:rgba(0,0,0,.08);--outline-border:rgba(0,0,0,.12);--glass:rgba(255,255,255,.92);--glass-border:rgba(0,0,0,.06);--shadow:0 4px 12px rgba(0,0,0,.05);--green:#34C759;--orange:#FF9500;--red:#FF3B30;--seg-bg:rgba(120,120,128,.12);--chip:#EFEFF4}
@media (prefers-color-scheme:dark){:root{--bg:#000000;--surface:#1C1C1E;--text:#F2F2F7;--border:rgba(255,255,255,.10);--divider:rgba(255,255,255,.12);--input-bg:#2C2C2E;--input-border:rgba(255,255,255,.12);--outline-border:rgba(255,255,255,.16);--glass:rgba(36,36,38,.92);--glass-border:rgba(255,255,255,.10);--shadow:0 4px 12px rgba(0,0,0,.30);--seg-bg:rgba(120,120,128,.24);--chip:#2C2C2E}}
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
html{-webkit-text-size-adjust:100%}
body{margin:0;font-family:-apple-system,BlinkMacSystemFont,"PingFang SC","Microsoft YaHei",sans-serif;background:var(--bg);color:var(--text);font-size:16px;line-height:1.6}
header{position:sticky;top:0;z-index:20;background:var(--glass);-webkit-backdrop-filter:blur(18px) saturate(1.6);backdrop-filter:blur(18px) saturate(1.6);border-bottom:1px solid var(--glass-border)}
.header-inner{max-width:880px;margin:0 auto;padding:10px 20px;display:flex;justify-content:space-between;align-items:center;gap:12px}
.brand{display:flex;align-items:center;gap:10px;font-size:17px;font-weight:600}
.brand-mark{width:36px;height:36px;border-radius:11px;background:rgba(0,122,255,.12);color:var(--primary);display:flex;align-items:center;justify-content:center;flex:none}
.brand-mark svg{width:20px;height:20px}
main{max-width:880px;margin:0 auto;padding:24px 20px 48px}
.page-head{margin:4px 0 18px}
.page-title{font-size:28px;font-weight:700;line-height:1.25;margin:0}
.page-sub{color:var(--muted);font-size:13px;line-height:1.55;margin:4px 0 0}
.group-title{font-size:13px;font-weight:600;color:var(--muted);letter-spacing:.02em;margin:26px 4px 8px}
.group-title:first-child{margin-top:0}
.card{background:var(--surface);border:1px solid var(--border);border-radius:18px;padding:16px;margin-bottom:16px;box-shadow:var(--shadow)}
.card.flush{padding:6px 16px}
.card h2{font-size:20px;font-weight:600;line-height:1.35;margin:0 0 4px}
.card .card-sub{color:var(--muted);font-size:13px;line-height:1.55;margin:0 0 14px}
.grid{display:grid;grid-template-columns:repeat(2,1fr);gap:12px}
@media (min-width:760px){.grid{grid-template-columns:repeat(4,1fr)}}
.stat{border-radius:18px;padding:16px;min-width:0;background:var(--input-bg)}
.stat .dot{width:10px;height:10px;border-radius:50%;margin-bottom:10px}
.stat .n{font-size:24px;font-weight:700;line-height:1.3;word-break:break-all}
.stat .t{color:var(--muted);font-size:13px;margin-top:2px;line-height:1.45}
.stat.hero{grid-column:span 2;background:rgba(0,122,255,.10)}
.stat.hero .n{font-size:34px}
@media (prefers-color-scheme:dark){.stat.hero{background:rgba(0,122,255,.18)}}
.warn,.bad,.okbox{border-radius:18px;padding:14px 16px;margin-bottom:12px;font-size:15px;line-height:1.6;border:1px solid}
.warn{background:rgba(255,149,0,.12);border-color:rgba(255,149,0,.30)}
.bad{background:rgba(255,59,48,.10);border-color:rgba(255,59,48,.30)}
.okbox{background:rgba(52,199,89,.12);border-color:rgba(52,199,89,.30)}
button{appearance:none;background:var(--primary);color:#fff;border:1px solid transparent;border-radius:16px;min-height:48px;padding:0 20px;font-size:15px;font-weight:600;font-family:inherit;cursor:pointer;display:inline-flex;align-items:center;justify-content:center;gap:6px;transition:opacity .15s,transform .1s}
button:active{opacity:.75;transform:scale(.98)}
button:disabled{opacity:.45;cursor:default;transform:none}
button.ghost{background:var(--surface);color:var(--primary);border-color:var(--outline-border)}
button.danger{background:var(--surface);color:var(--red);border-color:var(--outline-border)}
button.small{min-height:36px;border-radius:12px;padding:0 14px;font-size:14px;min-width:64px}
input,select,textarea{width:100%;min-height:52px;padding:14px 16px;border:1px solid var(--input-border);border-radius:16px;font-size:16px;font-family:inherit;background:var(--input-bg);color:var(--text);outline:none;transition:border-color .15s}
input:focus,select:focus,textarea:focus{border-color:var(--primary);border-width:1.5px;padding:13.5px 15.5px}
input::placeholder,textarea::placeholder{color:var(--muted)}
input[type=checkbox]{width:22px;height:22px;min-height:0;accent-color:var(--primary);flex:none;margin:0;padding:0}
label{display:block;font-size:13px;color:var(--muted);line-height:1.5;margin:0 0 6px 2px}
.field{margin-bottom:14px}
.fields{display:grid;grid-template-columns:1fr;gap:0 14px}
@media (min-width:640px){.fields{grid-template-columns:1fr 1fr}}
.check-row{display:flex;align-items:center;gap:12px;min-height:64px;padding:10px 0;cursor:pointer}
.check-row .cr-text{flex:1;min-width:0}
.check-row .cr-title{font-size:16px;font-weight:500;line-height:1.4}
.check-row .cr-sub{font-size:13px;color:var(--muted);line-height:1.5}
nav.tabs{display:flex;gap:2px;background:var(--seg-bg);border-radius:14px;padding:3px;margin:0 0 20px;overflow-x:auto;scrollbar-width:none}
nav.tabs::-webkit-scrollbar{display:none}
nav.tabs button{flex:1 0 auto;min-height:40px;border-radius:11px;background:transparent;color:var(--text);font-size:15px;font-weight:500;padding:0 14px;border:0}
nav.tabs button.on{background:var(--surface);color:var(--primary);font-weight:600;box-shadow:var(--shadow)}
.srow{display:flex;align-items:center;gap:12px;min-height:64px;padding:10px 0;border-bottom:1px solid var(--divider)}
.srow:last-child{border-bottom:0}
.icon-box{width:44px;height:44px;border-radius:14px;display:flex;align-items:center;justify-content:center;font-size:17px;font-weight:600;flex:none}
.srow .sr-main{flex:1;min-width:0}
.srow .sr-title{font-size:16px;font-weight:500;line-height:1.4;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.srow .sr-sub{font-size:13px;color:var(--muted);line-height:1.5;word-break:break-all}
.srow .sr-value{font-size:15px;color:var(--muted);text-align:right;flex:none}
.srow .sr-value b{color:var(--text);font-size:17px;font-weight:600}
.item{padding:14px 0;border-bottom:1px solid var(--divider)}
.item:last-child{border-bottom:0}
.item-top{display:flex;align-items:center;gap:10px}
.item-title{flex:1;min-width:0;font-size:16px;font-weight:500;line-height:1.45;word-break:break-all}
.item-sub{font-size:13px;color:var(--muted);line-height:1.6;margin-top:3px;word-break:break-all}
.item-actions{display:flex;gap:10px;margin-top:10px;flex-wrap:wrap}
.tag{display:inline-block;padding:3px 10px;border-radius:20px;font-size:12px;font-weight:600;line-height:1.5;background:rgba(0,122,255,.14);color:var(--primary);white-space:nowrap;flex:none}
.tag.green{background:rgba(52,199,89,.16);color:#248A3D}
.tag.red{background:rgba(255,59,48,.14);color:#D70015}
.tag.orange{background:rgba(255,149,0,.16);color:#C93400}
.tag.gray{background:rgba(142,142,147,.16);color:var(--muted)}
@media (prefers-color-scheme:dark){.tag.green{color:#30D158}.tag.red{color:#FF453A}.tag.orange{color:#FF9F0A}}
.empty{text-align:center;padding:28px 16px;color:var(--muted)}
.empty .empty-icon{width:56px;height:56px;border-radius:18px;background:var(--input-bg);margin:0 auto 12px;display:flex;align-items:center;justify-content:center;font-size:24px}
.empty p{margin:0;font-size:14px;line-height:1.6}
.legend{display:flex;gap:18px;font-size:13px;color:var(--muted);margin:2px 0 6px}
.legend .dot{display:inline-block;width:9px;height:9px;border-radius:50%;margin-right:6px}
.bars{display:flex;align-items:flex-end;gap:3px;height:84px;margin-top:10px}
.bars .bar{flex:1;background:var(--primary);border-radius:4px 4px 2px 2px;min-height:3px;opacity:.85}
.bars .bar.rev{background:var(--green)}
.muted{color:var(--muted);font-size:13px;line-height:1.6}
.row{display:flex;gap:12px;flex-wrap:wrap;align-items:center}
.row>*{flex:1;min-width:140px}
.row button{flex:1 1 auto}
textarea.codes{font-family:ui-monospace,SFMono-Regular,Menlo,monospace;font-size:14px;height:180px;line-height:1.7}
.count-line{font-size:13px;color:var(--muted);margin:0 0 4px}
.login-wrap{max-width:400px;margin:0 auto;padding:64px 20px 40px}
.login-icon{width:72px;height:72px;border-radius:20px;background:rgba(0,122,255,.12);color:var(--primary);display:flex;align-items:center;justify-content:center;margin:0 auto 18px}
.login-icon svg{width:36px;height:36px}
.login-wrap h2{text-align:center;font-size:28px;font-weight:700;line-height:1.25;margin:0 0 6px}
.login-wrap .login-sub{text-align:center;color:var(--muted);font-size:14px;margin:0 0 24px}
.login-note{text-align:center;color:var(--muted);font-size:12px;line-height:1.6;margin:16px 0 0}
@media (max-width:560px){main{padding:20px 20px 40px}.stat .n{font-size:21px}.stat.hero .n{font-size:30px}.row>*{flex:1 1 100%}}
`;

function adminLoginPage() {
  return `<!DOCTYPE html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light dark">
<title>Todays 后台登录</title><style>${ADMIN_CSS}</style></head><body>
<main class="login-wrap"><div class="card"><div class="login-icon"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><rect x="3" y="5" width="18" height="16" rx="3"/><path d="M3 10h18M8 3v4M16 3v4"/></svg></div><h2>Todays 后台</h2>
<p class="login-sub">管理员登录 · 输入口令继续</p>
<label>管理员口令</label>
<input id="secret" type="password" autocomplete="current-password" placeholder="粘贴管理员口令">
<div id="err" class="bad" style="display:none"></div>
<button id="loginBtn" style="width:100%">登录</button>
<p class="login-note">登录状态保持 12 小时，口令本身不会保存在浏览器里。</p>
</div></main>
<script>
document.getElementById('loginBtn').addEventListener('click', async function () {
  var secret = document.getElementById('secret').value;
  var err = document.getElementById('err');
  err.style.display = 'none';
  try {
    var resp = await fetch('/admin/login', {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-admin-request': '1' },
      body: JSON.stringify({ secret: secret })
    });
    var data = await resp.json();
    if (resp.ok && data.ok) { location.reload(); return; }
    err.textContent = data.error === 'rate_limited'
      ? '失败次数过多，已锁定，请 10 分钟后再试。' : '口令不正确。';
    err.style.display = 'block';
  } catch (e) {
    err.textContent = '网络错误，请重试。';
    err.style.display = 'block';
  }
});
document.getElementById('secret').addEventListener('keydown', function (e) {
  if (e.key === 'Enter') document.getElementById('loginBtn').click();
});
</script></body></html>`;
}

function adminAppPage() {
  return `<!DOCTYPE html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light dark">
<title>Todays 后台</title><style>${ADMIN_CSS}</style></head><body>
<header><div class="header-inner"><div class="brand"><span class="brand-mark"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><rect x="3" y="5" width="18" height="16" rx="3"/><path d="M3 10h18M8 3v4M16 3v4"/></svg></span>Todays 后台</div>
<button class="ghost small" id="logoutBtn">退出</button></div></header>
<main>
<div class="page-head"><h1 class="page-title" id="pageTitle">仪表盘</h1>
<p class="page-sub" id="pageSub">收入、库存与激活情况</p></div>
<nav class="tabs">
<button data-tab="dash" class="on">仪表盘</button>
<button data-tab="codes">激活码</button>
<button data-tab="orders">订单</button>
<button data-tab="ent">权益</button>
<button data-tab="audit">审计</button>
</nav>
<section id="tab-dash">
<div id="dashAlerts"></div>
<div class="group-title">收入</div>
<div class="card"><div id="revenue" class="grid"></div>
<p class="muted" id="revenueNote" style="margin:12px 2px 0"></p></div>
<div class="card flush"><div class="srow"><div class="icon-box" style="background:rgba(0,122,255,.12);color:var(--primary)">↻</div>
<div class="sr-main"><div class="sr-title">立即同步爱发电</div>
<div class="sr-sub" id="syncInfo"></div></div>
<button class="ghost small" id="syncBtn">立即同步</button></div></div>
<div class="group-title">激活</div>
<div class="card"><div id="overview" class="grid"></div>
<p class="muted" id="rateNote" style="margin:12px 2px 0"></p></div>
<div class="group-title">库存</div>
<div class="card flush"><div id="inventory"></div></div>
<div class="group-title">近 30 天趋势</div>
<div class="card"><div class="legend"><span><span class="dot" style="background:var(--primary)"></span>每日激活</span>
<span><span class="dot" style="background:var(--green)"></span>每日收入</span></div>
<div class="bars" id="trendAct"></div><div class="bars" id="trendRev"></div>
<p class="muted" id="trendSummary" style="margin:12px 2px 0"></p></div>
<div class="group-title">最近订单</div>
<div class="card flush"><div id="recentOrders"></div></div>
</section>

<section id="tab-codes" style="display:none">
<div class="group-title">批量生成</div>
<div class="card"><div class="fields">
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
</div>
<label class="check-row"><span class="cr-text"><span class="cr-title">生成后补货到爱发电</span>
<span class="cr-sub" style="display:block">追加到对应方案的自动随机回复</span></span>
<input type="checkbox" id="genRestock"></label>
<button id="genBtn" style="width:100%">生成激活码</button>
<div id="genResult" style="margin-top:14px"></div></div>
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
<div class="field"><label>搜索</label><input id="fQ" placeholder="后四位 / 设备 / 订单号 / 批次"></div>
<div class="row"><button id="searchCodesBtn">查询</button>
<button class="ghost" id="exportBtn">导出 CSV</button>
<button class="danger" id="revokeBatchBtn">整批作废</button></div></div>
<div class="card flush"><div id="codesList"></div></div>
</section>

<section id="tab-orders" style="display:none">
<div class="group-title">筛选</div>
<div class="card"><div class="field"><label>搜索</label>
<input id="orderQ" placeholder="订单号 / 买家昵称"></div>
<div class="field"><label>状态</label><select id="orderFilter">
<option value="all">全部</option><option value="unmatched">未关联码</option>
<option value="unactivated">已发码未激活</option>
<option value="activated">已激活</option></select></div>
<button id="searchOrdersBtn" style="width:100%">查询订单</button></div>
<div class="group-title">订单列表</div>
<div class="card flush"><div id="ordersList"></div></div>
</section>

<section id="tab-ent" style="display:none">
<div class="group-title">查询</div>
<div class="card"><div class="field"><label>查询方式</label>
<select id="entType"><option value="device">按 device_id</option>
<option value="last4">按激活码后四位</option></select></div>
<div class="field"><label>查询内容</label>
<input id="entQ" placeholder="输入 device_id 或后四位"></div>
<button id="entBtn" style="width:100%">查询权益</button></div>
<div id="entResult"></div>
</section>

<section id="tab-audit" style="display:none">
<div class="group-title">最近操作</div>
<div class="card flush"><div id="auditList"></div></div>
</section>
</main>
<script>
var lastGenerated = null;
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
var MOOD_COLORS = ['#F2C94C', '#7FB685', '#7AA5D2', '#A78BDB',
  '#E07856', '#F2994A', '#9AA0A6', '#6B7280'];
function statCard(n, t, i, hero) {
  var c = MOOD_COLORS[(i || 0) % MOOD_COLORS.length];
  return '<div class="stat' + (hero ? ' hero' : '') + '">' +
    '<div class="dot" style="background:' + c + '"></div>' +
    '<div class="n">' + esc(n) + '</div><div class="t">' + esc(t) + '</div></div>';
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
function orderRow(o) {
  var state = !o.matched
    ? '<span class="tag red">未关联码</span>'
    : o.activated
      ? '<span class="tag green">已激活</span>'
      : o.code_status === 'revoked'
        ? '<span class="tag red">已作废</span>'
        : '<span class="tag orange">已发码未激活</span>';
  return '<div class="item"><div class="item-top"><div class="item-title">' +
    esc(o.buyer_name || '未知买家') + ' · ' +
    planName(o.internal_plan || o.code_plan) + ' ' + money(o.total_amount) +
    '</div>' + state + '</div><div class="item-sub">' + fmtTime(o.order_time) +
    ' · 订单 ' + esc(o.out_trade_no) + '<br>发出码 ' +
    (o.code_last4 ? '****' + esc(o.code_last4) : '未关联') +
    ' · 设备 ' + esc(o.device_id || '-') + ' · 到期 ' +
    fmtTime(o.expires_at) + '</div></div>';
}
function ordersTable(orders) {
  if (!orders.length) return emptyBox('暂无订单，配置爱发电凭据后点“立即同步”。');
  return orders.map(orderRow).join('');
}
async function loadDash() {
  var r = await api('/admin/codes/stats');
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
  s.low_stock.forEach(function (plan) {
    alerts += '<div class="warn">库存不足：' + planName(plan) + '未用码仅 ' +
      s.by_plan[plan].unused + ' 个（阈值 ' + s.low_stock_threshold +
      '），请尽快补码。</div>';
  });
  if (s.afdian.sync && s.afdian.sync.last_error) {
    alerts += '<div class="bad">上次同步失败：' + esc(s.afdian.sync.last_error) + '</div>';
  }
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
    ['monthly', 'yearly', 'quarterly', 'lifetime', 'gift', 'promo', 'trial']
      .map(function (p, i) {
        var inv = s.inventory[p];
        var low = s.low_stock.indexOf(p) >= 0;
        var c = MOOD_COLORS[i % MOOD_COLORS.length];
        return '<div class="srow"><div class="icon-box" style="background:' +
          c + '26;color:' + c + '">' + planName(p).slice(0, 1) + '</div>' +
          '<div class="sr-main"><div class="sr-title">' + planName(p) + '</div>' +
          '<div class="sr-sub">爱发电待发 ' + inv.afdian_pending +
          ' · 本地未上架 ' + inv.local_unlisted + '</div></div>' +
          (low ? '<span class="tag red">低库存</span>' : '') +
          '<div class="sr-value"><b>' + inv.unused + '</b> 个未用</div></div>';
      }).join('') +
    '<p class="muted" style="padding:10px 0 6px">爱发电待发为估算：已补货但未关联订单的未用码，同步滞后时可能偏高。</p>';
  document.getElementById('trendAct').innerHTML = barsHtml(s.trends.days, 'activations');
  document.getElementById('trendRev').innerHTML = barsHtml(s.trends.days, 'revenue_cny');
  document.getElementById('trendSummary').textContent =
    '近 7 天激活 ' + s.trends.last_7d.activations + '、订单 ' + s.trends.last_7d.orders +
    '；近 30 天激活 ' + s.trends.last_30d.activations + '、订单 ' + s.trends.last_30d.orders + '。';
  document.getElementById('recentOrders').innerHTML = ordersTable(s.recent_orders);
}
async function loadCodes() {
  var params = new URLSearchParams();
  var plan = document.getElementById('fPlan').value;
  var status = document.getElementById('fStatus').value;
  var q = document.getElementById('fQ').value.trim();
  if (plan) params.set('plan', plan);
  if (status) params.set('status', status);
  if (q) params.set('q', q);
  params.set('limit', '100');
  var r = await api('/admin/codes?' + params.toString());
  var rows = r.data.codes.map(function (c) {
    return '<div class="item"><div class="item-top"><div class="item-title">' +
      planName(c.plan) + ' ****' + esc(c.code_last4 || '????') + '</div>' +
      statusTag(c) + '</div><div class="item-sub">批次 ' +
      esc(c.batch_id || '-') + ' · 渠道 ' + esc(c.channel || '-') +
      (c.restocked_at ? ' · 已补货' : '') + '<br>设备 ' +
      esc(c.device_id || '-') + ' · 到期 ' + fmtTime(c.expires_at) +
      ' · 转移 ' + c.transfer_count + ' 次</div>' +
      '<div class="item-actions">' +
      '<button class="danger small" data-revoke="' + c.id + '">作废</button>' +
      (c.device_id ? '<button class="ghost small" data-unbind="' + c.id +
        '">解绑</button>' : '') + '</div></div>';
  }).join('');
  document.getElementById('codesList').innerHTML =
    '<p class="count-line" style="padding-top:10px">共 ' + r.data.total +
    ' 个，显示前 100</p>' + (rows || emptyBox('没有符合条件的激活码。'));
  bindCodeActions(document.getElementById('codesList'));
}
function bindCodeActions(root) {
  root.querySelectorAll('[data-revoke]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      if (!confirm('确认作废这个激活码？已激活的权益会立即失效（退款处理用）。')) return;
      await api('/admin/codes/revoke', { method: 'POST',
        body: JSON.stringify({ id: btn.getAttribute('data-revoke') }) });
      loadCodes(); loadDash();
    });
  });
  root.querySelectorAll('[data-unbind]').forEach(function (btn) {
    btn.addEventListener('click', async function () {
      if (!confirm('确认解绑该权益？原设备将失效，用户凭激活码在新设备重新绑定（不加时长）。')) return;
      await api('/admin/codes/unbind', { method: 'POST',
        body: JSON.stringify({ id: btn.getAttribute('data-unbind') }) });
      loadCodes(); loadDash();
    });
  });
}
async function loadOrders() {
  var params = new URLSearchParams();
  var q = document.getElementById('orderQ').value.trim();
  if (q) params.set('q', q);
  params.set('filter', document.getElementById('orderFilter').value);
  params.set('limit', '100');
  var r = await api('/admin/orders?' + params.toString());
  document.getElementById('ordersList').innerHTML = ordersTable(r.data.orders);
}
async function loadAudit() {
  var r = await api('/admin/audit?limit=100');
  document.getElementById('auditList').innerHTML = r.data.audit.length
    ? r.data.audit.map(function (a) {
        return '<div class="item"><div class="item-top">' +
          '<div class="item-title">' + esc(a.action) + '</div>' +
          '<span class="tag gray">' + fmtTime(a.created_at) + '</span></div>' +
          '<div class="item-sub">目标 ' + esc(a.target || '-') +
          (a.detail ? '<br>' + esc(a.detail) : '') + '</div></div>';
      }).join('')
    : emptyBox('暂无审计记录。');
}
document.querySelectorAll('nav.tabs button').forEach(function (btn) {
  btn.addEventListener('click', function () {
    document.querySelectorAll('nav.tabs button').forEach(function (b) {
      b.classList.remove('on');
    });
    btn.classList.add('on');
    ['dash', 'codes', 'orders', 'ent', 'audit'].forEach(function (t) {
      document.getElementById('tab-' + t).style.display =
        t === btn.getAttribute('data-tab') ? '' : 'none';
    });
    var tab = btn.getAttribute('data-tab');
    var heads = { dash: ['仪表盘', '收入、库存与激活情况'],
      codes: ['激活码', '生成、查询与作废兑换码'],
      orders: ['订单', '爱发电订单与发码状态'],
      ent: ['权益', '按设备或后四位查询开通状态'],
      audit: ['审计', '后台关键操作记录'] };
    document.getElementById('pageTitle').textContent = heads[tab][0];
    document.getElementById('pageSub').textContent = heads[tab][1];
    if (tab === 'dash') loadDash();
    if (tab === 'codes') loadCodes();
    if (tab === 'orders') loadOrders();
    if (tab === 'audit') loadAudit();
  });
});
document.getElementById('logoutBtn').addEventListener('click', async function () {
  await api('/admin/logout', { method: 'POST', body: '{}' });
  location.reload();
});
document.getElementById('syncBtn').addEventListener('click', async function () {
  var btn = this;
  btn.disabled = true; btn.textContent = '同步中…';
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
  btn.disabled = false; btn.textContent = '立即同步';
  loadDash();
});
document.getElementById('genBtn').addEventListener('click', async function () {
  var restock = document.getElementById('genRestock').checked;
  if (restock && !confirm('将把生成的码 append 追加到爱发电对应方案的自动随机回复。' +
      '请确认没有开启模式 B 自动发码（两者互斥）。继续？')) return;
  var body = {
    plan: document.getElementById('genPlan').value,
    count: Number(document.getElementById('genCount').value),
    channel: document.getElementById('genChannel').value || 'manual',
    restock: restock
  };
  var batch = document.getElementById('genBatch').value.trim();
  if (batch) body.batch_id = batch;
  var expireDays = document.getElementById('genExpireDays').value;
  if (expireDays) body.expires_unused_days = Number(expireDays);
  var r = await api('/admin/codes/generate', { method: 'POST', body: JSON.stringify(body) });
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
      ? '<button id="retryRestock">重试补货 append</button>' : '') + '</div>';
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
        return c + ',' + lastGenerated.plan + ',' + lastGenerated.batch_id;
      }).join('\\n'), 'text/csv');
  });
  var retry = document.getElementById('retryRestock');
  if (retry) retry.addEventListener('click', async function () {
    if (!confirm('确认把这批码 append 到爱发电自动随机回复？')) return;
    var rr = await api('/admin/afdian/restock', { method: 'POST',
      body: JSON.stringify({ plan: lastGenerated.plan,
        codes: lastGenerated.codes, mode: 'append', confirm: true }) });
    alert(rr.data.ok ? '补货成功：' + rr.data.restocked + ' 个。'
      : '补货失败：' + (rr.data.detail || rr.data.error));
    loadDash();
  });
  loadDash();
});
document.getElementById('searchCodesBtn').addEventListener('click', loadCodes);
document.getElementById('searchOrdersBtn').addEventListener('click', loadOrders);
document.getElementById('exportBtn').addEventListener('click', function () {
  location.href = '/admin/codes/export';
});
document.getElementById('revokeBatchBtn').addEventListener('click', async function () {
  var batch = prompt('输入要整批作废的批次 batch_id（该批未作废的码全部作废）：');
  if (!batch) return;
  if (!confirm('确认整批作废批次 ' + batch + '？已激活权益也会失效。')) return;
  var r = await api('/admin/codes/revoke-batch', { method: 'POST',
    body: JSON.stringify({ batch_id: batch }) });
  alert('已作废 ' + r.data.revoked + ' 个码。');
  loadCodes(); loadDash();
});
document.getElementById('entBtn').addEventListener('click', async function () {
  var type = document.getElementById('entType').value;
  var q = document.getElementById('entQ').value.trim();
  var box = document.getElementById('entResult');
  if (!q) { box.innerHTML = '<div class="bad">请输入查询内容。</div>'; return; }
  var r = await api('/admin/entitlements?type=' + type + '&q=' + encodeURIComponent(q));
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
loadDash();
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
  return syncAfdian(env, fetchFn, nowMs, { deps });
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
      return applyCors(request, env, handleConfig(env, nowMs));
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
  const authKind = await adminAuthKind(request, env, nowMs);

  if (path === '/admin' && method === 'GET') {
    // 未登录只给登录页；已登录给完整后台页（数据仍走鉴权接口）
    return html(authKind ? adminAppPage() : adminLoginPage());
  }
  if (!authKind) return json({ ok: false, error: 'unauthorized' }, 401);
  // Cookie 鉴权的写操作要求自定义头，防 CSRF（SameSite=Strict 之外再加一层）；
  // Bearer 鉴权（脚本/curl）不受此限。
  if (authKind === 'cookie' && method !== 'GET' &&
      request.headers.get('x-admin-request') !== '1') {
    return json({ ok: false, error: 'csrf_check_failed' }, 403);
  }

  if (path === '/admin/logout' && method === 'POST') {
    return handleAdminLogout(request, env, nowMs);
  }
  if (path === '/admin/api/me' && method === 'GET') {
    return json({ ok: true, auth: authKind, server_time: iso(nowMs) });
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
  if (path === '/admin/codes/unbind' && method === 'POST') {
    return handleAdminUnbind(request, env, nowMs);
  }
  if (path === '/admin/codes/stats' && method === 'GET') {
    return handleAdminStats(env, nowMs);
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
