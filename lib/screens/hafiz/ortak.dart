import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../hafiz/arapca.dart';
import '../../hafiz/kuran.dart';
import '../../services/settings_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ornaments.dart';

/// Hafız ekranlarının ortak ayarları ve parçaları.
class HfAyar {
  static double get yazi => SettingsService.prefs.getDouble('hfYazi') ?? 28;
  static Future<void> setYazi(double v) => SettingsService.prefs.setDouble('hfYazi', v.clamp(18, 48));
  static String get gizle {
    final p = SettingsService.prefs;
    // Bir kez: yeni varsayılan "boş sayfa" (okudukça beliren yazı).
    if (p.getBool('hfBosGecis') != true) {
      p.setBool('hfBosGecis', true);
      p.setString('hfGizle', 'bos');
    }
    // Bir kez: Tarteel tarzı denensin diye "kelime izleri" (okunmamış kelimenin yerinde silik iz).
    if (p.getBool('hfIzGecis') != true) {
      p.setBool('hfIzGecis', true);
      p.setString('hfGizle', 'iz');
    }
    return p.getString('hfGizle') ?? 'iz';
  }

  /// Tarteel tarzı mushaf sayfası: Medine mushafının sayfaları, çerçeve, sure başlığı, iki yana yaslı satırlar.
  static bool get mushaf => SettingsService.prefs.getBool('hfMushaf') ?? true;
  static Future<void> setMushaf(bool v) => SettingsService.prefs.setBool('hfMushaf', v);

  /// Okurken beyaz kâğıt sayfa (varsayılan) ya da temanın koyu zemini.
  static bool get beyaz => SettingsService.prefs.getBool('hfBeyaz') ?? true;
  static Future<void> setBeyaz(bool v) => SettingsService.prefs.setBool('hfBeyaz', v);
  static Future<void> setGizle(String v) => SettingsService.prefs.setString('hfGizle', v);
  static bool get besmele => SettingsService.prefs.getBool('hfBesmele') ?? true;
  static Future<void> setBesmele(bool v) => SettingsService.prefs.setBool('hfBesmele', v);
  static String get font => SettingsService.prefs.getString('hfFont') ?? 'Amiri Quran';
  static Future<void> setFont(String v) => SettingsService.prefs.setString('hfFont', v);
  static bool get meal => SettingsService.prefs.getBool('hfMeal') ?? true;
  static Future<void> setMeal(bool v) => SettingsService.prefs.setBool('hfMeal', v);
}

/// Ayet yazı tipleri: (Google Fonts adı, ekranda görünen ad, satır yüksekliği).
const arapYaziTipleri = [
  ('Amiri Quran', 'Mushaf (Amiri Kur\'an)', 2.05),
  ('Scheherazade New', 'Şehrazat (iri, okunaklı)', 1.9),
  ('Noto Naskh Arabic', 'Nesih (sade)', 1.95),
  ('Amiri', 'Amiri (klasik nesih)', 2.0),
  ('Lateef', 'Latif (yumuşak)', 1.85),
  ('Markazi Text', 'Merkezî (ince)', 1.9),
];

final _yaziOnbellek = <String, TextStyle>{};

/// Ayet yazısı. Her kelime için yeniden yazı tipi aranmasın diye stiller önbellekte tutulur
/// (uzun bölümlerde ekranın kasmasını önler).
TextStyle arapYazi(double size, {Color? color}) {
  final c = color ?? AppColors.ivory;
  final ad = HfAyar.font;
  final anahtar = '$ad|$size';
  final hazir = _yaziOnbellek[anahtar];
  if (hazir != null) return hazir.copyWith(color: c);
  final tip = arapYaziTipleri.firstWhere((t) => t.$1 == ad, orElse: () => arapYaziTipleri.first);
  TextStyle st;
  try {
    st = GoogleFonts.getFont(tip.$1, fontSize: size, height: tip.$3);
  } catch (_) {
    st = GoogleFonts.amiri(fontSize: size, height: 2.0);
  }
  _yaziOnbellek[anahtar] = st;
  return st.copyWith(color: c);
}

/// Ayet yazı tipi seçici.
class YaziTipiSecici extends StatefulWidget {
  const YaziTipiSecici({super.key, this.onChanged});
  final VoidCallback? onChanged;
  @override
  State<YaziTipiSecici> createState() => _YaziTipiSeciciState();
}

