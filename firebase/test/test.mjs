// Güvenlik kuralı testleri: kurallar Firebase'e yüklenmeden önce GitHub Actions'ta çalışır.
// Bir test bile başarısız olursa kurallar yayınlanmaz.
import { initializeTestEnvironment, assertSucceeds, assertFails } from '@firebase/rules-unit-testing';
import { doc, setDoc, updateDoc, getDoc, deleteDoc, serverTimestamp, collection, addDoc, getDocs, writeBatch, Timestamp, deleteField, arrayUnion, arrayRemove, increment } from 'firebase/firestore';
import { readFileSync } from 'fs';

const env = await initializeTestEnvironment({ projectId: 'hatim-test', firestore: { rules: readFileSync('../firestore.rules', 'utf8'), host: '127.0.0.1', port: 8080 } });
const ctx = uid => env.authenticatedContext(uid, { email: uid.toLowerCase() + '@x.com', email_verified: true, firebase: { sign_in_provider: 'password' } }).firestore();
const pair = (a, b) => (a < b ? `${a}_${b}` : `${b}_${a}`);
let ok = 0, bad = 0;
async function t(name, should, fn) {
  try { await (should ? assertSucceeds(fn()) : assertFails(fn())); ok++; console.log('OK   ', name); }
  catch (e) { bad++; console.log(`::error title=kural::${name} (${should ? 'izin verilmeliydi' : 'engellenmeliydi'}) ${String(e.message || e).slice(0, 200)}`); }
}

// Profiller: A, B, X (saldırgan), Y (saldırganın ikinci hesabı) bey; K1, K2 hanım
await env.withSecurityRulesDisabled(async c => {
  const db = c.firestore();
  for (const [u, g] of [['A', 'erkek'], ['B', 'erkek'], ['X', 'erkek'], ['Y', 'erkek'], ['K1', 'kadin'], ['K2', 'kadin'], ['N', '']])
    await setDoc(doc(db, 'users', u), { name: u, gender: g });
});
const A = ctx('A'), B = ctx('B'), X = ctx('X'), Y = ctx('Y'), K1 = ctx('K1'), K2 = ctx('K2'), N = ctx('N');

// ---------- Arkadaşlık ----------
const req = (from, to, extra = {}) => ({ fromUid: from, fromName: from, toUid: to, toName: to, members: [from, to], status: 'bekliyor', createdAt: serverTimestamp(), ...extra });
await t('normal arkadaşlık isteği', true, () => setDoc(doc(A, 'friendRequests', pair('A', 'B')), req('A', 'B')));
await t('istek kabul', true, () => updateDoc(doc(B, 'friendRequests', pair('A', 'B')), { status: 'kabul', respondedAt: serverTimestamp() }));
await t('başkasını habersiz arkadaş yapma (members içine kurban)', false,
  () => setDoc(doc(X, 'friendRequests', pair('X', 'Y')), req('X', 'Y', { members: ['X', 'A'] })));
await t('yanlış belge kimliği', false, () => setDoc(doc(X, 'friendRequests', 'X_sahte'), req('X', 'Y')));
await t('kendine istek', false, () => setDoc(doc(X, 'friendRequests', pair('X', 'X')), req('X', 'X')));
await t('3 kişilik members', false, () => setDoc(doc(X, 'friendRequests', pair('X', 'Y')), req('X', 'Y', { members: ['X', 'Y', 'A'] })));
await t('X→Y normal istek', true, () => setDoc(doc(X, 'friendRequests', pair('X', 'Y')), req('X', 'Y')));
await t('Y reddeder', true, () => updateDoc(doc(Y, 'friendRequests', pair('X', 'Y')), { status: 'red', respondedAt: serverTimestamp() }));
await t('reddedilen isteği başka kişiye çevirme', false,
  () => setDoc(doc(X, 'friendRequests', pair('X', 'Y')), req('X', 'A', { members: ['X', 'A'] })));
