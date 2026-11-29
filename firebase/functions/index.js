// Hafız Kardeşim — telefona anlık bildirim (uygulama kapalıyken de gelir).
//
// Firestore'da bir şey olunca (canlı ders daveti, hoca/öğrenci isteği, ödev, teslim, arkadaşlık
// isteği, arkadaş mesajı) ilgili kişinin Hafız Kardeşim yüklü telefonlarına FCM ile bildirim gider.
// Telefonların bildirim anahtarları pushTokens/{uid}.hafiz alanındadır (yalnız bu sunucu okur).
//
// "hafiz" kod tabanı (firebase.json): bu dosyadaki işlevler yayınlanırken Hatim Kardeşim'in olası
// işlevlerine dokunulmaz. Uygulama ücretsiz: bu işlevler Firebase'in ücretsiz kotası içinde kalır.
const { onDocumentCreated, onDocumentUpdated, onDocumentWritten } = require('firebase-functions/v2/firestore');
const { setGlobalOptions } = require('firebase-functions/v2');
const logger = require('firebase-functions/logger');
const admin = require('firebase-admin');
const { FieldValue, FieldPath } = require('firebase-admin/firestore');

admin.initializeApp();
const db = admin.firestore();

setGlobalOptions({
  // Firestore tetikleyicisi veritabanıyla aynı bölgede olmalı (yayın iş akışı .env'e yazar).
  region: process.env.FN_BOLGE || 'europe-west1',
  maxInstances: 3,
  memory: '256MiB',
  timeoutSeconds: 30,
});

const GECERSIZ = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
  'messaging/invalid-argument',
]);

/** Bir üyenin Hafız Kardeşim telefonlarına bildirim gönderir; geçersizleşen anahtarları siler. */
async function gonder(uid, { baslik, metin, veri = {}, kanal = 'hafiz_anlik', omur = 3600, etiket }) {
  if (!uid) return;
  const ref = db.collection('pushTokens').doc(uid);
  const d = await ref.get();
  const tokens = Object.keys((d.exists && d.get('hafiz')) || {});
  if (!tokens.length) return;
  const data = Object.fromEntries(Object.entries(veri).map(([k, v]) => [k, String(v)]));
  const res = await admin.messaging().sendEachForMulticast({
    tokens,
    notification: { title: baslik, body: metin },
    data,
    android: {
      priority: 'high',
      ttl: omur * 1000,
      notification: { channelId: kanal, sound: 'default', tag: etiket, defaultVibrateTimings: true },
    },
    apns: {
      headers: {
        'apns-priority': '10',
        'apns-expiration': String(Math.floor(Date.now() / 1000) + omur),
        ...(etiket ? { 'apns-collapse-id': etiket.slice(0, 64) } : {}),
      },
      payload: { aps: { sound: 'default' } },
    },
  });
  const sil = [];
  res.responses.forEach((r, i) => {
    if (!r.success && GECERSIZ.has(r.error && r.error.code)) sil.push(tokens[i]);
  });
  if (sil.length) {
    const args = [];
    for (const t of sil) args.push(new FieldPath('hafiz', t), FieldValue.delete());
    await ref.update(...args).catch(() => {});
  }
  logger.info('bildirim', { uid, baslik, giden: res.successCount, hata: res.failureCount });
}

const ad = (m, uid) => ((m && m.adlar) || {})[uid] || 'Bir kardeşin';

async function uyeAdi(uid) {
  try {
    const d = await db.collection('users').doc(uid).get();
    return (d.exists && d.get('name')) || 'Bir kardeşin';
  } catch (_) {
    return 'Bir kardeşin';
  }
}

// ───────── Canlı ders ─────────

/** Davet: karşı taraf hemen haberdar olur (davet kısa ömürlü: 10 dakika). */
exports.canliDavet = onDocumentCreated('hafizCanli/{id}', async (e) => {
  const c = e.data && e.data.data();
  if (!c || c.durum !== 'davet') return;
  const karsi = c.baslatan === c.hoca ? c.ogrenci : c.hoca;
  const kim = ad(c, c.baslatan);
  await gonder(karsi, {
    baslik: '🎙️ Canlı ders daveti',
    metin: c.baslatan === c.hoca ? `Hocan ${kim} seni şimdi dinlemek istiyor.` : `${kim} sana şimdi ezber dinletmek istiyor.`,
    veri: { tur: 'canli', id: e.params.id },
    kanal: 'hafiz_canli',
    omur: 600,
    etiket: `canli_${e.params.id}`,
  });
});

/** Davet kabul / ret: daveti gönderen, uygulamadan çıkmış olsa da haberdar olur. */
exports.canliDurum = onDocumentUpdated('hafizCanli/{id}', async (e) => {
  const once = e.data.before.data() || {};
  const c = e.data.after.data() || {};
  if (once.durum === c.durum || once.durum !== 'davet') return;
  const karsi = c.baslatan === c.hoca ? c.ogrenci : c.hoca;
  const kim = ad(c, karsi);
  if (c.durum === 'aktif') {
    await gonder(c.baslatan, {
      baslik: '🔴 Canlı ders başladı',
      metin: `${kim} derse katıldı.`,
      veri: { tur: 'canli', id: e.params.id },
      kanal: 'hafiz_canli',
      omur: 600,
      etiket: `canli_${e.params.id}`,
    });
  } else if (c.durum === 'iptal') {
    await gonder(c.baslatan, {
      baslik: 'Canlı ders',
      metin: `${kim} şu an katılamıyor.`,
      omur: 900,
      etiket: `canli_${e.params.id}`,
    });
  }
});