class _YaziTipiSeciciState extends State<YaziTipiSecici> {
  @override
  Widget build(BuildContext context) {
    final sec = HfAyar.font;
    // Bütün yazı tipleri ekrana sığsın: yana kaydırmalı şerit yerine 3 sütunlu ızgara.
    return LayoutBuilder(builder: (context, ks) {
      const ara = 8.0;
      final sutun = ks.maxWidth < 300 ? 2 : 3;
      final gen = (ks.maxWidth - ara * (sutun - 1)) / sutun;
      return Wrap(spacing: ara, runSpacing: ara, children: [
        for (final t in arapYaziTipleri)
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () async {
              await HfAyar.setFont(t.$1);
              // Yeni yazı tipi yüklenmeden sayfa dizilmez (kelimeler yanlış ölçülüp satırlar kaymasın).
              await arapYaziHazirla();
              if (!mounted) return;
              setState(() {});
              widget.onChanged?.call();
            },
            child: Container(
              width: gen,
              constraints: const BoxConstraints(minHeight: 96),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.inkDeep.withValues(alpha: .45),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: sec == t.$1 ? AppColors.gold : AppColors.inkLine, width: sec == t.$1 ? 2 : 1),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('بِسْمِ ٱللَّهِ', maxLines: 1, textDirection: TextDirection.rtl, style: _onizleme(t.$1)),
                ),
                const SizedBox(height: 4),
                Text(t.$2, maxLines: 2, textAlign: TextAlign.center, style: AppText.body(11, color: AppColors.muted, height: 1.15)),
              ]),
            ),
          ),
      ]);
    });
  }

  TextStyle _onizleme(String ad) {
    try {
      return GoogleFonts.getFont(ad, fontSize: 20, color: AppColors.ivory, height: 1.5);
    } catch (_) {
      return GoogleFonts.amiri(fontSize: 20, color: AppColors.ivory, height: 1.5);
    }
  }
}

Color durumRengi(int st) => switch (st) {
      KD.hata => AppColors.danger,
      KD.atla => const Color(0xFFE0A030),
      KD.ipucu => AppColors.reading,
      _ => AppColors.ivory,
    };

/// Gizli/açık kelimelerden oluşan mushaf görünümü (sağdan sola).
/// [hepsiAcik]: hoca görünümü — bütün kelimeler görünür, durumlar renkle gösterilir.
///
/// Akıcılık için (Tarteel, Quran.com gibi sayfa sayfa çalışan uygulamalar örnek alındı):
/// - Her mushaf sayfası ayrı bir katmanda çizilir (RepaintBoundary): bir kelime açılınca yalnızca
///   o sayfa yeniden boyanır, cüzün geri kalanı dokunulmadan kalır.
/// - Sayfaların satırlara bölünmesi sayfa sayfa ve gerektiğinde yapılır; uzun bölümlerde (cüz)
///   ekran önce okunan yerin çevresiyle açılır, sonraki sayfalar kare kare eklenir. Ekran donmaz.
/// - Kelimelerin çerçeve payı hep ayrılmıştır: işaret gelince satır büyümez, alttaki satırlar zıplamaz.
class MushafGorunum extends StatefulWidget {
  const MushafGorunum({
    super.key,
    required this.w,
    required this.ayetler,
    required this.cur,
    required this.gizle,
    required this.anahtarlar,
    this.hepsiAcik = false,
    this.onTap,
    this.bosCerceve = false,
    this.ayetSiniri,
    this.konum,
    this.onDoubleTap,
  });
  /// Açılmış bir kelimeye iki kez dokunma (Ezber Oku: o ayetten yeniden oku).
  final void Function(int i)? onDoubleTap;
  /// Okuyucunun şu an okuduğu kelime: yeşil görünür ve altında hafif saydam bir
  /// takip oku durur. Açılmış ayetler tekrar edilince ok geri gelir, okudukça ilerler. null: ok yok.
  final int? konum;
  /// Bu sıradan sonraki ayetler (okumaya devam için eklenenler) henüz gösterilmez.
  final int? ayetSiniri;
  /// Boş sayfada da sıradaki kelimenin çerçevesi gösterilsin mi (Kardeşime Dinlet'te işaretleyen için).
  final bool bosCerceve;
  final List<Kelime> w;
  final List<int> ayetler;
  final int cur;
  final String gizle;
  final List<GlobalKey> anahtarlar;
  final bool hepsiAcik;
  final void Function(int i)? onTap;

  /// Beyaz sayfa renkleri (kâğıt üstüne koyu mürekkep) ya da temanın renkleri.
  static bool get _b => HfAyar.beyaz;
  static Color get yazi => _b ? const Color(0xFF15181E) : AppColors.ivory;
  static Color get vurgu => _b ? const Color(0xFF8A6A1E) : AppColors.gold;
  static Color get soluk => _b ? const Color(0xFF7A808A) : AppColors.muted;
  static Color get kutu => _b ? const Color(0xFFE6E8EC) : AppColors.inkLine;
  /// Okunan kelimenin rengi (kullanıcı isteğiyle yeşil ton) ve takip oku.
  static Color get okunanRenk => _b ? const Color(0xFF17975A) : const Color(0xFF5FD38F);
  static Color renk(int st) => !_b
      ? durumRengi(st)
      : switch (st) {
          KD.hata => const Color(0xFFC62828),
          KD.atla => const Color(0xFFD27A00),
          KD.ipucu => const Color(0xFF1E63B8),
          _ => yazi,
        };

  /// Tarteel tarzı hata işaretleri: yazı mürekkep renginde kalır, altı/arkası renkli vurgulanır.
  static Color? vurguRengi(int st) => switch (st) {
        KD.hata => const Color(0xFFE53935),
        KD.atla => const Color(0xFFF29900),
        KD.ipucu => const Color(0xFF1E88E5),
        _ => null,
      };

  @override
  State<MushafGorunum> createState() => _MushafGorunumState();
}

/// Kelime listesine bağlı önbellek: dizin → (imza, hazır widget).
final _onbellekler = Expando<Map<int, (int, Widget)>>();