await t('reddedilen isteği yeniden gönderme', true, () => setDoc(doc(X, 'friendRequests', pair('X', 'Y')), req('X', 'Y')));
await t('istek okuma (taraf)', true, () => getDoc(doc(Y, 'friendRequests', pair('X', 'Y'))));
await t('istek okuma (yabancı)', false, () => getDoc(doc(A, 'friendRequests', pair('X', 'Y'))));
await t('istek geri çekme', true, () => deleteDoc(doc(X, 'friendRequests', pair('X', 'Y'))));

// ---------- Arkadaş mesajları (yalnızca hazır cümleler) ----------
const msgs = (db, a, b) => collection(db, 'friendRequests', pair(a, b), 'mesajlar');
const msg = (from, text, extra = {}) => ({ fromUid: from, text, createdAt: serverTimestamp(), ...extra });
await t('arkadaşa hazır mesaj', true, () => addDoc(msgs(A, 'A', 'B'), msg('A', 'Allah kabul etsin')));
await t('arkadaşa emoji', true, () => addDoc(msgs(B, 'A', 'B'), msg('B', '🤲')));
await t('serbest yazı', false, () => addDoc(msgs(A, 'A', 'B'), msg('A', 'merhaba numaranı verir misin')));
await t('başkası adına mesaj', false, () => addDoc(msgs(A, 'A', 'B'), msg('B', 'Maşallah')));
await t('fazladan alan', false, () => addDoc(msgs(A, 'A', 'B'), msg('A', 'Maşallah', { link: 'x' })));
await t('mesajları okuma (taraf)', true, () => getDocs(msgs(B, 'A', 'B')));
await t('mesajları okuma (yabancı)', false, () => getDocs(msgs(X, 'A', 'B')));
await t('yabancı araya mesaj', false, () => addDoc(msgs(X, 'A', 'B'), msg('X', 'Maşallah')));
await t('arkadaş olmayana mesaj (bekleyen istek)', false, async () => {
  await env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), 'friendRequests', pair('A', 'K1')), req('A', 'K1')));
  return addDoc(msgs(A, 'A', 'K1'), msg('A', 'Maşallah'));
});

// ---------- Hoca–öğrenci ----------
const bag = (hoca, ogr, isteyen) => ({ hoca, ogrenci: ogr, uyeler: [hoca, ogr], adlar: { [hoca]: hoca, [ogr]: ogr }, isteyen, durum: 'bekliyor', olusturma: serverTimestamp() });
await t('bey–bey hoca isteği', true, () => setDoc(doc(A, 'hafizBag', 'A_B'), bag('A', 'B', 'A')));
await t('hanım–hanım hoca isteği', true, () => setDoc(doc(K1, 'hafizBag', 'K1_K2'), bag('K1', 'K2', 'K1')));
await t('bey→hanım hoca isteği', false, () => setDoc(doc(A, 'hafizBag', 'A_K1'), bag('A', 'K1', 'A')));
await t('hanım→bey öğrenci isteği', false, () => setDoc(doc(K1, 'hafizBag', 'X_K1'), bag('X', 'K1', 'K1')));
await t('cinsiyeti seçilmemiş üye', false, () => setDoc(doc(N, 'hafizBag', 'N_B'), bag('N', 'B', 'N')));
await t('bey–bey kabul', true, () => updateDoc(doc(B, 'hafizBag', 'A_B'), { durum: 'kabul', cevap: serverTimestamp() }));
await t('hoca ödev verir', true, () => updateDoc(doc(A, 'hafizBag', 'A_B'), { odev: { p: '1-7', etiket: 'Fatiha', not: '' } }));
await t('canlı ders bey–bey', true, () => setDoc(doc(A, 'hafizCanli', 'c1'), { hoca: 'A', ogrenci: 'B', uyeler: ['A', 'B'], baslatan: 'A', durum: 'davet' }));
// Kurallar eklenmeden önce kurulmuş karışık bir bağ: yeniden gönderme ve canlı ders engellenir
await env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), 'hafizBag', 'A_K2'), { ...bag('A', 'K2', 'A'), durum: 'kabul' }));
await t('eski karışık bağda canlı ders', false, () => setDoc(doc(A, 'hafizCanli', 'c2'), { hoca: 'A', ogrenci: 'K2', uyeler: ['A', 'K2'], baslatan: 'A', durum: 'davet' }));

