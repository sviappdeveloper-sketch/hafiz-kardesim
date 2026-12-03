// Hafız Kardeşim — anlık bildirim sunucusu (Cloudflare Workers, ücretsiz plan, kart gerekmez).
//
// Uygulama bir şey yapınca (canlı ders daveti, hoca/öğrenci isteği, ödev, teslim, arkadaşlık isteği)
// buraya yalnızca "ne oldu" bilgisini (tur + belge kimliği) Firebase oturum anahtarıyla gönderir.
// Sunucu:
//   1) oturum anahtarını doğrular (kim gönderiyor),
//   2) Firestore'daki belgeyi kendisi okur, gönderenin gerçekten o işi yapan kişi olduğunu denetler,
//   3) alıcıyı ve metni belgeden çıkarır (uygulama başkasına keyfî metin yollayamaz),
//   4) alıcının Hafız Kardeşim telefonlarına FCM ile bildirim gönderir, geçersiz anahtarları siler.
// Aynı olay için bildirim bir kez gider (önbellekle tekrar engellenir).
//
// Gizli değer: SA_KEY (bildirim-worker hizmet hesabının JSON anahtarı) — GitHub Actions koyar.

const PROJE = 'hatim-kardesim';
const FS = `https://firestore.googleapis.com/v1/projects/${PROJE}/databases/(default)/documents`;

export default {
  async fetch(req, env, ctx) {
    const url = new URL(req.url);
    if (req.method === 'GET' && url.pathname === '/') return json({ ok: true, ad: 'hafiz-bildirim' });
    if (req.method !== 'POST' || url.pathname !== '/bildir') return json({ hata: 'yok' }, 404);
    try {
      const uid = await kimlikDogrula(req.headers.get('authorization') || '');
      if (!uid) return json({ hata: 'oturum' }, 401);
      const g = await req.json().catch(() => ({}));
      const tur = String(g.tur || ''), id = String(g.id || '');
      if (!/^[A-Za-z0-9_\-]{1,200}$/.test(id) || !ISLER[tur]) return json({ hata: 'istek' }, 400);
      const sonuc = await ISLER[tur](env, uid, id, ctx);
      return json({ ok: true, ...(sonuc || {}) });
    } catch (e) {
      console.log('hata', e && e.stack || e);
      return json({ hata: 'sunucu' }, 500);
    }
  },
};

const json = (o, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { 'content-type': 'application/json' } });

// ───────── Olaylar ─────────

const ad = (d, uid) => (d.adlar || {})[uid] || 'Bir kardeşin';