/// Ölçülen kelime genişlikleri (yazı tipi yüklendikten sonra ölçülenler geçerlidir).
final _genislik = <String, double>{};

/// Sayfa taslakları (kelime listesine bağlı): sayfa bölünmesi ölçüm gerektirmez, bir kez yapılır.
final _taslaklar = Expando<(int, _Taslak)>();

/// Çerçevenin iç boşlukları toplamı (iki yan): dış çizgi + aralık + iç çizgi + kenar boşluğu.
const _cerceve = 2 * (1.6 + 3 + .8 + 10);
const _bosluk = 5.0;
/// Kelimenin iki yanındaki pay: 2'şer iç boşluk + 2'şer (çoğu zaman görünmez) çerçeve.
const _kelimePay = 8.0;
const _seffaf = BorderSide(color: Colors.transparent, width: 2);

/// Ayet yazı tipi yüklendikçe artar: o ana kadarki ölçümler atılır, sayfalar yeniden dizilir.
final yaziTipiNesli = ValueNotifier<int>(0);
String? _yuklenenFont;
Future<void>? _fontYukleniyor;

/// Seçili ayet yazı tipini (uygulamanın içindeki dosyadan) yükler. Yüklenmeden ölçülen kelime
/// genişlikleri yanlış olacağından açılışta ve yazı tipi değişince beklenir.
Future<void> arapYaziHazirla() {
  final ad = HfAyar.font;
  if (_yuklenenFont == ad) return Future.value();
  return _fontYukleniyor ??= () async {
    try {
      arapYazi(20);
      await GoogleFonts.pendingFonts();
    } catch (_) {}
    _yuklenenFont = ad;
    _genislik.clear();
    _fontYukleniyor = null;
    yaziTipiNesli.value++;
  }();
}

class _MushafGorunumState extends State<MushafGorunum> {
  /// Çizilen sayfa sayısı (uzun bölümlerde kare kare artar).
  int _gosterilen = 0;
  Timer? _ekleT;
  /// Takip okunun yeri: okunan kelimenin bu görünüm içindeki dikdörtgeni.
  final _yigin = GlobalKey();
  Rect? _okYer;
  bool _okBakiliyor = false;