// ---------- Bildirim anahtarları ----------
await t('kendi bildirim anahtarını yazar', true, () => setDoc(doc(A, 'pushTokens', 'A'), { hafiz: { tokA1: serverTimestamp() } }, { merge: true }));
await t('başkasının anahtarını yazamaz', false, () => setDoc(doc(X, 'pushTokens', 'A'), { hafiz: { tokX: serverTimestamp() } }, { merge: true }));
await t('anahtarları kimse okuyamaz (sahibi de)', false, () => getDoc(doc(A, 'pushTokens', 'A')));
await t('fazladan alan yazılamaz', false, () => setDoc(doc(A, 'pushTokens', 'A'), { hafiz: {}, x: 1 }, { merge: true }));
await t('kendi anahtar belgesini siler', true, () => deleteDoc(doc(A, 'pushTokens', 'A')));

// ---------- Kullanıcı adı (@nick) ----------
const claim = (db, uid, nick, old) => {
  const b = writeBatch(db);
  b.set(doc(db, 'nicks', nick), { uid, at: serverTimestamp() });
  if (old) b.delete(doc(db, 'nicks', old));
  b.update(doc(db, 'users', uid), { nick });
  return b.commit();
};
await t('kullanıcı adı alma', true, () => claim(A, 'A', 'ali_a'));
await t('alınmış adı başkası alamaz', false, () => claim(X, 'X', 'ali_a'));
await t('ad belgesi olmadan profile ad yazılamaz', false, () => updateDoc(doc(X, 'users', 'X'), { nick: 'sahte_ad' }));
await t('geçersiz ad (büyük harf / boşluk)', false, () => claim(X, 'X', 'Ali Veli'));
await t('başkası adına ad belgesi', false, () => setDoc(doc(X, 'nicks', 'kurban'), { uid: 'A', at: serverTimestamp() }));
await t('adı değiştirme (eski ad boşa çıkar)', true, () => claim(A, 'A', 'ali.a2', 'ali_a'));
await t('boşa çıkan adı başkası alabilir', true, () => claim(X, 'X', 'ali_a'));
await t('başkasının ad belgesini silme', false, () => deleteDoc(doc(X, 'nicks', 'ali.a2')));
await t('oturumsuz ad sorgulama (tek belge)', true, () => getDoc(doc(env.unauthenticatedContext().firestore(), 'nicks', 'ali.a2')));
await t('adları liste hâlinde okuma', false, () => getDocs(collection(B, 'nicks')));
await t('profilde adı silme', false, () => updateDoc(doc(A, 'users', 'A'), { nick: '' }));