// ───────── Hoca – öğrenci bağı ve ödev ─────────

exports.bag = onDocumentWritten('hafizBag/{id}', async (e) => {
  const once = e.data.before.exists ? e.data.before.data() : null;
  const b = e.data.after.exists ? e.data.after.data() : null;
  if (!b) return;
  const id = e.params.id;
  // Yeni istek (ya da reddedilmiş isteğin yeniden gönderilmesi)
  if (b.durum === 'bekliyor' && (!once || once.durum !== 'bekliyor')) {
    const karsi = b.isteyen === b.hoca ? b.ogrenci : b.hoca;
    const kim = ad(b, b.isteyen);
    await gonder(karsi, {
      baslik: karsi === b.hoca ? 'Hocalık isteği' : 'Öğrencilik isteği',
      metin: karsi === b.hoca
        ? `${kim} seni hocası olarak eklemek istiyor.`
        : `${kim} seni öğrencisi olarak eklemek istiyor.`,
      veri: { tur: 'bag', id },
      etiket: `bag_${id}`,
      omur: 7 * 86400,
    });
    return;
  }
  // İstek kabul edildi
  if (once && once.durum === 'bekliyor' && b.durum === 'kabul') {
    const karsi = b.isteyen === b.hoca ? b.ogrenci : b.hoca;
    await gonder(b.isteyen, {
      baslik: 'İsteğin kabul edildi',
      metin: b.isteyen === b.ogrenci
        ? `${ad(b, karsi)} artık hocan. Ezberini dinletebilirsin.`
        : `${ad(b, karsi)} artık öğrencin.`,
      veri: { tur: 'bag', id, onde: 1 },
      etiket: `bag_${id}`,
      omur: 7 * 86400,
    });
    return;
  }
  // Yeni ödev
  const yeni = b.odev, eski = once && once.odev;
  if (b.durum === 'kabul' && yeni && JSON.stringify({ p: yeni.p, e: yeni.etiket, n: yeni.not }) !==
      JSON.stringify(eski ? { p: eski.p, e: eski.etiket, n: eski.not } : null)) {
    await gonder(b.ogrenci, {
      baslik: '📖 Hocandan yeni ödev',
      metin: `${ad(b, b.hoca)}: ${yeni.etiket || 'yeni ödev'}${yeni.not ? ` — ${String(yeni.not).slice(0, 80)}` : ''}`,
      veri: { tur: 'odev', id, onde: 1 },
      etiket: `odev_${id}`,
      omur: 7 * 86400,
    });
  }
});

/** Öğrenci "Dersi bitirdim" dedi: hocaya teslim haberi. */
exports.teslim = onDocumentWritten('hafizTeslim/{id}', async (e) => {
  const once = e.data.before.exists ? e.data.before.data() : null;
  const t = e.data.after.exists ? e.data.after.data() : null;
  if (!t || t.durum !== 'teslim' || (once && once.durum === 'teslim')) return;
  const bag = await db.collection('hafizBag').doc(e.params.id).get();
  const kim = bag.exists ? ad(bag.data(), t.ogrenci) : await uyeAdi(t.ogrenci);
  await gonder(t.hoca, {
    baslik: '✅ Ödev teslim edildi',
    metin: `${kim} ödevini okudu: ${t.etiket || ''}${typeof t.puan === 'number' ? ` · ${t.puan} puan` : ''}${t.parca > 0 ? ' · sesli' : ''}`,
    veri: { tur: 'teslim', id: e.params.id, onde: 1 },
    etiket: `teslim_${e.params.id}`,
    omur: 7 * 86400,
  });
});

// ───────── Arkadaşlık (Hatim Kardeşim ile ortak hesaplar) ─────────

exports.arkadaslik = onDocumentWritten('friendRequests/{id}', async (e) => {
  const once = e.data.before.exists ? e.data.before.data() : null;
  const r = e.data.after.exists ? e.data.after.data() : null;
  if (!r) return;
  if (r.status === 'bekliyor' && (!once || once.status !== 'bekliyor')) {
    await gonder(r.toUid, {
      baslik: 'Yeni arkadaşlık isteği',
      metin: `${r.fromName || 'Bir kardeşin'} sana arkadaşlık isteği gönderdi.`,
      veri: { tur: 'arkadas', id: e.params.id },
      etiket: `arkadas_${e.params.id}`,
      omur: 7 * 86400,
    });
  } else if (once && once.status === 'bekliyor' && r.status === 'kabul') {
    await gonder(r.fromUid, {
      baslik: 'Arkadaşlık kabul edildi',
      metin: `${r.toName || 'Kardeşin'} arkadaşlık isteğini kabul etti.`,
      veri: { tur: 'arkadas', id: e.params.id, onde: 1 },
      etiket: `arkadas_${e.params.id}`,
      omur: 7 * 86400,
    });
  }
});

exports.mesaj = onDocumentCreated('friendRequests/{id}/mesajlar/{mid}', async (e) => {
  const m = e.data && e.data.data();
  if (!m) return;
  const p = await db.collection('friendRequests').doc(e.params.id).get();
  if (!p.exists) return;
  const karsi = (p.get('members') || []).find((u) => u !== m.fromUid);
  const kim = m.fromUid === p.get('fromUid') ? p.get('fromName') : p.get('toName');
  await gonder(karsi, {
    baslik: kim || 'Kardeşinden mesaj',
    metin: String(m.text || '').slice(0, 120),
    veri: { tur: 'mesaj', id: e.params.id, onde: 1 },
    etiket: `mesaj_${e.params.id}`,
    omur: 3 * 86400,
  });
});
