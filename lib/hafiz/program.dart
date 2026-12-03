import 'kayit.dart';
import 'kuran.dart';

/// Hafızlık Programı: Sabak – Sabki – Manzil usulü.
///
/// * Sabak: her gün yeni ders (yarım sayfadan 3 sayfaya kadar).
/// * Sabki: yeni dersten hemen önceki son sayfaların yakın tekrarı.
/// * Manzil: daha eski ezberlerin dönüşümlü tekrarı (her gün kaldığı yerden devam eder).
///
/// Birim = yarım Medine mushafı sayfası. Program, Kayit dosyasında ('prog') tutulur;
/// böylece telefondaki yedekle ve Google Drive yedeğiyle birlikte korunur.
class Program {
  Program._();

  static Map<String, dynamic> get _p => Kayit.i.prog;
  static bool get kurulu => _p.isNotEmpty;

  /// 'bastan' (Fâtiha'dan) ya da 'sondan' (30. cüzden geriye).
  static String get yon => (_p['yon'] ?? 'bastan') as String;
  static int get sabakBirim => (_p['sb'] ?? 2) as int; // yarım sayfa birimi
  static int get sabkiSayfa => (_p['sk'] ?? 10) as int;
  static int get manzilSayfa => (_p['mz'] ?? 10) as int;
  static int get ilerleme => (_p['il'] ?? 0) as int; // ezberlenmiş birim sayısı
  static int get _mp => (_p['mp'] ?? 0) as int;

  // ---------------- birimler ----------------
  static List<List<int>>? _birimCache;
  static String _birimYon = '';

  /// Yön sırasına göre yarım sayfa birimleri (her biri ayet dizinleri listesi).
  static List<List<int>> get birimler {
    if (_birimCache != null && _birimYon == yon) return _birimCache!;
    _birimYon = yon;
    // (cüz, sayfa) grupları mushaf sırasıyla.
    final gruplar = <List<int>>[];
    final cuzler = <int>[];
    var anahtar = '';
    for (var i = 0; i < Kuran.a.length; i++) {
      final a = Kuran.a[i];
      final k = '${a.cuz}-${a.sayfa}';
      if (k != anahtar) {
        anahtar = k;
        gruplar.add([]);
        cuzler.add(a.cuz);
      }
      gruplar.last.add(i);
    }
    final sira = List<int>.generate(gruplar.length, (i) => i);
    if (yon == 'sondan') {
      sira.sort((x, y) {
        final c = cuzler[y].compareTo(cuzler[x]);
        return c != 0 ? c : x.compareTo(y);
      });
    }
    final out = <List<int>>[];
    for (final gi in sira) {
      final g = gruplar[gi];
      if (g.length < 2) {
        out.add(g);
        continue;
      }
      // Sayfayı yazı uzunluğuna göre ikiye böl.
      var top = 0;
      for (final i in g) {
        top += Kuran.a[i].metin.length;
      }
      var acc = 0, kes = g.length - 1;
      for (var j = 0; j < g.length - 1; j++) {
        acc += Kuran.a[g[j]].metin.length;
        if (acc * 2 >= top) {
          kes = j + 1;
          break;
        }
      }
      out.add(g.sublist(0, kes));
      out.add(g.sublist(kes));
    }
    return _birimCache = out;
  }

  static int get toplam => birimler.length;

  /// Birimlerden ayet listesi (mushaf sırasına dizilmiş).
  static List<int> ayetler(Iterable<int> birimIdx) {
    final b = birimler;
    final s = <int>{};
    for (final i in birimIdx) {
      if (i >= 0 && i < b.length) s.addAll(b[i]);
    }
    return s.toList()..sort();
  }