// ---------- Grup: gizleme, yardımcı, hatırlatma, süre ----------
const now = Date.now(), gun = 86400000;
await env.withSecurityRulesDisabled(async c => {
  const db = c.firestore();
  await setDoc(doc(db, 'groups', 'G1'), {
    name: 'G1', description: '', code: 'ABC123', creatorId: 'A', creatorName: 'A', genderType: 'karma', durationDays: 7,
    status: 'toplaniyor', memberIds: ['A', 'B', 'X'], memberNames: { A: 'A', B: 'B', X: 'X' }, juzCounts: { X: 1 },
    takenCount: 1, doneCount: 0, hatimCount: 0, locked: false, joinRequests: {},
    startAt: Timestamp.fromMillis(now), endAt: Timestamp.fromMillis(now + 7 * gun),
  });
  await setDoc(doc(db, 'juz', 'G1_1'), { number: 1, groupId: 'G1', groupName: 'G1', uid: 'X', userName: 'X', status: 'alindi', endAt: Timestamp.fromMillis(now + 7 * gun) });
});
const reminder = (uid, text) => ({ reminder: { text, byUid: uid, byName: uid, at: Timestamp.now() } });
await t('kurucu yardımcı seçer', true, () => updateDoc(doc(A, 'groups', 'G1'), { helpers: ['B'] }));
await t('üye kendini yardımcı yapamaz', false, () => updateDoc(doc(X, 'groups', 'G1'), { helpers: ['B', 'X'] }));
await t('üç yardımcı olamaz', false, () => updateDoc(doc(A, 'groups', 'G1'), { helpers: ['B', 'X', 'K1'] }));
await t('üye olmayan yardımcı olamaz', false, () => updateDoc(doc(A, 'groups', 'G1'), { helpers: ['B', 'Y'] }));
await t('yardımcı süreyi değiştirir', true, () => updateDoc(doc(B, 'groups', 'G1'), { durationDays: 10, endAt: Timestamp.fromMillis(now + 10 * gun) }));
await t('süre 60 günü aşamaz', false, () => updateDoc(doc(A, 'groups', 'G1'), { durationDays: 90, endAt: Timestamp.fromMillis(now + 90 * gun) }));
await t('sıradan üye süreyi değiştiremez', false, () => updateDoc(doc(X, 'groups', 'G1'), { durationDays: 20, endAt: Timestamp.fromMillis(now + 20 * gun) }));
await t('yardımcı grubu gizleyemez', false, () => updateDoc(doc(B, 'groups', 'G1'), { hidden: true }));
await t('kurucu grubu gizler', true, () => updateDoc(doc(A, 'groups', 'G1'), { hidden: true }));
await t('yardımcı hatırlatma gönderir', true, () => updateDoc(doc(B, 'groups', 'G1'), reminder('B', 'Cüzlerimizi okuyalım')));
await t('sıradan üye hatırlatma gönderemez', false, () => updateDoc(doc(X, 'groups', 'G1'), reminder('X', 'Merhaba')));
await t('başkası adına hatırlatma', false, () => updateDoc(doc(B, 'groups', 'G1'), reminder('A', 'Merhaba')));
await t('300 harften uzun hatırlatma', false, () => updateDoc(doc(B, 'groups', 'G1'), reminder('B', 'x'.repeat(301))));
await t('kurucu cüzün son gününü yeni bitişe çeker', true, () => updateDoc(doc(A, 'juz', 'G1_1'), { endAt: Timestamp.fromMillis(now + 10 * gun), updatedAt: serverTimestamp() }));
await t('cüz son günü hatim bitişini aşamaz', false, () => updateDoc(doc(A, 'juz', 'G1_1'), { endAt: Timestamp.fromMillis(now + 30 * gun) }));
await t('cüz sahibi son günü uzatamaz', false, () => updateDoc(doc(X, 'juz', 'G1_1'), { endAt: Timestamp.fromMillis(now + 9 * gun) }));
await t('kurucu yardımcının süre iznini kapatır', true, () => updateDoc(doc(A, 'groups', 'G1'), { helperDuration: false }));
await t('izni kapalı yardımcı süreyi değiştiremez', false, () => updateDoc(doc(B, 'groups', 'G1'), { durationDays: 12, endAt: Timestamp.fromMillis(now + 12 * gun) }));
await t('yardımcı izni kendisi açamaz', false, () => updateDoc(doc(B, 'groups', 'G1'), { helperDuration: true }));
await t('yardımcı gruptan ayrılır', true, () => updateDoc(doc(B, 'groups', 'G1'), { memberIds: arrayRemove('B'), [`memberNames.B`]: deleteField(), helpers: arrayRemove('B') }));
await t('eski sürüm: üye yardımcı alanına dokunmadan ayrılır', true, () => updateDoc(doc(X, 'groups', 'G1'), { memberIds: arrayRemove('X'), [`memberNames.X`]: deleteField() }));

