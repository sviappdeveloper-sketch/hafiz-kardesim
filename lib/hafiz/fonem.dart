/// Kulak'ın fonem (ses birimi) tabanlı eşleştiricisi.
///
/// Kur'an modeli (Quran-Lab zipformer_p-arabic-v3) harf değil, tecvidli ses birimleri duyar:
/// "بِسمِ للَااهِ ررَحمَاانِ…". Her mushaf kelimesinin beklenen fonem yazımı derleme sırasında
/// üretilen `assets/asr/fonem.json` dosyasındadır. Duyulan fonemler harf harf metne hizalanır;
/// kelime ancak sesleri (neredeyse) tamamen duyulunca açılır.
library;

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'arapca.dart';

class Fonem {
  Fonem._();
  static List<List<String>>? _k;
  static Future<bool>? _yukleniyor;

  static bool get hazir => _k != null;

  /// Kelime fonemlerini yükler (yoksa false: eski ses tanımaya dönülür).
  static Future<bool> yukle() => _yukleniyor ??= _yukle();

  static Future<bool> _yukle() async {
    try {
      final s = await rootBundle.loadString('assets/asr/fonem.json');
      _k = await compute(_coz, s);
      return _k!.length > 6000;
    } catch (e) {
      debugPrint('Fonem: $e');
      _k = null;
      return false;
    }
  }

  /// Testler için: veriyi doğrudan metinden yükler.
  @visibleForTesting
  static void yukleMetin(String s) {
    _k = _coz(s);
    _yukleniyor = Future.value(true);
  }

  static List<List<String>> _coz(String s) => [
        for (final a in jsonDecode(s) as List) [for (final k in a as List) sade(k as String)]
      ];

  /// [ai] ayetinin [wi]. kelimesinin (sade) fonemleri.
  static String kelime(int ai, int wi) {
    final k = _k;
    if (k == null || ai < 0 || ai >= k.length) return '';
    final a = k[ai];
    return wi >= 0 && wi < a.length ? a[wi] : '';
  }

  static final _at = RegExp('[ؙـڇ۪ۜ ]');

  /// Karşılaştırma için sade yazım: tecvid işaretleri atılır, med uzunlukları ve şeddeler
  /// (art arda aynı ses) teke indirilir. Duyulan ile beklenen aynı biçime getirilir.
  static String sade(String p) {
    final s = p
        .replaceAll(_at, '')
        .replaceAll('ں', 'ن')
        .replaceAll('۾', 'م')
        .replaceAll('ۦ', 'ي')
        .replaceAll('ۥ', 'و')
        .replaceAll('ٲ', 'ا');
    final b = StringBuffer();
    var once = -1;
    for (final c in s.codeUnits) {
      if (c != once) b.writeCharCode(c);
      once = c;
    }
    return b.toString();
  }
}

/// Hareke (fetha, damme, kesra): birbirine karışması ucuz sayılır.
bool _hareke(int c) => c == 0x64E || c == 0x64F || c == 0x650;