  /// Çizimden sonra okunan kelimenin yerini ölçer; değiştiyse ok oraya kayar.
  void _okuYerlestir() {
    if (_okBakiliyor) return;
    _okBakiliyor = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _okBakiliyor = false;
      if (!mounted) return;
      final k = widget.konum;
      Rect? yeni;
      if (k != null && k >= 0 && k < widget.anahtarlar.length) {
        final ro = widget.anahtarlar[k].currentContext?.findRenderObject();
        final yo = _yigin.currentContext?.findRenderObject();
        if (ro is RenderBox && yo is RenderBox && ro.attached && yo.attached && ro.hasSize) {
          final p = ro.localToGlobal(Offset.zero, ancestor: yo);
          yeni = p & ro.size;
        }
      }
      if (yeni != _okYer) setState(() => _okYer = yeni);
    });
  }

  @override
  void initState() {
    super.initState();
    yaziTipiNesli.addListener(_yenile);
    arapYaziHazirla();
  }

  @override
  void dispose() {
    yaziTipiNesli.removeListener(_yenile);
    _ekleT?.cancel();
    super.dispose();
  }

  void _yenile() {
    if (mounted) setState(() {});
  }

  /// Gösterilmeyen sayfa kaldıysa kısa bir süre sonra bir sayfa daha eklenir.
  void _sonrakiSayfa(int toplam) {
    if (_gosterilen >= toplam || _ekleT != null) return;
    _ekleT = Timer(const Duration(milliseconds: 40), () {
      _ekleT = null;
      if (!mounted) return;
      setState(() => _gosterilen++);
    });
  }

  List<Kelime> get w => widget.w;
  bool get hepsiAcik => widget.hepsiAcik;
  String get gizle => widget.gizle;
  int get cur => widget.cur;
  Color get yazi => MushafGorunum.yazi;
  Color get vurgu => MushafGorunum.vurgu;
  Color get soluk => MushafGorunum.soluk;
  Color get kutu => MushafGorunum.kutu;
  bool get _b => MushafGorunum._b;

  @override
  Widget build(BuildContext context) {
    final fs = HfAyar.yazi;
    final onbellek = _onbellekler[w] ??= {};
    final mushaf = HfAyar.mushaf;
    // Bütün kelimeleri etkileyen ayarlar: biri değişince hepsi yeniden çizilir.
    final ortak = Object.hash(fs, gizle, _b, hepsiAcik, widget.bosCerceve, HfAyar.font, widget.onTap == null, widget.onDoubleTap == null, mushaf);

    // Değişmeyen kelimeler yeniden çizilmez/ölçülmez: uzun bölümlerde (cüz) de yazı sesle anında gelir.
    Widget kelimeW(int i) {
      final k = w[i];
      final imza = Object.hash(k.st, i == cur, i == widget.konum, ortak, k.pm);
      final o = onbellek[i];
      if (o != null && o.$1 == imza) return o.$2;
      final y = KeyedSubtree(key: widget.anahtarlar[i], child: _kelime(i, k, fs, mushaf));
      onbellek[i] = (imza, y);
      return y;
    }

    Widget ayetNoW(int i) {
      final k = w[i];
      // Boş sayfada ayet numarası da ayet okununca belirir.
      final gorunur = hepsiAcik || (gizle != 'bos' && gizle != 'iz') || k.st != KD.gizli || k.ai == 0;
      final imzaN = Object.hash(gorunur, ortak);
      final on = onbellek[-1 - i];
      if (on != null && on.$1 == imzaN) return on.$2;
      final n = Kuran.a[k.ai].n;
      final Widget y = mushaf
          // Gizli sayfada da (Tarteel gibi) ayet gülleri numarasıyla silik durur: sayfanın iskeleti görünür.
          ? _ayetGulu(n, fs, gorunur ? vurgu : soluk.withValues(alpha: .45), true, gorunur ? yazi : soluk.withValues(alpha: .8))
          : Text('﴿${arapRakam(n)}﴾', style: arapYazi(fs * .8, color: gorunur ? vurgu : Colors.transparent));
      onbellek[-1 - i] = (imzaN, y);
      return y;
    }

    if (mushaf) {
      return _okla(LayoutBuilder(builder: (context, c) => _sayfalar(context, c.maxWidth, fs, kelimeW, ayetNoW)), fs);
    }

    final bloklar = <Widget>[];
    var parca = <Widget>[];
    void kapat() {
      if (parca.isEmpty) return;
      bloklar.add(RepaintBoundary(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: parca),
        ),
      ));
      parca = <Widget>[];
    }

    final sinir = widget.ayetSiniri;
    var li = -1;
    for (var i = 0; i < w.length; i++) {
      final k = w[i];
      if (sinir != null && k.li >= sinir) break;
      if (k.li != li) {
        li = k.li;
        final a = Kuran.a[k.ai];
        final onceki = li > 0 ? widget.ayetler[li - 1] : -2;
        if (li == 0 || onceki != k.ai - 1 || a.n == 1) {
          kapat();
          bloklar.add(_bolumEtiketi(a));
          if (a.n == 1) {
            bloklar.add(Text(Kuran.arapAd(a.s), textAlign: TextAlign.center, style: arapYazi(fs * .8, color: vurgu)));
          }
          // Okumaya besmeleyle girilir: ilk bölümün başında besmele her zaman açıkta durur.
          if (a.s != 1 && a.s != 9 && (li == 0 || (a.n == 1 && HfAyar.besmele))) {
            bloklar.add(Text(Kuran.besmele, textAlign: TextAlign.center, style: arapYazi(fs * .8, color: yazi)));
          }
        }
      }
      parca.add(kelimeW(i));
      if (k.end) parca.add(ayetNoW(i));
      // Uzun bölümlerde Wrap'ler küçük tutulur: değişen kelime yalnız kendi parçasını yeniden boyar.
      if (k.end && parca.length > 120) kapat();
    }
    kapat();
    return _okla(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: bloklar), fs);
  }

  /// Görünümün üstüne takip okunu ekler: okunan kelimenin hemen altında, hafif saydam, yukarıyı
  /// gösteren küçük bir ok. Harflerin üstüne çizilmez; kelimeden kelimeye yumuşakça kayar.
  Widget _okla(Widget icerik, double fs) {
    if (widget.konum == null) {
      _okYer = null;
      return icerik;
    }
    _okuYerlestir();
    final r = _okYer;
    final boy = (fs * .5).clamp(10.0, 22.0);
    return Stack(key: _yigin, fit: StackFit.passthrough, clipBehavior: Clip.none, children: [
      icerik,
      if (r != null)
        AnimatedPositioned(
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          left: r.center.dx - boy / 2,
          // Kelime kutusunun alt payına (satır aralığı) oturur: alttaki satırın harflerine değmez.
          top: r.bottom - boy * .95,
          width: boy,
          height: boy,
          child: IgnorePointer(
            child: CustomPaint(painter: _OkBoyasi(MushafGorunum.okunanRenk.withValues(alpha: .45))),
          ),
        ),
    ]);
  }

  Widget _bolumEtiketi(Ayet a) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 2),
        child: Text(
          a.n == 1 ? Kuran.ad(a.s).toUpperCase() : '${Kuran.ad(a.s).toUpperCase()} · ${a.n}. AYETTEN',
          textAlign: TextAlign.center,
          style: AppText.label(color: soluk),
        ),
      );

  // ───────────── Mushaf sayfası (Tarteel tarzı) ─────────────

  TextSpan _kelimeSpan(Kelime k, TextStyle st, double fs) => TextSpan(children: [
        TextSpan(text: k.t, style: st),
        if (k.pm.isNotEmpty) TextSpan(text: ' ${k.pm}', style: st.copyWith(fontSize: fs * .7)),
      ]);

  double _olc(Kelime k, double fs, TextScaler ts) {
    final anahtar = '${HfAyar.font}|$fs|${ts.scale(10)}|${k.t}|${k.pm}';
    final h = _genislik[anahtar];
    if (h != null) return h;
    final tp = TextPainter(
      text: _kelimeSpan(k, arapYazi(fs), fs),
      textDirection: TextDirection.rtl,
      textScaler: ts,
      maxLines: 1,
    )..layout();
    final g = tp.width + _kelimePay;
    tp.dispose();
    // Yazı tipi henüz yüklenmediyse ölçüm saklanmaz (yüklenince doğrusu ölçülür).
    if (_yuklenenFont == HfAyar.font) _genislik[anahtar] = g;
    return g;
  }

  /// 1. adım (ölçümsüz): kelimeleri Medine mushafı sayfalarına ve parçalara (sure başlığı, bölüm
  /// etiketi, besmele, paragraf) böler. Kelime listesi büyümedikçe yeniden yapılmaz.
  _Taslak _taslak() {
    final sinir = widget.ayetSiniri;
    final imza = Object.hash(sinir, w.length, HfAyar.besmele, widget.ayetler.length);
    final hazir = _taslaklar[w];
    if (hazir != null && hazir.$1 == imza) return hazir.$2;

    final t = _Taslak(List.filled(w.length, 0));
    _Sayfa? sayfa;
    var ogeler = <_Oge>[];
    void paragrafBitir() {
      if (ogeler.isNotEmpty) sayfa!.parcalar.add(_Parca.paragraf(ogeler));
      ogeler = <_Oge>[];
    }

    var li = -1;
    for (var i = 0; i < w.length; i++) {
      final k = w[i];
      if (sinir != null && k.li >= sinir) break;
      final a = Kuran.a[k.ai];
      if (sayfa == null || a.sayfa != sayfa.no) {
        if (sayfa != null) paragrafBitir();
        final yeni = _Sayfa(a.sayfa, a.cuz, a.s);
        sayfa = yeni;
        t.sayfalar.add(yeni);
      }
      if (k.li != li) {
        li = k.li;
        final onceki = li > 0 ? widget.ayetler[li - 1] : -2;
        if (a.n == 1) {
          paragrafBitir();
          sayfa.parcalar.add(_Parca.sure(a.s));
        } else if (li == 0 || onceki != k.ai - 1) {
          paragrafBitir();
          sayfa.parcalar.add(_Parca.etiket(k.ai));
        }
        // Okumaya besmeleyle girilir: ilk bölümün başında besmele her zaman açıkta durur.
        if (a.s != 1 && a.s != 9 && (li == 0 || (a.n == 1 && HfAyar.besmele))) {
          paragrafBitir();
          sayfa.parcalar.add(_Parca.besmele());
        }
      }
      t.sayfaNo[i] = t.sayfalar.length - 1;
      ogeler.add(_Oge(i, false));
      if (k.end) ogeler.add(_Oge(i, true));
    }
    if (sayfa != null) paragrafBitir();
    _taslaklar[w] = (imza, t);
    return t;
  }

  /// 2. adım (yalnız çizilecek sayfa için): paragrafları ölçülen genişliklere göre iki yana yaslı
  /// satırlara böler. Sonuç sayfada saklanır; yazı boyu / genişlik / yazı tipi değişmedikçe yeniden yapılmaz.
  List<List<List<_Oge>>> _satirlar(_Sayfa s, double genislik, double fs, TextScaler ts) {
    final ic = genislik - _cerceve - 6; // küçük pay: satır asla taşmasın
    final imza = Object.hash(ic.round(), fs, HfAyar.font, ts.scale(10), yaziTipiNesli.value);
    final hazir = s.satirli;
    if (hazir != null && hazir.$1 == imza) return hazir.$2;
    final ayetGenislik = fs * 1.15;
    final out = <List<List<_Oge>>>[];
    for (final p in s.parcalar) {
      if (p.tur != 2) {
        out.add(const []);
        continue;
      }
      final satirlar = <List<_Oge>>[];
      var satir = <_Oge>[];
      var dolu = 0.0;
      for (final o in p.ogeler) {
        final g = o.ayetNo ? ayetGenislik : _olc(w[o.i], fs, ts);
        final gerek = satir.isEmpty ? g : dolu + _bosluk + g;
        if (gerek > ic && satir.isNotEmpty) {
          satirlar.add(satir);
          satir = <_Oge>[o];
          dolu = g;
        } else {
          satir.add(o);
          dolu = gerek;
        }
      }
      if (satir.isNotEmpty) satirlar.add(satir);
      out.add(satirlar);
    }
    // Yazı tipi yüklenmeden yapılan dizilim saklanmaz.
    if (_yuklenenFont == HfAyar.font) s.satirli = (imza, out);
    return out;
  }

  Widget _sayfalar(BuildContext context, double genislik, double fs, Widget Function(int) kelimeW, Widget Function(int) ayetNoW) {
    final t = _taslak();
    final ts = MediaQuery.textScalerOf(context);
    final toplam = t.sayfalar.length;
    // Okunan yerin sayfası ve ardından iki sayfa hemen; kalanı kare kare eklenir.
    final burada = toplam == 0 || w.isEmpty ? 0 : t.sayfaNo[(cur - 1).clamp(0, w.length - 1)];
    final gerekli = (burada + 3).clamp(0, toplam);
    if (_gosterilen < gerekli) _gosterilen = gerekli;
    if (_gosterilen == 0) _gosterilen = toplam.clamp(0, 3);
    if (_gosterilen > toplam) _gosterilen = toplam;
    _sonrakiSayfa(toplam);

    final cizgi = vurgu.withValues(alpha: .55);
    final kagit = _b ? Colors.white : AppColors.inkDeep.withValues(alpha: .35);
    Widget sayfaW(_Sayfa s) {
      final satirli = _satirlar(s, genislik, fs, ts);
      final ic = <Widget>[
        // Üst bilgi: sure adı ve cüz (basılı mushaftaki gibi).
        Directionality(
          textDirection: TextDirection.rtl,
          child: Row(children: [
            Text(Kuran.arapAd(s.sure), style: arapYazi(fs * .5, color: soluk)),
            const Spacer(),
            Text('الجزء ${arapRakam(s.cuz)}', style: arapYazi(fs * .5, color: soluk)),
          ]),
        ),
      ];
      for (var pi = 0; pi < s.parcalar.length; pi++) {
        final p = s.parcalar[pi];
        switch (p.tur) {
          case 0:
            ic.add(_sureBasligi(p.deger, fs));
          case 3:
            ic.add(Text(Kuran.besmele, textAlign: TextAlign.center, style: arapYazi(fs * .85, color: yazi)));
          case 1:
            ic.add(_bolumEtiketi(Kuran.a[p.deger]));
          default:
            final satirlar = satirli[pi];
            for (var j = 0; j < satirlar.length; j++) {
              final satir = satirlar[j];
              // Paragrafın son satırı kısaysa yaslanmaz (sağdan başlar), diğerleri iki yana yaslanır.
              final yasla = j < satirlar.length - 1 || satir.length > 5;
              ic.add(Directionality(
                textDirection: TextDirection.rtl,
                child: Row(
                  mainAxisAlignment: yasla ? MainAxisAlignment.spaceBetween : MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    for (var m = 0; m < satir.length; m++) ...[
                      if (!yasla && m > 0) const SizedBox(width: _bosluk),
                      satir[m].ayetNo ? ayetNoW(satir[m].i) : kelimeW(satir[m].i),
                    ],
                  ],
                ),
              ));
            }
        }
      }
      ic.add(Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(arapRakam(s.no), textAlign: TextAlign.center, style: arapYazi(fs * .5, color: soluk)),
      ));
      return RepaintBoundary(
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: kagit,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: cizgi, width: 1.6),
            boxShadow: _b ? [BoxShadow(color: Colors.black.withValues(alpha: .07), blurRadius: 10, offset: const Offset(0, 3))] : null,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: cizgi, width: .8),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: ic),
          ),
        ),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < _gosterilen; i++) sayfaW(t.sayfalar[i]),
      if (_gosterilen < toplam)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 24),
          child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
        ),
    ]);
  }

  /// Sure başlığı: çift çizgili çerçeve içinde sure adı (Tarteel / basılı mushaf gibi).
  Widget _sureBasligi(int s, double fs) {
    Widget elmas() => Transform.rotate(
          angle: .785398,
          child: Container(width: 7, height: 7, decoration: BoxDecoration(color: vurgu.withValues(alpha: .8))),
        );
    return Container(
      margin: const EdgeInsets.only(top: 10, bottom: 4),
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        border: Border.all(color: vurgu, width: 1.4),
        borderRadius: BorderRadius.circular(8),
        color: vurgu.withValues(alpha: .07),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: vurgu.withValues(alpha: .6), width: .7),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(children: [
          elmas(),
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('سُورَةُ ${Kuran.arapAd(s)}', textAlign: TextAlign.center, textDirection: TextDirection.rtl,
                  style: arapYazi(fs * .8, color: yazi).copyWith(height: 1.7)),
              Text(Kuran.ad(s).toUpperCase(), style: AppText.label(color: soluk, size: 9.5)),
            ]),
          ),
          elmas(),
        ]),
      ),
    );
  }

  /// Ayet sonu gülü: halka içinde ayet numarası.
  Widget _ayetGulu(int n, double fs, Color c, bool rakam, [Color? rakamRengi]) {
    final r = fs * 1.15;
    return SizedBox(
      width: r,
      height: r,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: c, width: 1.3),
        ),
        child: Container(
          margin: const EdgeInsets.all(2),
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c.withValues(alpha: .5), width: .6)),
          child: Text(rakam ? arapRakam(n) : '',
              textScaler: TextScaler.noScaling,
              style: AppText.body(fs * (n > 99 ? .32 : .4), color: rakamRengi ?? yazi, weight: FontWeight.w700, height: 1)),
        ),
      ),
    );
  }

  Widget _kelime(int i, Kelime k, double fs, bool mushaf) {
    // Fâtiha'nın besmelesi (1. ayet) okunmadan da açıkta durur.
    final gizli = k.st == KD.gizli && !hepsiAcik && k.ai != 0;
    final simdiki = i == cur;
    final isaret = mushaf && !gizli ? MushafGorunum.vurguRengi(k.st) : null;
    // Okunan kelime yeşil görünür (hata / ipucu işaretli değilse).
    final okunuyor = i == widget.konum && !gizli && k.st == KD.dogru;
    final renk = okunuyor
        ? MushafGorunum.okunanRenk
        : k.st == KD.gizli
        ? (hepsiAcik ? yazi.withValues(alpha: .55) : yazi)
        : (mushaf ? yazi : MushafGorunum.renk(k.st));
    final st = arapYazi(fs, color: renk);
    Widget metin;
    if (gizli && gizle == 'harf') {
      final m = RegExp('^.[ً-ٰٟٓ-ٕۡ]*').firstMatch(k.t);
      final ilk = m?.group(0) ?? '';
      metin = Text.rich(TextSpan(children: [
        TextSpan(text: ilk, style: st.copyWith(color: soluk)),
        TextSpan(text: k.t.substring(ilk.length), style: st.copyWith(color: Colors.transparent)),
        if (k.pm.isNotEmpty) TextSpan(text: ' ${k.pm}', style: st.copyWith(color: Colors.transparent, fontSize: fs * .7)),
      ]));
    } else if (gizli && gizle == 'silik') {
      metin = Text.rich(_kelimeSpan(k, st.copyWith(color: yazi.withValues(alpha: .13)), fs));
    } else if (gizli && gizle == 'iz') {
      // Kelime izi: yazının yerinde silik, yuvarlak bir iz (harflerin üstüne bir şey çizilmez).
      metin = Stack(children: [
        Text.rich(_kelimeSpan(k, st.copyWith(color: Colors.transparent), fs)),
        Positioned.fill(
          child: Center(
            child: Container(
              height: fs * .36,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: simdiki && !hepsiAcik ? vurgu.withValues(alpha: .30) : kutu,
                borderRadius: BorderRadius.circular(fs),
              ),
            ),
          ),
        ),
      ]);
    } else if (gizli) {
      metin = Text.rich(_kelimeSpan(k, st.copyWith(color: Colors.transparent), fs));
    } else if (isaret != null) {
      metin = Text.rich(TextSpan(children: [
        TextSpan(text: k.t, style: st),
        if (k.pm.isNotEmpty) TextSpan(text: ' ${k.pm}', style: st.copyWith(color: vurgu, fontSize: fs * .7)),
      ]));
    } else {
      metin = Text.rich(TextSpan(children: [
        TextSpan(
          text: k.t,
          style: st.copyWith(
            decoration: !mushaf && (k.st == KD.hata || k.st == KD.atla) ? TextDecoration.underline : null,
            decorationColor: renk,
            decorationStyle: k.st == KD.hata ? TextDecorationStyle.wavy : TextDecorationStyle.dotted,
          ),
        ),
        if (k.pm.isNotEmpty) TextSpan(text: ' ${k.pm}', style: st.copyWith(color: vurgu, fontSize: fs * .7)),
      ]));
    }
    final cerceve = simdiki && (widget.bosCerceve || !(gizli && (gizle == 'bos' || gizle == 'iz')));
    final onTap = widget.onTap;
    final onCift = widget.onDoubleTap;
    return GestureDetector(
      onTap: onTap == null ? null : () => onTap(i),
      onDoubleTap: onCift == null || k.st == KD.gizli ? null : () => onCift(i),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 2),
        decoration: BoxDecoration(
          color: isaret != null
              ? isaret.withValues(alpha: .14)
              : (gizli && gizle == 'gizli' ? kutu.withValues(alpha: .9) : Colors.transparent),
          borderRadius: BorderRadius.circular(isaret != null ? 4 : 7),
          // Çerçeve payı hep ayrılır (çoğu zaman şeffaf): işaret gelince kelime büyümez, satır zıplamaz.
          // Boş sayfada harflerin üstüne hiçbir şey çizilmez (sıradaki kelime çerçevesi de yok).
          border: cerceve
              ? Border.all(color: vurgu, width: 2)
              : (isaret != null
                  ? Border(bottom: BorderSide(color: isaret, width: 2), top: _seffaf, left: _seffaf, right: _seffaf)
                  : Border.all(color: Colors.transparent, width: 2)),
        ),
        child: metin,
      ),
    );
  }
}