// ---------- Yasin ----------
const yasin = (extra = {}) => ({
  title: 'Babamızın ruhuna', note: '', creatorId: 'A', creatorName: 'A', target: 5, durationDays: 3,
  takenCount: 0, doneCount: 0, status: 'acik', takerIds: [], takers: {},
  createdAt: Timestamp.fromMillis(now), endAt: Timestamp.fromMillis(now + 3 * gun), ...extra,
});
const al = (uid, alinan, okunan, d) => ({ takerIds: arrayUnion(uid), [`takers.${uid}`]: { name: uid, alinan, okunan }, ...d });
await t('Yasin etkinliği oluşturma', true, () => setDoc(doc(A, 'yasin', 'Y1'), yasin()));
await t('7 günden uzun Yasin etkinliği', false, () => setDoc(doc(A, 'yasin', 'Y2'), yasin({ durationDays: 10, endAt: Timestamp.fromMillis(now + 10 * gun) })));
await t('başkası adına Yasin etkinliği', false, () => setDoc(doc(X, 'yasin', 'Y3'), yasin()));
await t('Yasin alma (3 tane)', true, () => updateDoc(doc(B, 'yasin', 'Y1'), al('B', 3, 0, { takenCount: increment(3) })));
await t('hedeften fazla Yasin alma', false, () => updateDoc(doc(X, 'yasin', 'Y1'), al('X', 3, 0, { takenCount: increment(3) })));
await t('sayaç tutmayan Yasin alma', false, () => updateDoc(doc(X, 'yasin', 'Y1'), al('X', 1, 0, { takenCount: increment(2) })));
await t('başkasının satırını değiştirme', false, () => updateDoc(doc(X, 'yasin', 'Y1'), { [`takers.B`]: { name: 'B', alinan: 0, okunan: 0 }, takenCount: increment(-3) }));
await t('Yasin okundu (Bitirdim)', true, () => updateDoc(doc(B, 'yasin', 'Y1'), al('B', 3, 1, { doneCount: increment(1) })));
await t('aynı anda iki Yasin okundu sayma', false, () => updateDoc(doc(B, 'yasin', 'Y1'), al('B', 3, 3, { doneCount: increment(2) })));
await t('almadığından fazla okuma', false, () => updateDoc(doc(X, 'yasin', 'Y1'), al('X', 0, 1, { doneCount: increment(1) })));
await t('okunmayanları bırakma', true, () => updateDoc(doc(B, 'yasin', 'Y1'), al('B', 1, 1, { takenCount: increment(-2) })));
await t('etkinliği açan kapatır', true, () => updateDoc(doc(A, 'yasin', 'Y1'), { status: 'kapandi' }));
await t('kapalı etkinlikten Yasin alma', false, () => updateDoc(doc(X, 'yasin', 'Y1'), al('X', 1, 0, { takenCount: increment(1) })));
await env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), 'yasin', 'Y9'), yasin({ endAt: Timestamp.fromMillis(now - gun) })));
await t('süresi dolmuş etkinlikten Yasin alma', false, () => updateDoc(doc(B, 'yasin', 'Y9'), al('B', 1, 0, { takenCount: increment(1) })));
await t('başkasının etkinliğini silme', false, () => deleteDoc(doc(X, 'yasin', 'Y9')));
await t('kendi etkinliğini silme', true, () => deleteDoc(doc(A, 'yasin', 'Y9')));

// ---------- Hafız Kardeşim duyuruları ----------
const ADM = env.authenticatedContext('ADM', { email: 'sviapp.developer@gmail.com', email_verified: true, firebase: { sign_in_provider: 'password' } }).firestore();
await t('yönetici Hafız duyurusu yazar', true, () => setDoc(doc(ADM, 'hafizDuyurular', 'D1'), { text: 'Selam', at: serverTimestamp(), by: 'ADM', hedef: 'program' }));
await t('üye Hafız duyurusu okur', true, () => getDoc(doc(A, 'hafizDuyurular', 'D1')));
await t('üye Hafız duyurusu yazamaz', false, () => setDoc(doc(X, 'hafizDuyurular', 'D2'), { text: 'x', at: serverTimestamp(), by: 'X' }));
await t('yönetici başkası adına duyuru yazamaz', false, () => setDoc(doc(ADM, 'hafizDuyurular', 'D3'), { text: 'x', at: serverTimestamp(), by: 'A' }));
await t('yönetici ilgili yeri değiştirir', true, () => updateDoc(doc(ADM, 'hafizDuyurular', 'D1'), { hedef: 'ezber' }));
await t('yönetici duyuru metnini sonradan değiştiremez', false, () => updateDoc(doc(ADM, 'hafizDuyurular', 'D1'), { text: 'başka' }));
await t('üye duyuru silemez', false, () => deleteDoc(doc(X, 'hafizDuyurular', 'D1')));
await t('yönetici duyuru siler', true, () => deleteDoc(doc(ADM, 'hafizDuyurular', 'D1')));