extension FonemEslestir on Eslestirici {
  /// Bölümün o ana kadar duyulan fonemlerini ([duyulan], bölüm başından) metne hizalar.
  /// [kesin]: okuyucu durdu (nefes) — bölüm kapanır, kararlar kesinleşir.
  /// Yeni açılan (önceden gizli olan) kelimelerin dizinleri döner.
  List<int> fonem(String duyulan, {required bool kesin}) {
    final yeni = <int>[];
    if (sesiAt) {
      sesiAt = false;
      fKok = cur;
      fOff = kesin ? 0 : Fonem.sade(duyulan).length;
      return yeni;
    }
    if (fKok > cur) fKok = cur;
    final fKokOnce = fKok;
    final tum = Fonem.sade(duyulan);
    if (fOff > tum.length) fOff = tum.length;
    final r = tum.substring(fOff);
    if (r.isEmpty || fKok >= w.length) {
      if (kesin) {
        fKok = cur;
        fOff = 0;
      }
      return yeni;
    }
    var y = fonemHizala(r, w, fKok, kesin: kesin);
    // Takılma kurtarma: uzun süredir okunduğu hâlde hiçbir kelime açılmıyorsa (bölümün başı
    // bozuk duyuldu, ya da okuyucu geride bir yeri tekrar edip ilerledi) yalnızca son söylenen
    // ~60 sese bakılır. Bu kuyruk ileride sağlamca oturursa oraya geçilir; aradaki kısa kısım
    // okunmuş sayılır. Seri (hadr) okumada nefes alınmadığı için bölüm kapanmaz; bu yüzden gerekli.
    var kuyrukBas = -1;
    // (Takılma şikâyeti üzerine daha erken: ~75 ses, eskiden 90.)
    if (!kesin && y.son <= fKok && r.length >= 75) {
      final k = r.length - 60;
      final y2 = fonemHizala(r.substring(k), w, fKok, kesin: false, kuyruk: true);
      if (y2.son > fKok) {
        y = y2;
        kuyrukBas = fOff + k;
      }
    }
    // Tekrar edilerek doğru okunan geri kelimeler: hatası düzelir.
    for (final i in y.duzelt) {
      final k = w[i];
      if (k.st == KD.hata || k.st == KD.atla) {
        k.st = KD.dogru;
        fDuzelen++;
      }
    }
    // Takip oku: ileride kelime açıldıysa son açılan kelimede, açılmış bir yer tekrar ediliyorsa
    // okuyucunun o an okuduğu (geride kalan) kelimede durur.
    if (y.son > fKok) {
      konum = y.son - 1;
    } else if (y.geri >= 0) {
      konum = y.geri;
    }
    if (y.son > fKok) {
      for (var i = fKok; i < y.son; i++) {
        final k = w[i];
        if (k.st == KD.ipucu) continue;
        if (k.st == KD.gizli) yeni.add(i);
        k.st = y.durum[i - fKok];
        k.h = y.duyulan[i - fKok];
        k.tecvid = k.st == KD.hata && i - fKok < y.tecvid.length && y.tecvid[i - fKok];
      }
      if (y.son > cur) cur = y.son;
      // Ses yolunda lafız toleransı yok: yanlış okunan kelime ayet uzun diye doğru sayılmaz
      // (ses tanımanın kaçırdığı kısa kelimeler yukarıda ayrıca ele alınır).
    }
    // Bir ayette iki hata: o ayette açılan kelimeler kapanır, okuyucu ayetin başından yeniden okur.
    final li2 = ikiHataliAyet(fKokOnce);
    if (li2 >= 0) {
      ayetiBastan(li2);
      // Bu bölümde duyulan ses yeniden hizalanmaz (yanlış okuma yeniden açmasın).
      fOff = kesin ? 0 : tum.length;
      return yeni;
    }
    if (kesin) {
      fKok = cur;
      fOff = 0;
    } else if (kuyrukBas >= 0) {
      // Kuyruktan yakalandı: açılan son kelimeden sonrası yeni bölüm gibi sürer.
      fKok = cur;
      fOff = kuyrukBas + y.rAcik;
    } else if (y.sabitKelime > fKok && y.sabitR > 0) {
      // Bölüm uzadı (nefes alınmadan okunuyor): baştaki kesinleşmiş kısım bırakılır, hizalama
      // oradan sürer. Böylece hesap kısa kalır, eski kararlar yeniden bozulmaz.
      fKok = y.sabitKelime;
      fOff += y.sabitR;
    }
    return yeni;
  }
}

class FonemYolu {
  FonemYolu(this.son, this.durum, this.duyulan, this.sabitKelime, this.sabitR, this.duzelt, [this.rAcik = 0, this.geri = -1]);
  /// Ses geride (zaten açılmış) bir yere oturduysa okuyucunun o an okuduğu kelime; yoksa -1.
  final int geri;
  /// Duyulanın açılan son kelimeye kadar işlenen kısmı (harf sayısı).
  final int rAcik;
  /// Bu kelimeye kadar (hariç) açılır.
  final int son;
  final List<int> durum;
  final List<String> duyulan;
  /// Uzun bölümde kesinleşen kısım: bu kelimeden ve duyulanın bu harfinden devam edilebilir (0: yok).
  final int sabitKelime, sabitR;
  /// Geride (zaten açılmış) olup okuyucunun tekrar ederek doğru okuduğu kelimeler: hatası düzelir.
  final List<int> duzelt;
  /// Hareke ya da med (uzatma) hatası yüzünden hatalı sayılan kelimeler (durum ile aynı sırada).
  /// Lafız toleransı bunları doğruya çevirmez.
  List<bool> tecvid = const [];
}