const ISLER = {
  /** Canlı ders daveti: yalnız daveti başlatan gönderebilir. */
  async canli(env, uid, id, ctx) {
    const c = await belge(env, `hafizCanli/${id}`);
    if (!c || c.baslatan !== uid || c.durum !== 'davet') return { atlandi: 1 };
    if (!(await ilkKez(`canli/${id}/davet`, 900))) return { tekrar: 1 };
    const karsi = c.baslatan === c.hoca ? c.ogrenci : c.hoca;
    const kim = ad(c, c.baslatan);
    return gonder(env, ctx, karsi, {
      baslik: '🎙️ Canlı ders daveti',
      metin: c.baslatan === c.hoca ? `Hocan ${kim} seni şimdi dinlemek istiyor.` : `${kim} sana şimdi ezber dinletmek istiyor.`,
      veri: { tur: 'canli', id },
      kanal: 'hafiz_canli', omur: 600, etiket: `canli_${id}`,
    });
  },

  /** Davete cevap (katıldı / katılamıyor): daveti başlatan haberdar olur. */
  async canliCevap(env, uid, id, ctx) {
    const c = await belge(env, `hafizCanli/${id}`);
    if (!c || c.baslatan === uid || (c.hoca !== uid && c.ogrenci !== uid)) return { atlandi: 1 };
    if (c.durum !== 'aktif' && c.durum !== 'iptal') return { atlandi: 1 };
    if (!(await ilkKez(`canli/${id}/${c.durum}`, 900))) return { tekrar: 1 };
    return gonder(env, ctx, c.baslatan, c.durum === 'aktif'
      ? { baslik: '🔴 Canlı ders başladı', metin: `${ad(c, uid)} derse katıldı.`, veri: { tur: 'canli', id }, kanal: 'hafiz_canli', omur: 600, etiket: `canli_${id}` }
      : { baslik: 'Canlı ders', metin: `${ad(c, uid)} şu an katılamıyor.`, omur: 900, etiket: `canli_${id}` });
  },

  /** Hoca–öğrenci isteği (gönderen: isteyen) ya da isteğin kabulü (gönderen: karşı taraf). */
  async bag(env, uid, id, ctx) {
    const b = await belge(env, `hafizBag/${id}`);
    if (!b || (b.hoca !== uid && b.ogrenci !== uid)) return { atlandi: 1 };
    const karsi = b.isteyen === b.hoca ? b.ogrenci : b.hoca;
    if (b.durum === 'bekliyor' && b.isteyen === uid) {
      if (!(await ilkKez(`bag/${id}/istek/${b.olusturma || ''}`, 86400))) return { tekrar: 1 };
      return gonder(env, ctx, karsi, {
        baslik: karsi === b.hoca ? 'Hocalık isteği' : 'Öğrencilik isteği',
        metin: karsi === b.hoca ? `${ad(b, uid)} seni hocası olarak eklemek istiyor.` : `${ad(b, uid)} seni öğrencisi olarak eklemek istiyor.`,
        veri: { tur: 'bag', id }, etiket: `bag_${id}`, omur: 7 * 86400,
      });
    }
    if (b.durum === 'kabul' && b.isteyen !== uid) {
      if (!(await ilkKez(`bag/${id}/kabul/${b.cevap || ''}`, 86400))) return { tekrar: 1 };
      return gonder(env, ctx, b.isteyen, {
        baslik: 'İsteğin kabul edildi',
        metin: b.isteyen === b.ogrenci ? `${ad(b, uid)} artık hocan. Ezberini dinletebilirsin.` : `${ad(b, uid)} artık öğrencin.`,
        veri: { tur: 'bag', id, onde: 1 }, etiket: `bag_${id}`, omur: 7 * 86400,
      });
    }
    return { atlandi: 1 };
  },

  /** Yeni ödev: yalnız hoca gönderebilir. */
  async odev(env, uid, id, ctx) {
    const b = await belge(env, `hafizBag/${id}`);
    if (!b || b.hoca !== uid || b.durum !== 'kabul' || !b.odev) return { atlandi: 1 };
    if (!(await ilkKez(`odev/${id}/${b.odev.ts || b.odev.etiket}`, 7 * 86400))) return { tekrar: 1 };
    const not = b.odev.not ? ` — ${String(b.odev.not).slice(0, 80)}` : '';
    return gonder(env, ctx, b.ogrenci, {
      baslik: '📖 Hocandan yeni ödev',
      metin: `${ad(b, b.hoca)}: ${b.odev.etiket || 'yeni ödev'}${not}`,
      veri: { tur: 'odev', id, onde: 1 }, etiket: `odev_${id}`, omur: 7 * 86400,
    });
  },

  /** Ödev teslimi: yalnız öğrenci gönderebilir. */
  async teslim(env, uid, id, ctx) {
    const t = await belge(env, `hafizTeslim/${id}`);
    if (!t || t.ogrenci !== uid || t.durum !== 'teslim') return { atlandi: 1 };
    if (!(await ilkKez(`teslim/${id}/${t.ts || ''}`, 7 * 86400))) return { tekrar: 1 };
    const b = await belge(env, `hafizBag/${id}`);
    const kim = b ? ad(b, uid) : 'Öğrencin';
    const puan = typeof t.puan === 'number' ? ` · ${t.puan} puan` : '';
    return gonder(env, ctx, t.hoca, {
      baslik: '✅ Ödev teslim edildi',
      metin: `${kim} ödevini okudu: ${t.etiket || ''}${puan}${t.parca > 0 ? ' · sesli' : ''}`,
      veri: { tur: 'teslim', id, onde: 1 }, etiket: `teslim_${id}`, omur: 7 * 86400,
    });
  },

  /** Yöneticiden herkese genel mesaj (Hafız Kardeşim › Yönetim › Duyuru).
   *  Belgeyi yalnız yönetici yazabilir (Firestore kuralı); yazanın bu oturum olduğu da denetlenir. */
  async duyuru(env, uid, id, ctx) {
    const d = await belge(env, `hafizDuyurular/${id}`);
    if (!d || d.by !== uid || !d.text) return { atlandi: 'yetki' };
    if (!(await ilkKez(`duyuru/${id}`, 7 * 86400))) return { tekrar: 1 };
    const metin = String(d.text);
    return konuyaGonder(env, 'hafiz-duyuru', {
      baslik: 'Hafız Kardeşim',
      metin: metin.length > 900 ? metin.slice(0, 900) + '…' : metin,
      veri: { tur: 'duyuru', id, onde: 1 },
      kanal: 'hafiz_duyuru', omur: 7 * 86400,
    });
  },

  /** Arkadaşlık isteği (gönderen: isteyen) ya da kabulü (gönderen: alıcı). */
  async arkadas(env, uid, id, ctx) {
    const r = await belge(env, `friendRequests/${id}`);
    if (!r) return { atlandi: 1 };
    if (r.status === 'bekliyor' && r.fromUid === uid) {
      if (!(await ilkKez(`arkadas/${id}/istek/${r.createdAt || ''}`, 86400))) return { tekrar: 1 };
      return gonder(env, ctx, r.toUid, {
        baslik: 'Yeni arkadaşlık isteği', metin: `${r.fromName || 'Bir kardeşin'} sana arkadaşlık isteği gönderdi.`,
        veri: { tur: 'arkadas', id }, etiket: `arkadas_${id}`, omur: 7 * 86400,
      });
    }
    if (r.status === 'kabul' && r.toUid === uid) {
      if (!(await ilkKez(`arkadas/${id}/kabul`, 86400))) return { tekrar: 1 };
      return gonder(env, ctx, r.fromUid, {
        baslik: 'Arkadaşlık kabul edildi', metin: `${r.toName || 'Kardeşin'} arkadaşlık isteğini kabul etti.`,
        veri: { tur: 'arkadas', id, onde: 1 }, etiket: `arkadas_${id}`, omur: 7 * 86400,
      });
    }
    return { atlandi: 1 };
  },
};