// ---------- Hafız Kardeşim hocalık: hoca listesi, gözcü, takdir, sınıf ----------
await env.withSecurityRulesDisabled(async c => {
  const db = c.firestore();
  for (const [u, g, r] of [['H1', 'erkek', 'hafiz'], ['H2', 'erkek', 'hafiz'], ['T1', 'erkek', 'talebe'], ['T2', 'erkek', ''], ['HK', 'kadin', 'hafiz']])
    await setDoc(doc(db, 'users', u), { name: u, gender: g, hafizRol: r });
  await setDoc(doc(db, 'hafizBag', 'H1_T1'), { hoca: 'H1', ogrenci: 'T1', uyeler: ['H1', 'T1'], isteyen: 'T1', durum: 'kabul' });
});
const H1 = ctx('H1'), H2 = ctx('H2'), T1 = ctx('T1'), T2 = ctx('T2'), HK = ctx('HK');
const hoca = (ad, g, extra = {}) => ({ ad, gender: g, ders: true, takip: false, sayi: 0, gozcu: false, tanitim: '', at: serverTimestamp(), ...extra });
await t('hafız ders vermeye hazırım der', true, () => setDoc(doc(H1, 'hafizHocalar', 'H1'), hoca('H1', 'erkek')));
await t('hafız olmayan hoca listesine giremez', false, () => setDoc(doc(T1, 'hafizHocalar', 'T1'), hoca('T1', 'erkek')));
await t('başka cinsiyetle listeye giremez', false, () => setDoc(doc(HK, 'hafizHocalar', 'HK'), hoca('HK', 'erkek')));
await t('onaysız gözcü rozeti takamaz', false, () => setDoc(doc(H1, 'hafizHocalar', 'H1'), hoca('H1', 'erkek', { gozcu: true })));
await t('bey talebe bey hocayı görür', true, () => getDoc(doc(T1, 'hafizHocalar', 'H1')));
await t('hanım bey hocayı göremez', false, () => getDoc(doc(HK, 'hafizHocalar', 'H1')));
await t('kendi gözcülüğünü onaylayamaz', false, () => updateDoc(doc(H2, 'users', 'H2'), { hafizGozcu: 'onayli' }));
await t('gözcülük isteği gönderir', true, () => updateDoc(doc(H2, 'users', 'H2'), { hafizGozcu: 'istek' }));
await t('yönetici gözcü onaylar', true, () => updateDoc(doc(ADM, 'users', 'H2'), { hafizGozcu: 'onayli' }));
await env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), 'app', 'hafizAyar'), { gozcuOnayi: true }));
await t('onay açıkken gözcü olmayan hazır olamaz', false, () => updateDoc(doc(H1, 'hafizHocalar', 'H1'), { takip: true }));
await t('onay açıkken gözcü hazır olur', true, () => setDoc(doc(H2, 'hafizHocalar', 'H2'), hoca('H2', 'erkek', { gozcu: true })));
await env.withSecurityRulesDisabled(c => setDoc(doc(c.firestore(), 'app', 'hafizAyar'), { gozcuOnayi: false }));
await t('talebe hocasına takdir verir', true, () => setDoc(doc(T1, 'hafizHocalar', 'H1', 'takdir', 'T1'), { puan: 5, at: serverTimestamp() }));
await t('bağı olmayan takdir veremez', false, () => setDoc(doc(T2, 'hafizHocalar', 'H1', 'takdir', 'T2'), { puan: 5, at: serverTimestamp() }));
await t('takdir 1-5 arası', false, () => setDoc(doc(T1, 'hafizHocalar', 'H1', 'takdir', 'T1'), { puan: 9, at: serverTimestamp() }));
const sinif = { hoca: 'H1', ad: 'Sabah sınıfı', ogrenciler: [], yardimcilar: [], uyeler: ['H1'], adlar: { H1: 'H1' }, olusturma: serverTimestamp() };
await t('hoca sınıf açar', true, () => setDoc(doc(H1, 'hafizSinif', 'S1'), sinif));
await t('başkası adına sınıf açılamaz', false, () => setDoc(doc(T2, 'hafizSinif', 'S2'), { ...sinif, uyeler: ['T2'] }));
await t('hoca öğrencisini sınıfa ekler', true, () => updateDoc(doc(H1, 'hafizSinif', 'S1'), { ogrenciler: ['T1'], uyeler: ['H1', 'T1'], eklenen: 'T1' }));
await t('bağı olmayanı sınıfa ekleyemez', false, () => updateDoc(doc(H1, 'hafizSinif', 'S1'), { ogrenciler: ['T1', 'T2'], uyeler: ['H1', 'T1', 'T2'], eklenen: 'T2' }));
await t('başka cinsiyetten yardımcı atanamaz', false, () => updateDoc(doc(H1, 'hafizSinif', 'S1'), { yardimcilar: ['HK'], uyeler: ['H1', 'T1', 'HK'], eklenen: 'HK' }));
await t('hoca yardımcı atar', true, () => updateDoc(doc(H1, 'hafizSinif', 'S1'), { yardimcilar: ['H2'], uyeler: ['H1', 'T1', 'H2'], eklenen: 'H2' }));
const odev = { p: [1, 7], etiket: 'Fâtiha', not: '', ts: Timestamp.now(), sinif: 'S1', veren: 'H2' };
await t('yardımcı sınıf ödevi verir', true, () => updateDoc(doc(H2, 'hafizSinif', 'S1'), { odev }));
await t('yardımcı öğrencinin bağına sınıf ödevi yazar', true, () => updateDoc(doc(H2, 'hafizBag', 'H1_T1'), { odev }));
await t('yabancı bağa ödev yazamaz', false, () => updateDoc(doc(T2, 'hafizBag', 'H1_T1'), { odev: { ...odev, veren: 'T2' } }));
await t('yardımcı sınıfa kimseyi ekleyemez', false, () => updateDoc(doc(H2, 'hafizSinif', 'S1'), { ogrenciler: ['T1', 'T2'], uyeler: ['H1', 'T1', 'H2', 'T2'], eklenen: 'T2' }));
const not = (ogr, veren) => ({ ogrenci: ogr, veren, verenAd: veren, derece: 'pekiyi', metin: 'Maşallah', ts: serverTimestamp() });
await t('yardımcı not verir', true, () => setDoc(doc(H2, 'hafizSinif', 'S1', 'notlar', 'N1'), not('T1', 'H2')));
await t('sınıfta olmayana not verilemez', false, () => setDoc(doc(H1, 'hafizSinif', 'S1', 'notlar', 'N2'), not('T2', 'H1')));
await t('öğrenci kendi notunu görür', true, () => getDoc(doc(T1, 'hafizSinif', 'S1', 'notlar', 'N1')));
await t('öğrenci not veremez', false, () => setDoc(doc(T1, 'hafizSinif', 'S1', 'notlar', 'N3'), not('T1', 'T1')));
await t('öğrenci sınıftan ayrılır', true, () => updateDoc(doc(T1, 'hafizSinif', 'S1'), { ogrenciler: [], uyeler: ['H1', 'H2'] }));

await env.cleanup();
console.log(`\n${ok} geçti, ${bad} başarısız`);
process.exit(bad ? 1 : 0);