/// Geri bağlam: kökten önceki (okunmuş) ~160 ses. Okuyucu ayeti tekrar edince ya da geri dönüp
/// hatasını düzeltince ses buraya oturur; yeni (okunmamış) bir yer okunuyor sanılmaz.
// Uzun ayetler (Bakara) tekrar edilince de oturabilsin diye bir uzun ayet kadar.
const _geriSes = 400;

/// Duyulan sade fonemleri ([r]) [kok] kelimesinden başlayan metne hizalar (düzenleme uzaklığı).
FonemYolu fonemHizala(String r, List<Kelime> w, int kok, {required bool kesin, bool kuyruk = false}) {
  final n = r.length;
  // Hedef metin: geri bağlam + kökten itibaren kelimelerin fonemleri (sınırdaki aynı ses teke iner).
  String fon(int i) {
    var f = w[i].f;
    if (f.isEmpty) f = w[i].f = Fonem.kelime(w[i].ai, w[i].wi);
    if (f.isEmpty) f = w[i].n; // fonem yoksa (olmamalı) harfli yazım
    return f;
  }

  // Geri bağlam yalnız son okunan ayetin içindedir: ses başka (önceki) ayetlerde aranmaz.
  // (Kullanıcı: "En son hangi ayette kaldıysa ifade edilen sesi o ayet dışında arama.")
  final sonAyet = kok > 0 && kok - 1 < w.length ? w[kok - 1].li : -1;
  var g0 = kok, geri = 0;
  while (g0 > 0 && w[g0 - 1].li == sonAyet && geri + fon(g0 - 1).length <= _geriSes) {
    g0--;
    geri += fon(g0).length;
  }
  final t = StringBuffer();
  final kBas = <int>[], kSon = <int>[];
  var sonHarf = -1;
  for (var i = g0; i < w.length && i - kok < 300; i++) {
    if (i >= kok && t.length >= geri + n * 2 + 140) break;
    var f = fon(i);
    if (f.isNotEmpty && f.codeUnitAt(0) == sonHarf) f = f.substring(1);
    kBas.add(t.length);
    t.write(f);
    kSon.add(t.length);
    if (f.isNotEmpty) sonHarf = f.codeUnitAt(f.length - 1);
  }
  final ts = t.toString();
  final m = ts.length;
  final gk = kok - g0; // geri bağlamdaki kelime sayısı
  final gb = gk < kBas.length ? kBas[gk] : m; // kökün metindeki yeri
  final rc = r.codeUnits, tc = ts.codeUnits;
  // Sure başında (ya da oturum başında) okunan eûzü-besmele: baştaki ~70 ses neredeyse bedava.
  final girisSerbest = !kuyruk && (kok == 0 || (kok < w.length && w[kok].sureBasi));
  const ekle = 1.0, sil = 1.0;
  final cols = m + 1;
  final d = Float32List((n + 1) * cols);
  final g = Uint8List((n + 1) * cols); // 0 köşegen, 1 ekle (fazla duyulan), 2 sil (duyulmayan)
  // Başlangıç: geri bağlamın herhangi bir yerinden bedava; kökten ileriye atlamak ise pahalı.
  for (var j = 1; j <= m; j++) {
    d[j] = j <= gb ? 0 : (j - gb) * (kuyruk ? .08 : .5);
    g[j] = 2;
  }
  for (var i = 1; i <= n; i++) {
    final ri = rc[i - 1];
    final row = i * cols, prev = (i - 1) * cols;
    d[row] = d[prev] + (girisSerbest && i <= 70 ? .12 : ekle);
    g[row] = 1;
    for (var j = 1; j <= m; j++) {
      final tj = tc[j - 1];
      // Hareke karışması (üstün yerine esre gibi) artık neredeyse tam hata kadar pahalı.
      final deg = ri == tj ? 0.0 : (_hareke(ri) && _hareke(tj) ? .8 : 1.0);
      var en = d[prev + j - 1] + deg, yon = 0;
      final a = d[prev + j] + ekle;
      if (a < en) {
        en = a;
        yon = 1;
      }
      final b = d[row + j - 1] + (_hareke(tj) ? .5 : sil);
      if (b < en) {
        en = b;
        yon = 2;
      }
      d[row + j] = en;
      g[row + j] = yon;
    }
  }
  // Sonda kalan metin bedava: en düşük maliyetli bitiş (eşitlikte en yakın).
  var bj = 0;
  final son = n * cols;
  for (var j = 1; j <= m; j++) {
    if (d[son + j] < d[son + bj] - 1e-6) bj = j;
  }
  // Geri izleme: her hedef sesin eşleşip eşleşmediği ve karşısındaki duyulan ses.
  final esles = Float32List(m); // 1 tam, .5 hareke karışması
  final karsi = Int32List(m)..fillRange(0, m, -1);
  final ekRaw = Int32List(m + 1); // hedefin j. sesinden önce araya giren fazla duyulan sayısı
  var i = n, j = bj;
  while (i > 0 || j > 0) {
    final yn = i == 0 ? 2 : (j == 0 ? 1 : g[i * cols + j]);
    if (yn == 0) {
      karsi[j - 1] = i - 1;
      if (rc[i - 1] == tc[j - 1]) {
        esles[j - 1] = 1;
      } else if (_hareke(rc[i - 1]) && _hareke(tc[j - 1])) {
        esles[j - 1] = .25;
      }
      i--;
      j--;
    } else if (yn == 1) {
      ekRaw[j]++;
      i--;
    } else {
      j--;
    }
  }
  double toplam(int a, int b) {
    var s = 0.0;
    for (var z = a; z < b; z++) {
      s += esles[z];
    }
    return s;
  }

  String duyulanAra(int a, int b) {
    var rMin = 1 << 30, rMax = -1;
    for (var z = a; z < b; z++) {
      if (karsi[z] >= 0) {
        rMin = math.min(rMin, karsi[z]);
        rMax = math.max(rMax, karsi[z]);
      }
    }
    return rMax >= 0 ? r.substring(rMin, rMax + 1) : '';
  }

  // Geri bağlam: tekrar edilip iyi duyulan kelimelerin hatası düzelir.
  final duzelt = <int>[];
  for (var k = 0; k < gk && k < kBas.length; k++) {
    final a = kBas[k], b = kSon[k];
    if (b > bj) break;
    if (b > a && toplam(a, b) / (b - a) >= .75) duzelt.add(g0 + k);
  }
  // Tekrar: duyulanın sonu geri bağlamda (açılmış ayetlerde) kaldıysa okuyucunun o an okuduğu
  // kelime. Yalnız yeterince ses duyulup iyi eşleştiyse (gürültü takip okunu oynatmasın).
  var geriKonum = -1;
  if (bj > 0 && bj <= gb && n >= 6) {
    final bas = math.max(0, bj - n);
    final son3 = toplam(math.max(0, bj - 3), bj);
    var ekSay = 0;
    for (var z = bas; z <= bj && z <= m; z++) {
      ekSay += ekRaw[z];
    }
    // Duyulanın çoğu bu ayetin sesleriyle tutmalı (başka ayetin benzer sesleri oku oynatmasın).
    // Oran duyulanın tamamına göre: yalnız sondaki birkaç sesin tutması yetmez.
    if (son3 >= 2 && toplam(bas, bj) / n >= .7 && ekSay <= n * .25) {
      for (var k = 0; k < gk && k < kBas.length; k++) {
        if (kBas[k] < bj && bj <= kSon[k]) {
          geriKonum = g0 + k;
          break;
        }
      }
    }
  }
  // İleri: kökten itibaren kelime kelime değerlendirme.
  final kac = kBas.length;
  final durum = <int>[], duyulan = <String>[];
  final oran = <double>[];
  // Ünsüzlerin (hareke dışı seslerin) duyulma oranı: seri okumada harekeler yutulur ama
  // ünsüzler kalır; başka bir kelime okunduysa ünsüzler de tutmaz.
  final unsuz = <double>[];
  double unsuzOran(int a, int b) {
    var t = 0, ok = 0;
    for (var z = a; z < b; z++) {
      if (_hareke(tc[z])) continue;
      t++;
      if (esles[z] >= 1) ok++;
    }
    return t == 0 ? 1 : ok / t;
  }

  // Hareke ve med (uzatma) dikkati: kelimedeki hareke karışmaları ve okunmayan uzatmalar.
  // Med, kendi harekesinden sonra gelen uzun ünlüdür (ا و ي); duyulmadıysa uzatma yapılmamıştır.
  int harekeYanlis(int a, int b) {
    var t = 0;
    for (var z = a; z < b; z++) {
      if (esles[z] > 0 && esles[z] < 1) t++;
    }
    return t;
  }

  // Harf değişikliği: ünsüz bir ses başka bir ünsüz olarak duyuldu (ح yerine ه gibi).
  // (10 Aralık: kullanıcı harf değiştirerek okudu, doğru sayıldı.)
  int harfYanlis(int a, int b) {
    var t = 0;
    for (var z = a; z < b; z++) {
      if (karsi[z] < 0 || esles[z] != 0 || _hareke(tc[z]) || _hareke(rc[karsi[z]])) continue;
      // Yalnız iki yanı tutan tek harf: kayan hizalamanın (ör. yutulan komşu kelime) yanlış
      // eşleşmeleri harf hatası sayılmaz.
      final once = z == 0 || esles[z - 1] > 0;
      final sonra = z + 1 >= m || esles[z + 1] > 0;
      if (once && sonra) t++;
    }
    return t;
  }

  int medEksik(int a, int b) {
    var t = 0;
    for (var z = a + 1; z < b; z++) {
      final c = tc[z], h = tc[z - 1];
      // Üstün + elif, ötre + vav, esre + ye (cezmli vav/ye med değildir: قَوم).
      final med = (c == 0x627 && h == 0x64E) || (c == 0x648 && h == 0x64F) || (c == 0x64A && h == 0x650);
      if (med && karsi[z] < 0 && karsi[z - 1] >= 0) t++;
    }
    return t;
  }

  final tecvid = <bool>[];
  final duydu = <bool>[];
  // Kelimenin kendi sesleri arasına giren fazladan sesler: başka bir kelime söylendiyse
  // (الرحيم yerine الرحمن gibi) ortak sesler tutsa da araya giren sesler bunu gösterir.
  final ekIc = <int>[];
  int icEk(int a, int b) {
    var t = 0;
    for (var z = a + 1; z < b; z++) {
      t += ekRaw[z];
    }
    return t;
  }
  var ulasilan = gk; // tamamen geçilen kelimeler (metindeki sıra)
  for (var k = gk; k < kac; k++) {
    final a = kBas[k], b = kSon[k];
    if (b > bj) break;
    var ek = ekRaw[b];
    var rVar = false;
    for (var z = a; z < b; z++) {
      ek += ekRaw[z];
      if (karsi[z] >= 0) rVar = true;
    }
    final ie = icEk(a, b);
    ekIc.add(ie);
    oran.add(toplam(a, b) / math.max(1, b - a + ie));
    unsuz.add(unsuzOran(a, b));
    final hy = harekeYanlis(a, b);
    tecvid.add(hy >= 2 || (hy >= 1 && b - a <= 5) || medEksik(a, b) >= 1 || harfYanlis(a, b) >= 1);
    duydu.add(rVar || ek > 0);
    duyulan.add(duyulanAra(a, b));
    ulasilan = k + 1;
  }
  // Söylenmekte olan kelime: sesleri (sondaki bir-iki ses hariç) duyulduysa açılır.
  if (ulasilan < kac && ulasilan >= gk) {
    final k = ulasilan, a = kBas[k], b = kSon[k];
    final uz = b - a;
    if (bj > a && uz > 0) {
      final s = toplam(a, bj);
      final dy = duyulanAra(a, bj);
      // Vakıfta son hareke okunmaz; kelime biterken son ses gecikebilir.
      // Tarteel gibi kelime söylenirken açılsın: uzun kelimede sondaki 2-3 ses beklenmez.
      final pay = (uz <= 3 ? 0 : (uz <= 6 ? 1 : (uz <= 10 ? 2 : 3))) + (kesin ? 1 : 0);
      // Duyulan kısmında hareke karışması ya da düşen uzatma varsa erken açılmaz:
      // kelime bitince tamamı değerlendirilir (açılan kelime sonradan değişmez).
      final suphe = harekeYanlis(a, math.min(b, bj)) >= 1 ||
          medEksik(a, math.min(b, bj)) >= 1 ||
          harfYanlis(a, math.min(b, bj)) >= 1;
      if (!suphe && bj >= b - pay && s / (uz + icEk(a, math.min(b, bj))) >= (kesin ? .6 : .66) && dy.isNotEmpty) {
        final ie = icEk(a, math.min(b, bj));
        ekIc.add(ie);
        oran.add(s / (uz + ie));
        unsuz.add(unsuzOran(a, math.min(b, bj)));
        // Söylenmekte olan kelimede (sonu henüz gelmedi) hareke/med kararı verilmez.
        tecvid.add(false);
        duydu.add(true);
        duyulan.add(dy);
        ulasilan = k + 1;
      }
    }
  }
  final u = ulasilan - gk;
  for (var k = 0; k < u; k++) {
    // Doğru okunan kelime hata sayılmasın: sesin yarıdan fazlası ya da ünsüzlerin neredeyse
    // hepsi tuttuysa (model harekeyi / tecvid uzantısını farklı duydu) doğrudur.
    // (10 Aralık: yanlış okunan benzer kelime doğru görünüyordu; eşik yükseltildi.)
    final ok = oran[k] >= .7 || (oran[k] >= .55 && unsuz[k] >= .9);
    // Ünsüzleri doğru olsa da harekesi karışan ya da uzatması yapılmayan kelime hatalıdır.
    durum.add(ok && !tecvid[k] ? KD.dogru : (duydu[k] ? KD.hata : KD.atla));
  }
  // Seri (hadr) okuma: hızlı okunan kelimede model sesleri yutar. İki yanı sağlam duyulan
  // (akıcı okunan) bir kelimenin yarısına yakını duyulduysa ses tanımanın kaçırmasıdır, hata sayılmaz.
  // Başka bir kelime okunduysa benzerlik çok daha düşük kalır ve hata olarak işaretlenir.
  for (var k = 0; k < u; k++) {
    // Fazladan ses söylenmediyse (yalnız yutma): kısa kelimede ünsüzlerin yarısı, uzunda çoğu yeter.
    if (durum[k] != KD.hata || tecvid[k] || ekIc[k] > 0) continue;
    final uzun = kSon[gk + k] - kBas[gk + k] > 4;
    if (uzun ? (oran[k] < .45 || unsuz[k] < .75) : unsuz[k] < .5) continue;
    final once = k == 0 ? (gk > 0 ? 1.0 : 0.0) : oran[k - 1];
    final sonra = k + 1 < u ? oran[k + 1] : 0.0;
    if (once >= .75 && sonra >= .75) durum[k] = KD.dogru;
  }
  // Duyulmayan boşluklar: tek ve kısa bir kelime ses tanımanın kaçırmasıdır (doğru), daha uzunu atlanmıştır.
  var k = 0;
  while (k < u) {
    if (durum[k] != KD.atla) {
      k++;
      continue;
    }
    var e = k;
    while (e < u && durum[e] == KD.atla) {
      e++;
    }
    var harf = 0;
    for (var z = k; z < e; z++) {
      harf += kSon[gk + z] - kBas[gk + z];
    }
    // Seri okumada model kısa kelimeleri (و، في، من، ما) art arda yutabilir: önü ve arkası
    // sağlam duyulan en çok 3 kısa kelimelik (toplam ~10 ses) boşluk da okunmuş sayılır.
    final onceSaglam = k == 0 ? gk > 0 : durum[k - 1] == KD.dogru;
    if (e < u && ((e - k == 1 && harf <= 4) || (onceSaglam && e - k <= 2 && harf <= 7))) {
      for (var z = k; z < e; z++) {
        durum[z] = KD.dogru;
      }
    }
    // Kuyruktan yakalamada baştaki boşluk: okuyucu oradan geçti, bölümün başı bozuk duyuldu.
    // Bir ayet kadarsa okunmuş sayılır.
    if (kuyruk && k == 0 && e - k <= 15) {
      for (var z = k; z < e; z++) {
        durum[z] = KD.dogru;
      }
    }
    k = e;
  }
  var acik = u;
  // Kalite bekçisi: ileride eşleşen kısım zayıfsa (ses başka bir yere ait, ör. çok gerideki bir
  // ayet tekrar ediliyor) hiçbir şey açılmaz. İleriye atlama için daha güçlü kanıt gerekir.
  var fs = -1;
  for (var z = gb; z < bj; z++) {
    if (esles[z] > 0) {
      fs = z;
      break;
    }
  }
  if (fs < 0) {
    acik = 0;
  } else {
    final mt = toplam(fs, bj);
    final q = mt / math.max(1, bj - fs);
    final atlama = fs - gb > 12;
    // Hata olunca yalnız o ayetin içinde aranır: okunmamış yer atlanarak başka bir ayete
    // (oradaki benzer kelimelere) geçilmez. Ayet sınırını aşan ancak ses tanımanın kaçırdığı
    // birkaç kısa ses (en çok ~10) olabilir.
    var fk = gk;
    while (fk + 1 < kBas.length && kBas[fk + 1] <= fs) {
      fk++;
    }
    final inisAyet = g0 + fk < w.length ? w[g0 + fk].li : -1;
    final kokAyet = kok < w.length ? w[kok].li : -1;
    // Yalnız okunan ayetin kalanı (ses tanımanın kaçırdığı en çok ~10 ses) geçilip hemen sonraki
    // ayete inilebilir; daha uzağa hiç gidilmez.
    final baskaAyet = kok < w.length &&
        inisAyet != kokAyet &&
        (fs - gb > 10 || inisAyet > kokAyet + 1 || inisAyet < kokAyet);
    // Uzun ve güçlü eşleşmede (seri okuma) eşik biraz düşer: yutulan sesler takılma yapmasın.
    final esik = kesin ? .5 : (mt >= 24 ? .5 : .56);
    if (q < esik || baskaAyet || (atlama && (q < .75 || mt < 12))) acik = 0;
  }
  // Temkin: ara sonuçta hatalı/atlandı görünen kelimede durulur; ardından en az iki kelime
  // sağlam duyulmadıkça karar verilmez (okuyucu cümleyi bitirince ya da devam edince verilir).
  if (!kesin) {
    for (var z = 0; z < acik; z++) {
      if (durum[z] == KD.dogru) continue;
      var saglam = 0;
      for (var q = z + 1; q < acik && durum[q] == KD.dogru; q++) {
        saglam++;
      }
      // Gecikmesin diye: kelime yarıya yakın duyulduysa ardından bir sağlam kelime yeter.
      if (saglam < (oran[z] >= .4 ? 1 : 2)) {
        acik = z;
        break;
      }
    }
  }
  // Uzun bölüm: açılan kısmın sonundan en az ~40 ses geride kalan kelimeye kadar kesinleşir.
  var sabitKelime = 0, sabitR = 0;
  if (!kesin && n > 160 && acik > 2) {
    for (var z = acik - 2; z >= 0; z--) {
      var rSon = -1;
      for (var q = kBas[gk + z]; q < kSon[gk + z]; q++) {
        if (karsi[q] > rSon) rSon = karsi[q];
      }
      if (rSon >= 0 && n - (rSon + 1) >= 40) {
        sabitKelime = kok + z + 1;
        sabitR = rSon + 1;
        break;
      }
    }
  }
  var rAcik = 0;
  if (acik > 0) {
    for (var q = kBas[gk]; q < kSon[gk + acik - 1]; q++) {
      if (karsi[q] + 1 > rAcik) rAcik = karsi[q] + 1;
    }
  }
  return FonemYolu(kok + acik, durum.sublist(0, acik), duyulan.sublist(0, acik), sabitKelime, sabitR, duzelt, rAcik,
      acik > 0 ? -1 : geriKonum)
    ..tecvid = tecvid.sublist(0, math.min(acik, tecvid.length));
}
