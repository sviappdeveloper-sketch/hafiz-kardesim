import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hafiz_kardesim/hafiz/arapca.dart';
import 'package:hafiz_kardesim/hafiz/fonem.dart';
import 'package:hafiz_kardesim/hafiz/kuran.dart';

String _durum(List<Kelime> w) => w.map((k) => '.OEKH'[k.st]).join();

/// Modelin duyacağı (boşluksuz) fonem dizisi: kelimelerin ham fonemleri art arda.
late List<List<String>> _ham;

String _ses(int ai, {int bas = 0, int? son}) {
  final a = _ham[ai];
  return a.sublist(bas, son ?? a.length).join();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final dosya = File('assets/asr/fonem.json');
  final veriVar = dosya.existsSync();

  setUpAll(() async {
    if (!veriVar) return;
    await Kuran.yukle();
    final m = dosya.readAsStringSync();
    Fonem.yukleMetin(m);
    // Ham (sadeleştirilmemiş) fonemler: test için ayrıca tutulur.
    _ham = [
      for (final a in jsonDecode(m) as List) [for (final k in a as List) k as String]
    ];
  });

  List<Kelime> oturum(List<int> ayetler) =>
      kelimeler(ayetler, (ai) => Kuran.a[ai].metin, (ai) => Kuran.a[ai].n);

  /// Sesi akan model gibi parça parça (3'er ses) verir; her adımda okunmamış kelime açılmamalı.
  void oku(Eslestirici e, List<Kelime> w, String ses) {
    for (var i = 3; i < ses.length; i += 3) {
      e.fonem(ses.substring(0, i), kesin: false);
    }
    e.fonem(ses, kesin: true);
  }

  test('Fonem verisi: her ayetin kelime sayısı uygulamanınkiyle aynı', () {
    expect(_ham.length, 6236);
    var farkli = 0;
    for (var ai = 0; ai < 6236; ai++) {
      final w = oturum([ai]);
      if (w.length != _ham[ai].length) farkli++;
      if (w.any((k) => Fonem.kelime(ai, k.wi).isEmpty)) farkli++;
    }
    expect(farkli, 0);
  }, skip: !veriVar);

  test('Fâtiha akan sesle doğru okunur, okunmamış yer açılmaz', () {
    final w = oturum(Kuran.aralik(0, 6));
    final e = Eslestirici(w);
    final ayetler = [for (var ai = 0; ai <= 6; ai++) _ses(ai)];
    // Her ayet ayrı nefes.
    var acikSiniri = 0;
    for (var ai = 0; ai <= 6; ai++) {
      final s = ayetler[ai];
      for (var i = 3; i < s.length; i += 3) {
        e.fonem(s.substring(0, i), kesin: false);
        // Açılan kelime sayısı, sesi tamamen geçilen kelimelerden fazla olamaz (+1 söylenen kelime).
        expect(e.cur <= acikSiniri + _gecilen(ai, i) + 1, isTrue, reason: 'ayet $ai, $i. ses: ileri atladı');
      }
      e.fonem(s, kesin: true);
      acikSiniri += _ham[ai].length;
      expect(e.cur, acikSiniri, reason: 'ayet $ai bitti: ${_durum(w)}');
    }
    expect(_durum(w), 'O' * w.length);
  }, skip: !veriVar);

  test('Sure başında eûzü-besmele okunması sorun olmaz (Bakara 1-5)', () {
    final b = Kuran.ix(2, 1);
    final w = oturum(Kuran.aralik(b, b + 4));
    final e = Eslestirici(w);
    const euzu = 'ءَعُوذُبِللَااهِمِنَششَيطَاانِررَجِيم';
    oku(e, w, euzu + _ses(0) + _ses(b));
    for (var ai = b + 1; ai <= b + 4; ai++) {
      oku(e, w, _ses(ai));
    }
    expect(_durum(w), 'O' * w.length);
  }, skip: !veriVar);

  test('Ayet atlanınca başka ayete geçilmez; yanlış okunan kelime "hatalı" olur', () {
    final w = oturum(Kuran.aralik(0, 6));
    final e = Eslestirici(w);
    oku(e, w, _ses(0) + _ses(1));
    oku(e, w, _ses(2));
    final b3 = _ham[0].length + _ham[1].length + _ham[2].length;
    // 4. ayet (مالك يوم الدين) atlanıp 5. okunur: yalnız o ayette aranır, ileri açılmaz.
    oku(e, w, _ses(4));
    expect(e.cur, b3, reason: _durum(w));
    // Okuyucu 4. ayeti okuyunca devam edilir.
    oku(e, w, _ses(3));
    oku(e, w, _ses(4));
    final b5 = b3 + _ham[3].length + _ham[4].length;
    expect(e.cur, b5, reason: _durum(w));
    // 6. ayette ikinci kelime yerine başka bir kelime.
    oku(e, w, _ham[5][0] + 'سَمَااءَ' + _ham[5].sublist(2).join());
    final d2 = _durum(w);
    expect(d2.substring(b5, b5 + 3), 'OEO', reason: d2);
  }, skip: !veriVar);

  test('Benzer ama farklı okunan kelime doğru sayılmaz (الرحيم yerine الرحمن)', () {
    final w = oturum(Kuran.aralik(0, 6));
    final e = Eslestirici(w);
    oku(e, w, _ses(0) + _ses(1));
    final b2 = e.cur;
    final r = _ham[2];
    final ses = r[0] + r[0] + _ses(3);
    final iz = StringBuffer();
    for (var i = 3; i < ses.length; i += 3) {
      e.fonem(ses.substring(0, i), kesin: false);
      iz.writeln('$i ${_durum(w).substring(0, 14)}');
    }
    e.fonem(ses, kesin: true);
    final hs = [for (var i = 0; i < 14; i++) '$i:${w[i].st}:${w[i].h}'].join(' | ');
    expect(w[b2 + 1].st, KD.hata, reason: '${_durum(w)} ${r[0]} / ${r[1]}\n$hs\n$iz');
  }, skip: !veriVar);

  test('Uzun ayette tek kelime yanlış okununca doğru sayılmaz (Âyete\'l-kürsî)', () {
    final ai = Kuran.ix(2, 255);
    final w = oturum([ai]);
    final e = Eslestirici(w);
    final k = _ham[ai];
    // القيوم yerine العظيم okunur.
    final s = [...k];
    s[6] = k[k.length - 1];
    oku(e, w, s.join());
    expect(w[6].st, KD.hata, reason: '${_durum(w)} ${k[6]} -> ${s[6]}');
    expect(_durum(w).replaceRange(6, 7, 'O'), 'O' * w.length, reason: _durum(w));
  }, skip: !veriVar);

  test('Yâsîn: harfi değiştirilen kelime doğru sayılmaz (الحكيم yerine الهكيم)', () {
    final b = Kuran.ix(36, 1);
    final w = oturum(Kuran.aralik(b, b + 3));
    final e = Eslestirici(w);
    oku(e, w, _ses(b));
    final b2 = e.cur;
    final k = _ham[b + 1];
    final i = k.indexWhere((x) => x.contains('ح'));
    expect(i >= 0, isTrue, reason: k.join(' '));
    final s = [...k];
    s[i] = k[i].replaceFirst('ح', 'ه');
    oku(e, w, s.join() + _ses(b + 2));
    expect(w[b2 + i].st, KD.hata, reason: '${_durum(w)} ${k[i]} -> ${s[i]}');
  }, skip: !veriVar);

  test('Bir ayette iki hata olunca açılan kelimeler kapanır, ayet başına dönülür', () {
    final w = oturum(Kuran.aralik(0, 6));
    final e = Eslestirici(w);
    oku(e, w, _ses(0) + _ses(1));
    final b2 = e.cur;
    // 3. ayet... 6. ayet (اهدنا الصراط المستقيم) ilk iki kelimesi yanlış okunur.
    oku(e, w, _ses(2) + _ses(3) + _ses(4));
    final b5 = e.cur;
    expect(b5 > b2, isTrue);
    final k = _ham[5];
    oku(e, w, 'قَالُوا' + 'سَمَااءَ' + k[2]);
    expect(e.cur, b5, reason: _durum(w));
    expect(_durum(w).substring(b5), '.' * (w.length - b5), reason: _durum(w));
    expect(e.ayetSifirlama, 1);
    // Ayet doğru okununca devam edilir.
    oku(e, w, _ses(5));
    expect(e.cur, b5 + k.length, reason: _durum(w));
    expect(_durum(w).substring(b5, b5 + k.length), 'O' * k.length, reason: _durum(w));
  }, skip: !veriVar);

  test('Hareke ve uzatma: harekesi karışan ya da uzatılmayan kelime hatalı olur', () {
    final w = oturum(Kuran.aralik(0, 6));
    final e = Eslestirici(w);
    oku(e, w, _ses(0));
    final b1 = e.cur;
    // 2. ayet (الحمد لله رب العالمين): "العالمين" kelimesinin üstünleri esre okunur.
    final k = _ham[1];
    final alemin = k[3].replaceAll('َ', 'ِ');
    expect(alemin != k[3], isTrue, reason: k[3]);
    oku(e, w, k[0] + k[1] + k[2] + alemin + _ses(2));
    expect(w[b1 + 3].st, KD.hata, reason: '${_durum(w)} ${k[3]} -> $alemin');
    // 4. ayet (مالك يوم الدين): "مالك"teki uzatma (elif) hiç okunmaz.
    // Uzatmanın kısa tutulması (iki elif yerine bir) hata değildir; yalnız tamamen düşmesi.
    final r = _ham[3];
    final b3 = e.cur;
    expect(b3, b1 + _ham[1].length + _ham[2].length, reason: _durum(w));
    final kisa = r[0].replaceFirst(RegExp('َا+'), 'َ');
    expect(kisa != r[0], isTrue, reason: r[0]);
    oku(e, w, kisa + r[1] + r[2]);
    expect(w[b3].st, KD.hata, reason: '${_durum(w)} ${r[0]} -> $kisa');
  }, skip: !veriVar);

  // Ses tanıma bazı sesleri kaçırır ya da araya fazladan ses katar; bunlar hata yazdırmamalı.
  // (Bir harfin başka harf duyulması artık harf hatası sayılır: kullanıcı isteği.)
  test('Gürültülü (%4 ses kaybı/fazlası) okumada yanlış hata yazılmaz', () {
    final b = Kuran.ix(36, 1);
    final w = oturum(Kuran.aralik(b, b + 11));
    final e = Eslestirici(w);
    final r = math.Random(7);
    const harfler = 'بتثجحخدذرزسشصضطظعغفقكلمنهوي';
    for (var ai = b; ai <= b + 11; ai++) {
      final s = _ses(ai).split('').map((c) {
        final x = r.nextDouble();
        if (x < .02) return '';
        if (x < .04) return c + harfler[r.nextInt(harfler.length)];
        return c;
      }).join();
      oku(e, w, s);
    }
    final d = _durum(w);
    expect('E'.allMatches(d).length + 'K'.allMatches(d).length <= 1, isTrue, reason: d);
    expect(e.bitti, isTrue, reason: d);
  }, skip: !veriVar);

  test('Ayet tekrar edilince ileri atlanmaz; tekrarla hata düzelir', () {
    final w = oturum(Kuran.aralik(0, 6));
    final e = Eslestirici(w);
    for (var ai = 0; ai <= 2; ai++) {
      oku(e, w, _ses(ai));
    }
    final n3 = _ham[0].length + _ham[1].length + _ham[2].length;
    // Aynı ayeti yeniden okumak yeni yer açmaz.
    oku(e, w, _ses(2));
    expect(e.cur, n3, reason: _durum(w));
    // Tekrar edip devam etmek: kaldığı yerden sürer.
    oku(e, w, _ses(2) + _ses(3));
    expect(e.cur, n3 + _ham[3].length, reason: _durum(w));
    // 5. ayette ikinci kelime yanlış okunur, sonra ayet doğru tekrar edilir: hata silinir.
    final b5 = e.cur;
    oku(e, w, _ham[4][0] + 'قَالُوا' + _ham[4].sublist(2).join());
    expect(w[b5 + 1].st, KD.hata, reason: _durum(w));
    oku(e, w, _ses(4));
    expect(w[b5 + 1].st, KD.dogru, reason: _durum(w));
    oku(e, w, _ses(5));
    expect(_durum(w).substring(0, e.cur), 'O' * e.cur);
  }, skip: !veriVar);

  test('Son okunan ayet tekrar edilince takip oku o ayete döner, ileri açılmaz', () {
    final w = oturum(Kuran.aralik(0, 6));
    final e = Eslestirici(w);
    for (var ai = 0; ai <= 3; ai++) {
      oku(e, w, _ses(ai));
    }
    final cur = e.cur;
    expect(e.okunan, cur - 1);
    // Son okunan 4. ayet (ai 3) yeniden okunuyor: ok o ayetin kelimelerine gelir, okunmamış yer açılmaz.
    final bas = _ham[0].length + _ham[1].length + _ham[2].length;
    final son = bas + _ham[3].length;
    final s = _ses(3);
    for (var i = 3; i <= s.length; i += 3) {
      e.fonem(s.substring(0, i), kesin: false);
    }
    e.fonem(s, kesin: false);
    expect(e.cur, cur, reason: _durum(w));
    final k = e.okunan!;
    expect(k >= bas && k < son, isTrue, reason: 'ok $k, beklenen $bas..$son');
    // Ardından 5. ayet okununca ok yeniden ileri gelir.
    e.fonem(s, kesin: true);
    oku(e, w, _ses(4));
    expect(e.okunan, e.cur - 1);
  }, skip: !veriVar);

  test('Ses yalnız son okunan ayette aranır; daha önceki ayet tekrarı oku oynatmaz', () {
    final w = oturum(Kuran.aralik(0, 6));
    final e = Eslestirici(w);
    for (var ai = 0; ai <= 3; ai++) {
      oku(e, w, _ses(ai));
    }
    final cur = e.cur;
    final d = _durum(w);
    // 3. ayet (ai 2) okunur: son okunan ayet değil, hiçbir şey değişmez.
    oku(e, w, _ses(2));
    expect(e.cur, cur, reason: _durum(w));
    expect(_durum(w), d);
    expect(e.okunan, cur - 1);
  }, skip: !veriVar);

  test('Açılmış ayete iki kez dokununca o ayet ve sonrası kapanır, oradan yeniden okunur', () {
    final w = oturum(Kuran.aralik(0, 6));
    final e = Eslestirici(w);
    for (var ai = 0; ai <= 3; ai++) {
      oku(e, w, _ses(ai));
    }
    final bas = _ham[0].length + _ham[1].length;
    // Okuma sürerken (ara sonuç) 3. ayetin ortasındaki kelimeye dokunulur.
    final s4 = _ses(4);
    e.fonem(s4.substring(0, 6), kesin: false);
    expect(e.buradanOku(bas + 1), isTrue);
    expect(e.cur, bas);
    expect(_durum(w).substring(bas), '.' * (w.length - bas), reason: _durum(w));
    // Aynı nefeste duyulmuş olan ses yeni yer açmaz.
    e.fonem(s4, kesin: true);
    expect(e.cur, bas, reason: _durum(w));
    // Okuyucu 3. ayetten yeniden okur.
    oku(e, w, _ses(2) + _ses(3));
    expect(e.cur, bas + _ham[2].length + _ham[3].length, reason: _durum(w));
  }, skip: !veriVar);

  test('Gecikme: akan seste kelime söylenirken ya da hemen ardından açılır (Yâsîn 1-12)', () {
    final b = Kuran.ix(36, 1);
    final w = oturum(Kuran.aralik(b, b + 11));
    final e = Eslestirici(w);
    var adim = 0, geride = 0, onceki = 0;
    for (var ai = b; ai <= b + 11; ai++) {
      final s = _ses(ai);
      for (var i = 3; i < s.length; i += 3) {
        e.fonem(s.substring(0, i), kesin: false);
        final gecilen = onceki + _gecilen(ai, i);
        adim++;
        // Sesi tamamen geçilmiş kelimelerden birden fazlası hâlâ kapalıysa geride sayılır.
        if (e.cur < gecilen - 1) geride++;
      }
      e.fonem(s, kesin: true);
      onceki += _ham[ai].length;
    }
    expect(geride / adim <= .1, isTrue, reason: 'geride kalan adım: $geride / $adim');
    expect(_durum(w), 'O' * w.length);
  }, skip: !veriVar);

  test('Başka bir yerden okunan ayet okunmamış yeri açmaz', () {
    final b = Kuran.ix(2, 1);
    final w = oturum(Kuran.aralik(b, b + 4));
    final e = Eslestirici(w);
    oku(e, w, _ses(b));
    final c = e.cur;
    oku(e, w, _ses(Kuran.ix(1, 2))); // Fâtiha 2 okunuyor
    expect(e.cur, c, reason: _durum(w));
  }, skip: !veriVar);

  test('Seri (hadr) okuma: nefes almadan, yutulan harekeler ve kısa kelimelerle hata yazılmaz', () {
    final b = Kuran.ix(36, 1);
    final w = oturum(Kuran.aralik(b, b + 11));
    final e = Eslestirici(w);
    final r = math.Random(11);
    const hareke = 'َُِ';
    // Üçer ayet tek nefeste; harekelerin %25'i yutulur, her ayette kısa bir kelime hiç duyulmaz.
    for (var ai = b; ai <= b + 11; ai += 3) {
      final buf = StringBuffer();
      for (var a = ai; a < ai + 3 && a <= b + 11; a++) {
        final kel = _ham[a];
        final kisa = [for (var k = 1; k < kel.length - 1; k++) if (Fonem.sade(kel[k]).length <= 4) k];
        final yut = kisa.isEmpty ? -1 : kisa[r.nextInt(kisa.length)];
        for (var k = 0; k < kel.length; k++) {
          if (k == yut) continue;
          buf.write(kel[k].split('').where((c) => !(hareke.contains(c) && r.nextDouble() < .25)).join());
        }
      }
      oku(e, w, buf.toString());
    }
    final d = _durum(w);
    final hs = [for (var i = 0; i < w.length; i++) if (d[i] == 'E') '$i:${w[i].f}=>${w[i].h} (${w[i - 1].f}|${w[i + 1].f})'].join('\n');
    expect('E'.allMatches(d).length + 'K'.allMatches(d).length <= 1, isTrue, reason: '$d\n$hs');
    expect(e.bitti, isTrue, reason: d);
  }, skip: !veriVar);

  test('Bozuk duyulan bölümden sonra takılmadan devam edilir (kuyruktan yakalama)', () {
    final b = Kuran.ix(2, 1);
    final w = oturum(Kuran.aralik(b, b + 6));
    final e = Eslestirici(w);
    oku(e, w, _ses(b) + _ses(b + 1));
    final r = math.Random(3);
    const harfler = 'بتثجحخدذرزسشصضطظعغفقكلمنهوي';
    final cop = List.generate(70, (_) => harfler[r.nextInt(harfler.length)]).join();
    final ses = cop + _ses(b + 2) + _ses(b + 3) + _ses(b + 4);
    // Nefes yok: hepsi ara sonuç. Sonda 4. ayet bitmiş olmalı (okunmamış yer açılmadan).
    for (var i = 3; i <= ses.length; i += 3) {
      e.fonem(ses.substring(0, i), kesin: false);
    }
    e.fonem(ses, kesin: false);
    final n4 = [for (var a = b; a <= b + 3; a++) _ham[a].length].reduce((x, y) => x + y);
    final n5 = n4 + _ham[b + 4].length;
    expect(e.cur >= n4, isTrue, reason: _durum(w));
    expect(e.cur <= n5, isTrue, reason: _durum(w));
  }, skip: !veriVar);
}

int _gecilen(int ai, int i) {
  var t = 0, k = 0;
  for (final x in _ham[ai]) {
    t += x.length;
    if (t <= i) k++;
  }
  return k;
}