/// Takip oku: yukarıyı gösteren yumuşak köşeli küçük üçgen.
class _OkBoyasi extends CustomPainter {
  _OkBoyasi(this.renk);
  final Color renk;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Path()
      ..moveTo(s.width / 2, 0)
      ..lineTo(s.width, s.height * .8)
      ..quadraticBezierTo(s.width / 2, s.height * .6, 0, s.height * .8)
      ..close();
    canvas.drawPath(p, Paint()..color = renk);
  }

  @override
  bool shouldRepaint(_OkBoyasi o) => o.renk != renk;
}

/// Sayfa taslağı: sayfalar ve her kelimenin hangi sayfada olduğu.
class _Taslak {
  _Taslak(this.sayfaNo);
  final sayfalar = <_Sayfa>[];
  final List<int> sayfaNo;
}

/// Mushaf sayfası düzeni: bir sayfa ve içindeki parçalar.
class _Sayfa {
  _Sayfa(this.no, this.cuz, this.sure);
  final int no, cuz, sure;
  final parcalar = <_Parca>[];
  /// Satırlara bölünmüş hâli (imza, parça başına satırlar).
  (int, List<List<List<_Oge>>>)? satirli;
}

/// tur 0: sure başlığı (deger = sure), 1: bölüm etiketi (deger = ayet dizini), 2: paragraf, 3: besmele.
class _Parca {
  _Parca.besmele()
      : tur = 3,
        deger = 0,
        ogeler = const [];
  _Parca.sure(this.deger)
      : tur = 0,
        ogeler = const [];
  _Parca.etiket(this.deger)
      : tur = 1,
        ogeler = const [];
  _Parca.paragraf(this.ogeler)
      : tur = 2,
        deger = 0;
  final int tur, deger;
  final List<_Oge> ogeler;
}