  // ---------------- kurulum ----------------
  static void kur({required String yon, required int sb, required int sk, required int mz, required int hazirCuz}) {
    final eski = Map<String, dynamic>.from(_p);
    _p
      ..clear()
      ..addAll({'v': 1, 'yon': yon, 'sb': sb, 'sk': sk, 'mz': mz, 'mp': 0, 'bas': DateTime.now().millisecondsSinceEpoch, 'gun': <String, dynamic>{}});
    _birimCache = null;
    // Hazır ezber: yön sırasındaki ilk [hazirCuz] cüzün birimleri.
    var il = 0;
    if (hazirCuz > 0) {
      final hedef = yon == 'sondan' ? {for (var c = 30; c > 30 - hazirCuz; c--) c} : {for (var c = 1; c <= hazirCuz; c++) c};
      final b = birimler;
      while (il < b.length && hedef.contains(Kuran.a[b[il].first].cuz)) {
        il++;
      }
    }
    _p['il'] = il;
    if (eski.isNotEmpty && eski['bas'] != null) _p['bas'] = eski['bas'];
    Kayit.i.programKaydet();
  }

  /// Ayarları değiştirir; ilerleme korunur. Bugünün planı yeni ayarlarla yeniden kurulur.
  static void ayarla({required int sb, required int sk, required int mz}) {
    _p['sb'] = sb;
    _p['sk'] = sk;
    _p['mz'] = mz;
    final g = _gunler;
    final bk = Kayit.gunAnahtar(DateTime.now().millisecondsSinceEpoch);
    final d = g[bk];
    if (d != null && ((d['ok'] as List?) ?? const []).isEmpty) g.remove(bk);
    Kayit.i.programKaydet();
  }

  static void sil() {
    _p.clear();
    _birimCache = null;
    Kayit.i.programKaydet();
  }

  // ---------------- günlük plan ----------------
  /// Günlük planlar. Kayıt hangi türde gelirse gelsin (eski sürüm, yedekten dönüş) güvenle okunur.
  static Map<String, dynamic> get _gunler {
    final g = _p['gun'];
    if (g is Map<String, dynamic>) return g;
    final yeni = <String, dynamic>{
      if (g is Map)
        for (final e in g.entries) '${e.key}': e.value is Map ? Map<String, dynamic>.from(e.value as Map) : e.value,
    };
    _p['gun'] = yeni;
    return yeni;
  }

  /// Bugünün planı. İlk kez istenince o anki ilerlemeye göre kurulur ve gün boyunca sabit kalır.
  static Gunluk bugun() {
    final bk = Kayit.gunAnahtar(DateTime.now().millisecondsSinceEpoch);
    final g = _gunler;
    var d = g[bk] as Map?;
    if (d == null) {
      final il = ilerleme.clamp(0, toplam);
      final sn = (sabakBirim).clamp(0, toplam - il);
      final ks = (il - sabkiSayfa * 2).clamp(0, il);
      final havuz = ks;
      final mn = havuz == 0 ? 0 : (manzilSayfa * 2).clamp(0, havuz);
      final mp = havuz == 0 ? 0 : _mp % havuz;
      d = {'sb': il, 'sn': sn, 'ks': ks, 'mz': mp, 'mn': mn, 'hv': havuz, 'ok': <String>[]};
      g[bk] = d;
      // Eski günleri temizle (son 60 gün kalsın).
      if (g.length > 60) {
        final keys = g.keys.toList();
        for (final k in keys.take(g.length - 60)) {
          g.remove(k);
        }
      }
      Kayit.i.programKaydet(sessiz: true);
    }
    return Gunluk._(bk, Map<String, dynamic>.from(d));
  }