/** Aynı olay için ikinci bildirimi engeller (Cloudflare önbelleği; ücretsiz). */
async function ilkKez(anahtar, sn) {
  const k = new Request(`https://tekrar.hafiz/${encodeURIComponent(anahtar)}`);
  const c = caches.default;
  if (await c.match(k)) return false;
  await c.put(k, new Response('1', { headers: { 'cache-control': `max-age=${sn}` } }));
  return true;
}

// ───────── FCM ─────────

async function gonder(env, ctx, alici, { baslik, metin, veri = {}, kanal = 'hafiz_anlik', omur = 3600, etiket }) {
  if (!alici) return { atlandi: 1 };
  const d = await belge(env, `pushTokens/${alici}`);
  const tokens = Object.keys((d && d.hafiz) || {});
  if (!tokens.length) return { telefon: 0 };
  const t = await erisim(env);
  const data = Object.fromEntries(Object.entries(veri).map(([k, v]) => [k, String(v)]));
  const sil = [];
  let giden = 0;
  await Promise.all(tokens.map(async (token) => {
    const r = await fetch(`https://fcm.googleapis.com/v1/projects/${PROJE}/messages:send`, {
      method: 'POST',
      headers: { authorization: `Bearer ${t}`, 'content-type': 'application/json' },
      body: JSON.stringify({ message: {
        token,
        notification: { title: baslik, body: metin },
        data,
        android: { priority: 'HIGH', ttl: `${omur}s`, notification: { channel_id: kanal, sound: 'default', ...(etiket ? { tag: etiket } : {}) } },
        apns: {
          headers: { 'apns-priority': '10', 'apns-expiration': String(Math.floor(Date.now() / 1000) + omur), ...(etiket ? { 'apns-collapse-id': etiket.slice(0, 64) } : {}) },
          payload: { aps: { sound: 'default' } },
        },
      } }),
    });
    if (r.ok) { giden++; return; }
    const e = await r.text();
    if (r.status === 404 || /UNREGISTERED|registration-token-not-registered|INVALID_ARGUMENT.*token/i.test(e)) sil.push(token);
    else console.log('fcm', r.status, e.slice(0, 300));
  }));
  if (sil.length) ctx.waitUntil(anahtarSil(env, alici, sil));
  return { telefon: tokens.length, giden };
}

/** Bir konuya abone bütün telefonlara bildirim (duyuru). */
async function konuyaGonder(env, konu, { baslik, metin, veri = {}, kanal = 'hafiz_anlik', omur = 3600 }) {
  const t = await erisim(env);
  const data = Object.fromEntries(Object.entries(veri).map(([k, v]) => [k, String(v)]));
  const r = await fetch(`https://fcm.googleapis.com/v1/projects/${PROJE}/messages:send`, {
    method: 'POST',
    headers: { authorization: `Bearer ${t}`, 'content-type': 'application/json' },
    body: JSON.stringify({ message: {
      topic: konu,
      notification: { title: baslik, body: metin },
      data,
      android: { priority: 'HIGH', ttl: `${omur}s`, notification: { channel_id: kanal, sound: 'default' } },
      apns: { headers: { 'apns-priority': '10' }, payload: { aps: { sound: 'default' } } },
    } }),
  });
  if (!r.ok) {
    console.log('fcm konu', r.status, (await r.text()).slice(0, 300));
    return { hata: 'fcm' };
  }
  return { giden: 1 };
}