/// Satırdaki öğe: [i]. kelime ya da (ayetNo) o kelimeden sonraki ayet sonu gülü.
class _Oge {
  const _Oge(this.i, this.ayetNo);
  final int i;
  final bool ayetNo;
}

/// Renklerin anlamı.
class DurumAciklama extends StatelessWidget {
  const DurumAciklama({super.key});
  @override
  Widget build(BuildContext context) {
    Widget n(Color c, String t) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 4),
          Text(t, style: AppText.body(11.5, color: MushafGorunum.soluk)),
        ]);
    return Wrap(spacing: 12, runSpacing: 4, children: [
      n(MushafGorunum.renk(KD.dogru), 'doğru'),
      n(MushafGorunum.renk(KD.hata), 'hatalı'),
      n(MushafGorunum.renk(KD.atla), 'atlandı'),
      n(MushafGorunum.renk(KD.ipucu), 'ipucu'),
    ]);
  }
}

/// Gizleme türü seçici.
class GizlemeSecici extends StatefulWidget {
  const GizlemeSecici({super.key, this.onChanged});
  final ValueChanged<String>? onChanged;
  @override
  State<GizlemeSecici> createState() => _GizlemeSeciciState();
}

class _GizlemeSeciciState extends State<GizlemeSecici> {
  @override
  Widget build(BuildContext context) {
    final g = HfAyar.gizle;
    return SegmentedButton<String>(
      segments: const [
        ButtonSegment(value: 'iz', label: Text('İz')),
        ButtonSegment(value: 'bos', label: Text('Boş')),
        ButtonSegment(value: 'gizli', label: Text('Kutulu')),
        ButtonSegment(value: 'harf', label: Text('İlk harf')),
        ButtonSegment(value: 'silik', label: Text('Silik')),
      ],
      selected: {g},
      showSelectedIcon: false,
      onSelectionChanged: (s) async {
        await HfAyar.setGizle(s.first);
        setState(() {});
        widget.onChanged?.call(s.first);
      },
    );
  }
}