  static void isaretle(Gunluk gn, String parca, bool tamam) {
    final d = _gunler[gn.anahtar] as Map?;
    if (d == null) return;
    final ok = [for (final x in (d['ok'] as List? ?? const [])) x as String];
    final once = Gunluk._(gn.anahtar, Map<String, dynamic>.from(d));
    if (tamam && !ok.contains(parca)) ok.add(parca);
    if (!tamam) ok.remove(parca);
    d['ok'] = ok;
    final sonra = Gunluk._(gn.anahtar, Map<String, dynamic>.from(d));
    // Sabak tamamlanınca ilerleme ileri gider; geri alınırsa geri döner.
    if (!once.sabakBitti && sonra.sabakBitti) {
      _p['il'] = (gn.sabakBas + gn.sabakSay).clamp(0, toplam);
    } else if (once.sabakBitti && !sonra.sabakBitti && ilerleme == gn.sabakBas + gn.sabakSay) {
      _p['il'] = gn.sabakBas;
    }
    // Manzil tamamlanınca sıradaki güne kaldığı yerden devam eder.
    if (gn.havuz > 0) {
      if (!once.manzilBitti && sonra.manzilBitti) {
        _p['mp'] = (gn.manzilBas + gn.manzilSay) % gn.havuz;
      } else if (once.manzilBitti && !sonra.manzilBitti) {
        _p['mp'] = gn.manzilBas;
      }
    }
    Kayit.i.programKaydet();
  }

  /// Ortalama günlük yeni dersle kalan gün sayısı.
  static int kalanGun() {
    final sb = sabakBirim;
    if (sb <= 0) return 0;
    return ((toplam - ilerleme) / sb).ceil();
  }

  static double get oran => toplam == 0 ? 0 : ilerleme / toplam;

  static String sayfaYazi(int birim) {
    final s = birim / 2;
    return s == s.roundToDouble() ? '${s.round()} sayfa' : '${s.toStringAsFixed(1).replaceAll('.', ',')} sayfa';
  }
}

/// Bir parça: sabak tek parça, sabki ve manzil 10 sayfalık parçalara bölünür.
class Parca {
  Parca(this.id, this.birimler);
  final String id;
  final List<int> birimler;
  List<int> get ayetler => Program.ayetler(birimler);
  String get etiket => Kuran.etiketListe(ayetler);
}

class Gunluk {
  Gunluk._(this.anahtar, this._d);
  final String anahtar;
  final Map<String, dynamic> _d;

  int get sabakBas => (_d['sb'] ?? 0) as int;
  int get sabakSay => (_d['sn'] ?? 0) as int;
  int get sabkiBas => (_d['ks'] ?? 0) as int;
  int get manzilBas => (_d['mz'] ?? 0) as int;
  int get manzilSay => (_d['mn'] ?? 0) as int;
  int get havuz => (_d['hv'] ?? 0) as int;
  List<String> get ok => [for (final x in (_d['ok'] as List? ?? const [])) x as String];

  static const _parcaBirim = 20; // 10 sayfa

  List<Parca> _bol(String on, List<int> b) {
    final out = <Parca>[];
    for (var i = 0; i < b.length; i += _parcaBirim) {
      out.add(Parca('$on${out.length}', b.sublist(i, (i + _parcaBirim).clamp(0, b.length))));
    }
    return out;
  }

  List<Parca> get sabak => sabakSay == 0 ? const [] : [Parca('s0', [for (var i = 0; i < sabakSay; i++) sabakBas + i])];
  List<Parca> get sabki => _bol('k', [for (var i = sabkiBas; i < sabakBas; i++) i]);
  List<Parca> get manzil => havuz == 0 ? const [] : _bol('m', [for (var i = 0; i < manzilSay; i++) (manzilBas + i) % havuz]);

  bool _bitti(List<Parca> l) => l.every((p) => ok.contains(p.id));
  bool get sabakBitti => sabak.isNotEmpty && _bitti(sabak);
  bool get sabkiBitti => _bitti(sabki);
  bool get manzilBitti => manzil.isNotEmpty && _bitti(manzil);

  List<Parca> get hepsi => [...sabak, ...sabki, ...manzil];
  int get tamamSayisi => hepsi.where((p) => ok.contains(p.id)).length;
  bool get hepsiBitti => hepsi.isNotEmpty && tamamSayisi == hepsi.length;
}