async function anahtarSil(env, uid, tokens) {
  const t = await erisim(env);
  const maske = tokens.map((k) => `updateMask.fieldPaths=${encodeURIComponent('hafiz.`' + k.replace(/`/g, '\\`') + '`')}`).join('&');
  await fetch(`${FS}/pushTokens/${uid}?${maske}&currentDocument.exists=true`, {
    method: 'PATCH', headers: { authorization: `Bearer ${t}`, 'content-type': 'application/json' }, body: '{"fields":{}}',
  }).catch(() => {});
}

// ───────── Firestore ─────────

async function belge(env, yol) {
  const t = await erisim(env);
  const r = await fetch(`${FS}/${yol}`, { headers: { authorization: `Bearer ${t}` } });
  if (r.status === 404) return null;
  if (!r.ok) throw new Error(`firestore ${r.status} ${(await r.text()).slice(0, 200)}`);
  const d = await r.json();
  return alanlar(d.fields || {});
}

function deger(v) {
  if ('stringValue' in v) return v.stringValue;
  if ('integerValue' in v) return Number(v.integerValue);
  if ('doubleValue' in v) return v.doubleValue;
  if ('booleanValue' in v) return v.booleanValue;
  if ('timestampValue' in v) return v.timestampValue;
  if ('nullValue' in v) return null;
  if ('mapValue' in v) return alanlar(v.mapValue.fields || {});
  if ('arrayValue' in v) return (v.arrayValue.values || []).map(deger);
  return null;
}
const alanlar = (f) => Object.fromEntries(Object.entries(f).map(([k, v]) => [k, deger(v)]));

// ───────── Google erişim anahtarı (hizmet hesabı) ─────────

let _erisim = null;
async function erisim(env) {
  if (_erisim && _erisim.son > Date.now() + 60000) return _erisim.t;
  const sa = JSON.parse(env.SA_KEY);
  const simdi = Math.floor(Date.now() / 1000);
  const jwt = await imzala({ alg: 'RS256', typ: 'JWT' }, {
    iss: sa.client_email,
    scope: 'https://www.googleapis.com/auth/datastore https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token', iat: simdi, exp: simdi + 3600,
  }, sa.private_key);
  const r = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST', headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: `grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=${jwt}`,
  });
  const j = await r.json();
  if (!j.access_token) throw new Error('erisim ' + JSON.stringify(j).slice(0, 200));
  _erisim = { t: j.access_token, son: Date.now() + j.expires_in * 1000 };
  return _erisim.t;
}

const b64u = (b) => btoa(String.fromCharCode(...new Uint8Array(b))).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
const b64uMetin = (s) => b64u(new TextEncoder().encode(s));

async function imzala(baslik, govde, pem) {
  const der = Uint8Array.from(atob(pem.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '')), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey('pkcs8', der, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['sign']);
  const girdi = `${b64uMetin(JSON.stringify(baslik))}.${b64uMetin(JSON.stringify(govde))}`;
  const imza = await crypto.subtle.sign('RSASSA-PKCS1-v1_5', key, new TextEncoder().encode(girdi));
  return `${girdi}.${b64u(imza)}`;
}

// ───────── Firebase oturum anahtarı doğrulama ─────────

let _anahtarlar = null;
async function googleAnahtarlari() {
  if (_anahtarlar && _anahtarlar.son > Date.now()) return _anahtarlar.k;
  const r = await fetch('https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com');
  const j = await r.json();
  const yas = Number((r.headers.get('cache-control') || '').match(/max-age=(\d+)/)?.[1] || 3600);
  _anahtarlar = { k: j.keys || [], son: Date.now() + yas * 1000 };
  return _anahtarlar.k;
}

function cozB64u(s) {
  s = s.replace(/-/g, '+').replace(/_/g, '/');
  while (s.length % 4) s += '=';
  return Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
}

/** Firebase kimlik anahtarını (ID token) doğrular, üyenin kimliğini (uid) döndürür. */
async function kimlikDogrula(baslik) {
  const tok = baslik.startsWith('Bearer ') ? baslik.slice(7) : '';
  const p = tok.split('.');
  if (p.length !== 3) return null;
  const h = JSON.parse(new TextDecoder().decode(cozB64u(p[0])));
  const g = JSON.parse(new TextDecoder().decode(cozB64u(p[1])));
  const simdi = Math.floor(Date.now() / 1000);
  if (h.alg !== 'RS256' || g.aud !== PROJE || g.iss !== `https://securetoken.google.com/${PROJE}`) return null;
  if (!(g.exp > simdi - 30) || !(g.iat < simdi + 300) || !g.sub) return null;
  // Misafir (anonim) hesaplar bildirim tetikleyemez.
  if (g.firebase && g.firebase.sign_in_provider === 'anonymous') return null;
  const jwk = (await googleAnahtarlari()).find((k) => k.kid === h.kid);
  if (!jwk) return null;
  const key = await crypto.subtle.importKey('jwk', jwk, { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' }, false, ['verify']);
  const ok = await crypto.subtle.verify('RSASSA-PKCS1-v1_5', key, cozB64u(p[2]), new TextEncoder().encode(`${p[0]}.${p[1]}`));
  return ok ? g.sub : null;
}