/// Küçük istatistik kutusu.
class SayiKutu extends StatelessWidget {
  const SayiKutu(this.sayi, this.etiket, {super.key, this.renk});
  final String sayi, etiket;
  final Color? renk;
  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(
            color: AppColors.inkDeep.withValues(alpha: .45),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.inkLine),
          ),
          child: Column(children: [
            Text(sayi, style: AppText.number(20, color: renk ?? AppColors.goldLight)),
            const SizedBox(height: 2),
            Text(etiket, textAlign: TextAlign.center, style: AppText.body(11, color: AppColors.muted, height: 1.2)),
          ]),
        ),
      );
}

String sureMetni(int sn) => sn < 60 ? '$sn sn' : '${sn ~/ 60} dk ${sn % 60} sn';

/// "Beyaz sayfa" anahtarı.
class BeyazSayfaAnahtari extends StatefulWidget {
  const BeyazSayfaAnahtari({super.key, this.onChanged});
  final VoidCallback? onChanged;
  @override
  State<BeyazSayfaAnahtari> createState() => _BeyazSayfaAnahtariState();
}

class _BeyazSayfaAnahtariState extends State<BeyazSayfaAnahtari> {
  @override
  Widget build(BuildContext context) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: HfAyar.beyaz,
        onChanged: (v) async {
          await HfAyar.setBeyaz(v);
          setState(() {});
          widget.onChanged?.call();
        },
        title: Text('Beyaz sayfa', style: AppText.body(15)),
        subtitle: Text('Okurken bembeyaz kâğıt; yazı okudukça belirir', style: AppText.body(12, color: AppColors.muted)),
      );
}

/// Okuma sayfasının zemini: beyaz kâğıt ya da temanın desenli zemini.
class OkumaZemini extends StatelessWidget {
  const OkumaZemini({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      HfAyar.beyaz ? ColoredBox(color: Colors.white, child: child) : PatternBackground(child: child);
}

/// "Mushaf sayfası" anahtarı (Tarteel tarzı sayfa görünümü).
class MushafSayfaAnahtari extends StatefulWidget {
  const MushafSayfaAnahtari({super.key, this.onChanged});
  final VoidCallback? onChanged;
  @override
  State<MushafSayfaAnahtari> createState() => _MushafSayfaAnahtariState();
}

class _MushafSayfaAnahtariState extends State<MushafSayfaAnahtari> {
  @override
  Widget build(BuildContext context) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: HfAyar.mushaf,
        onChanged: (v) async {
          await HfAyar.setMushaf(v);
          setState(() {});
          widget.onChanged?.call();
        },
        title: Text('Mushaf sayfası', style: AppText.body(15)),
        subtitle: Text('Basılı mushaf gibi sayfa sayfa, çerçeveli, iki yana yaslı satırlar',
            style: AppText.body(12, color: AppColors.muted)),
      );
}
