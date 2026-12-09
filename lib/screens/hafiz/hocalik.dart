import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../hafiz/hoca_service.dart';
import '../../hafiz/hocalik.dart';
import '../../hafiz/kuran.dart';
import '../../models/constants.dart';
import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/ornaments.dart';
import 'oku.dart';
import 'sec.dart';
import 'teslim.dart';

// ═══════════════════════ Hafızın hocalık kartı ═══════════════════════

/// HOCALIĞIM: Hoca–Öğrenci ekranında dar bir düğme. Kısa durum (ders / takip / gözcü) üstünde
/// görünür; seçenekler ve ayrıntılar dokununca açılan pencerededir.
class HocalikKarti extends StatefulWidget {
  const HocalikKarti({super.key, required this.me, required this.ogrenciSayisi});
  final AppUser me;
  final int ogrenciSayisi;
  @override
  State<HocalikKarti> createState() => _HocalikKartiState();
}

class _HocalikKartiState extends State<HocalikKarti> {
  late final Stream<String> _gozcu = Hocalik.gozcuDurumum(widget.me.id);
  late final Stream<HocaKaydi?> _kayit = Hocalik.kaydim(widget.me.id);
  String _sonYazilan = '';

  AppUser get me => widget.me;

  void _ac() => showModalBottomSheet<void>(
        context: context,
        backgroundColor: AppColors.ink,
        isScrollControlled: true,
        showDragHandle: true,
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .88),
        builder: (c) => SafeArea(
          child: SingleChildScrollView(child: HocalikDetay(me: me, ogrenciSayisi: widget.ogrenciSayisi)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<String>(
      stream: _gozcu,
      builder: (context, gs) => StreamBuilder<HocaKaydi?>(
        stream: _kayit,
        builder: (context, ks) {
          final durum = gs.data ?? me.hafizGozcu;
          final gozcu = durum == Gozcu.onayli;
          final k = ks.data;
          // Öğrenci sayısı ve gözcü rozeti kayıtta güncel kalsın.
          final anahtar = '${widget.ogrenciSayisi}_$gozcu';
          if (k != null && _sonYazilan != anahtar) {
            _sonYazilan = anahtar;
            WidgetsBinding.instance.addPostFrameCallback((_) => Hocalik.sayiYaz(me, widget.ogrenciSayisi, gozcu));
          }
          final ozet = [
            if (k?.ders ?? false) 'Ders ✓',
            if (k?.takip ?? false) 'Takip ✓',
            '${widget.ogrenciSayisi} öğrenci',
          ].join(' · ');
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: AppColors.inkDeep.withValues(alpha: .45),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: AppColors.gold.withValues(alpha: .45)),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _ac,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Row(children: [
                    Icon(Icons.workspace_premium_outlined, size: 20, color: AppColors.goldLight),
                    const SizedBox(width: 8),
                    Text('HOCALIĞIM', style: AppText.label()),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(ozet,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.body(12.5, color: AppColors.muted)),
                    ),
                    // Yöneticinin gözcülük teklifi bekliyorsa dikkat çeksin.
                    if (durum == Gozcu.teklif)
                      Container(
                        margin: const EdgeInsets.only(left: 6),
                        width: 9,
                        height: 9,
                        decoration: BoxDecoration(color: AppColors.danger, shape: BoxShape.circle),
                      )
                    else if (gozcu)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Icon(Icons.verified, size: 18, color: AppColors.goldLight),
                      ),
                    Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                  ]),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Hocalık ayrıntıları (HOCALIĞIM düğmesine basınca açılan pencere). Hafızlar için: gözcülük (istek / teklif), "Ders vermeye hazırım", "Takip etmeye hazırım",
/// kısa tanıtım, öğrenci sayısı ve takdir puanı.
class HocalikDetay extends StatefulWidget {
  const HocalikDetay({super.key, required this.me, required this.ogrenciSayisi});
  final AppUser me;
  final int ogrenciSayisi;
  @override
  State<HocalikDetay> createState() => _HocalikDetayState();
}

class _HocalikDetayState extends State<HocalikDetay> {
  late final Stream<String> _gozcu = Hocalik.gozcuDurumum(widget.me.id);
  late final Stream<bool> _onay = Hocalik.gozcuOnayi();
  late final Stream<HocaKaydi?> _kayit = Hocalik.kaydim(widget.me.id);
  late final Future<Takdir> _takdir = Hocalik.takdir(widget.me.id);

  AppUser get me => widget.me;

  Future<void> _tanitimDuzenle(HocaKaydi? k, bool gozcu) async {
    final c = TextEditingController(text: k?.tanitim ?? '');
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Kısa tanıtım'),
        content: TextField(
          controller: c,
          maxLength: 200,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Örn. 10 yıldır hafızlık hocasıyım, tecvid ve ezber takibi yapıyorum.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Kaydet')),
        ],
      ),
    );
    if (v == null || !mounted) return;
    await runGuarded(context, () => Hocalik.hazirim(me,
        ders: k?.ders ?? false, takip: k?.takip ?? false, tanitim: v, sayi: widget.ogrenciSayisi, gozcu: gozcu));
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<String>(
      stream: _gozcu,
      builder: (context, gs) => StreamBuilder<bool>(
        stream: _onay,
        builder: (context, os) => StreamBuilder<HocaKaydi?>(
          stream: _kayit,
          builder: (context, ks) {
            final durum = gs.data ?? me.hafizGozcu;
            final onayGerekli = os.data ?? false;
            final gozcu = durum == Gozcu.onayli;
            final k = ks.data;
            final kilitli = onayGerekli && !gozcu;
            Future<void> yaz({bool? ders, bool? takip}) => runGuarded(
                  context,
                  () => Hocalik.hazirim(me,
                      ders: ders ?? k?.ders ?? false,
                      takip: takip ?? k?.takip ?? false,
                      tanitim: k?.tanitim ?? '',
                      sayi: widget.ogrenciSayisi,
                      gozcu: gozcu),
                );
            return Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Icon(Icons.workspace_premium_outlined, color: AppColors.goldLight),
                    const SizedBox(width: 8),
                    Expanded(child: Text('HOCALIĞIM', style: AppText.label())),
                    if (gozcu)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: AppColors.gold.withValues(alpha: .18), borderRadius: BorderRadius.circular(10)),
                        child: Text('✓ Gözcü', style: AppText.body(12, weight: FontWeight.w700, color: AppColors.goldLight)),
                      ),
                  ]),
                  const SizedBox(height: 6),
                  FutureBuilder<Takdir>(
                    future: _takdir,
                    builder: (context, t) {
                      final tk = t.data;
                      return Text(
                        '${widget.ogrenciSayisi} öğrencin var'
                        '${tk != null && tk.sayi > 0 ? ' · ⭐ ${tk.ortalama.toStringAsFixed(1).replaceAll('.', ',')} (${tk.sayi} takdir)' : ''}',
                        style: AppText.body(13, color: AppColors.muted),
                      );
                    },
                  ),
                  // Gözcülük
                  if (durum == Gozcu.teklif)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text('Yönetici seni gözcü olarak atamak istiyor. Kabul ediyor musun?', style: AppText.body(14, weight: FontWeight.w600)),
                        Row(children: [
                          TextButton(
                              onPressed: () => runGuarded(context, () => Hocalik.gozcuIstegi(me.id, Gozcu.onayli), success: 'Artık gözcüsün'),
                              child: const Text('Kabul ediyorum')),
                          TextButton(onPressed: () => runGuarded(context, () => Hocalik.gozcuIstegi(me.id, '')), child: const Text('Hayır')),
                        ]),
                      ]),
                    )
                  else if (durum == Gozcu.istek)
                    Row(children: [
                      Expanded(child: Text('⏳ Gözcülük isteğin yönetici onayında', style: AppText.body(13))),
                      TextButton(onPressed: () => runGuarded(context, () => Hocalik.gozcuIstegi(me.id, '')), child: const Text('Geri al')),
                    ])
                  else if (!gozcu)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => runGuarded(context, () => Hocalik.gozcuIstegi(me.id, Gozcu.istek),
                            success: 'Gözcülük isteğin yöneticiye gönderildi'),
                        icon: const Icon(Icons.verified_outlined),
                        label: Text(durum == Gozcu.red ? 'Gözcülük isteğini yeniden gönder' : 'Gözcü olarak atanma isteği gönder'),
                      ),
                    ),
                  if (kilitli)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('Şu an hoca listesinde yalnız yöneticinin onayladığı gözcüler görünüyor.',
                          style: AppText.body(12.5, color: AppColors.muted)),
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: k?.ders ?? false,
                    onChanged: kilitli ? null : (v) => yaz(ders: v),
                    title: Text('Ders vermeye hazırım', style: AppText.body(14.5, weight: FontWeight.w600)),
                    subtitle: Text('Talebeler "Hocanı seç" listesinde seni görür', style: AppText.body(12, color: AppColors.muted)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: k?.takip ?? false,
                    onChanged: kilitli ? null : (v) => yaz(takip: v),
                    title: Text('Takip etmeye hazırım', style: AppText.body(14.5, weight: FontWeight.w600)),
                    subtitle: Text('Talebenin okumalarını dinleyip takip edersin', style: AppText.body(12, color: AppColors.muted)),
                  ),
                  if (k != null)
                    InkWell(
                      onTap: () => _tanitimDuzenle(k, gozcu),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          Expanded(
                            child: Text(k.tanitim.isEmpty ? 'Kısa tanıtım ekle (isteğe bağlı)' : k.tanitim,
                                style: AppText.body(13, color: k.tanitim.isEmpty ? AppColors.gold : AppColors.ivory)),
                          ),
                          Icon(Icons.edit_outlined, size: 18, color: AppColors.muted),
                        ]),
                      ),
                    ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SiniflarEkrani(me: me))),
                      icon: const Icon(Icons.groups_2_outlined),
                      label: const Text('Sınıflarım (ders grupları)'),
                    ),
                  ),
                ]),
            );
          },
        ),
      ),
    );
  }
}

// ═══════════════════════ Hocanı seç ═══════════════════════

/// Talebe: "Ders vermeye / takip etmeye hazırım" diyen, aynı cinsiyetten hocalar. Talebelerin
/// takdirine göre sıralanır (derece).
class HocaSecEkrani extends StatefulWidget {
  const HocaSecEkrani({super.key, required this.me, required this.mevcut});
  final AppUser me;

  /// Zaten bağ/istek olan hocalar (listede belirtilir).
  final Set<String> mevcut;
  @override
  State<HocaSecEkrani> createState() => _HocaSecEkraniState();
}

class _HocaSecEkraniState extends State<HocaSecEkrani> {
  late final Stream<List<HocaKaydi>> _liste = Hocalik.liste(widget.me.gender);
  late final Stream<bool> _onay = Hocalik.gozcuOnayi();
  final _takdir = <String, Future<Takdir>>{};
  final _takdirDeger = <String, Takdir>{};
  String _filtre = 'hepsi';

  Future<Takdir> _t(String uid) => _takdir[uid] ??= Hocalik.takdir(uid).then((t) {
        if (mounted) setState(() => _takdirDeger[uid] = t);
        return t;
      });

  Future<void> _sec(HocaKaydi h) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${h.ad} hocan olsun mu?'),
        content: Text('Hocana istek gönderilir. Kabul edince ödev, canlı dinletme ve okuma gönderme açılır.',
            style: AppText.body(14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('İstek gönder')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final done = await runGuarded(context, () => HocaService.istekGonder(widget.me, h.uid, h.ad, benHocayim: false),
        success: '${h.ad} hocaya istek gönderildi');
    if (done && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    return Scaffold(
      appBar: AppBar(title: const Text('Ders için hocanı seç')),
      body: PatternBackground(
        child: StreamBuilder<bool>(
          stream: _onay,
          builder: (context, os) => StreamBuilder<List<HocaKaydi>>(
            stream: _liste,
            builder: (context, s) {
              if (s.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(errorText(s.error!))));
              if (!s.hasData) return const LoadingView();
              final onayGerekli = os.data ?? false;
              final l = s.data!
                  .where((h) => h.uid != me.id && h.hazir && (!onayGerekli || h.gozcu))
                  .where((h) => _filtre == 'hepsi' || (_filtre == 'ders' ? h.ders : h.takip))
                  .toList();
              for (final h in l) {
                _t(h.uid);
              }
              // Derece: talebelerin takdiri; eşitse gözcü ve öğrenci sayısı.
              l.sort((a, b) {
                final c = (_takdirDeger[b.uid]?.derece ?? 0).compareTo(_takdirDeger[a.uid]?.derece ?? 0);
                if (c != 0) return c;
                if (a.gozcu != b.gozcu) return a.gozcu ? -1 : 1;
                return b.sayi.compareTo(a.sayi);
              });
              return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
                Text(
                  me.gender == Gender.female
                      ? 'Hanım hafızlardan ders vermeye ya da takip etmeye hazır olanlar. Talebelerin takdirine göre sıralanır.'
                      : 'Bey hafızlardan ders vermeye ya da takip etmeye hazır olanlar. Talebelerin takdirine göre sıralanır.',
                  style: AppText.body(13, color: AppColors.muted),
                ),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  for (final f in const [('hepsi', 'Hepsi'), ('ders', 'Ders veren'), ('takip', 'Takip eden')])
                    ChoiceChip(label: Text(f.$2), selected: _filtre == f.$1, onSelected: (_) => setState(() => _filtre = f.$1)),
                ]),
                const SizedBox(height: 8),
                if (l.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: Text('Şu an listede hoca yok. Hocanı kodla da ekleyebilirsin (sağ üstteki +).',
                        textAlign: TextAlign.center, style: AppText.body(14, color: AppColors.muted)),
                  ),
                for (var i = 0; i < l.length; i++) _kart(l[i], i + 1),
              ]);
            },
          ),
        ),
      ),
    );
  }

  Widget _kart(HocaKaydi h, int sira) {
    final t = _takdirDeger[h.uid];
    final var_ = widget.mevcut.contains(h.uid);
    final isler = [if (h.ders) 'Ders veriyor', if (h.takip) 'Takip ediyor'].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: OrnateCard(
        onTap: var_ ? null : () => _sec(h),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.gold.withValues(alpha: sira <= 3 ? .35 : .15),
            child: Text('$sira', style: AppText.body(13, weight: FontWeight.w700, color: AppColors.goldLight)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(h.ad, overflow: TextOverflow.ellipsis, style: AppText.body(16, weight: FontWeight.w700))),
                if (h.gozcu) ...[
                  const SizedBox(width: 6),
                  Icon(Icons.verified, size: 17, color: AppColors.goldLight),
                  Text(' Gözcü', style: AppText.body(12, color: AppColors.goldLight, weight: FontWeight.w600)),
                ],
              ]),
              Text('$isler · ${h.sayi} öğrenci', style: AppText.body(12.5, color: AppColors.muted)),
              Text(t == null ? '⭐ …' : (t.sayi == 0 ? '⭐ Henüz takdir yok' : '⭐ ${t.ortalama.toStringAsFixed(1).replaceAll('.', ',')} · ${t.sayi} talebe takdiri'),
                  style: AppText.body(12.5, color: AppColors.gold)),
              if (h.tanitim.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(h.tanitim, style: AppText.body(13))),
            ]),
          ),
          if (var_)
            Text('Hocan', style: AppText.body(12, color: AppColors.muted))
          else
            Icon(Icons.person_add_alt_1, color: AppColors.goldLight),
        ]),
      ),
    );
  }
}

// ═══════════════════════ Takdir ═══════════════════════

/// Talebe hocasına 1-5 takdir verir (hoca listesindeki dereceyi belirler).
Future<void> takdirEt(BuildContext context, AppUser me, String hoca, String hocaAd) async {
  final once = await Hocalik.takdirim(hoca, me.id).catchError((_) => null);
  if (!context.mounted) return;
  var p = once ?? 5;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setD) => AlertDialog(
        title: Text('$hocaAd hocana takdirin'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Takdirin, hoca listesindeki sıralamada kullanılır. İstediğin zaman değiştirebilirsin.', style: AppText.body(13, color: AppColors.muted)),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                onPressed: () => setD(() => p = i),
                icon: Icon(i <= p ? Icons.star_rounded : Icons.star_outline_rounded, color: AppColors.goldLight, size: 34),
              ),
          ]),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Kaydet')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  await runGuarded(context, () => Hocalik.takdirEt(hoca, me.id, p), success: 'Takdirin kaydedildi');
}

// ═══════════════════════ Okumamı gönder ═══════════════════════

/// Talebe ödev dışında istediği yeri okuyup sesini ve sonucunu hocasına gönderir.
void okumamiGonder(BuildContext context, Bag b) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => SecEkrani(
        baslik: 'Okumamı hocama gönder',
        dugme: 'Okumaya başla',
        onSec: (c, l) {
          final serbest = Bag(b.id, {
            ...b.m,
            'odev': {
              'p': HocaService.sikistir(l),
              'etiket': Kuran.etiketListe(l),
              'not': 'Kendi okumam',
              'ts': Timestamp.now(),
              'serbest': true,
            },
          });
          Navigator.pushReplacement(c, MaterialPageRoute(builder: (_) => OkuEkrani(ayetler: l, mod: 'ses', odev: serbest)));
        },
      ),
    ),
  );
}

// ═══════════════════════ Sınıflar ═══════════════════════

class SiniflarEkrani extends StatelessWidget {
  const SiniflarEkrani({super.key, required this.me});
  final AppUser me;

  Future<void> _yeni(BuildContext context) async {
    final c = TextEditingController();
    final ad = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Yeni sınıf'),
        content: TextField(controller: c, autofocus: true, maxLength: 60, decoration: const InputDecoration(hintText: 'Örn. Sabah sınıfı, 30. cüz grubu')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Oluştur')),
        ],
      ),
    );
    if (ad == null || !context.mounted) return;
    await runGuarded(context, () => Hocalik.sinifAc(me, ad), success: 'Sınıf oluşturuldu');
  }

  @override
  Widget build(BuildContext context) {
    final hafiz = me.hafizRol == HafizRol.hafiz;
    return Scaffold(
      appBar: AppBar(title: const Text('Sınıflar')),
      floatingActionButton: hafiz
          ? FloatingActionButton.extended(onPressed: () => _yeni(context), icon: const Icon(Icons.add), label: const Text('Yeni sınıf'))
          : null,
      body: PatternBackground(
        child: StreamBuilder<List<Sinif>>(
          stream: Hocalik.siniflarim(me.id),
          builder: (context, s) {
            if (s.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(errorText(s.error!))));
            if (!s.hasData) return const LoadingView();
            final l = s.data!;
            final hocasi = l.where((x) => x.hoca == me.id).toList();
            final yardimcisi = l.where((x) => x.yardimcilar.contains(me.id)).toList();
            final ogrencisi = l.where((x) => x.ogrenciler.contains(me.id)).toList();
            Widget satir(Sinif x, String alt) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OrnateCard(
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SinifEkrani(id: x.id, me: me))),
                    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                    child: Row(children: [
                      Icon(Icons.groups_2_outlined, color: AppColors.goldLight),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(x.ad, style: AppText.body(15.5, weight: FontWeight.w700)),
                          Text(alt, style: AppText.body(12.5, color: AppColors.muted)),
                        ]),
                      ),
                      Icon(Icons.chevron_right, color: AppColors.muted),
                    ]),
                  ),
                );
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 90), children: [
              Text('Hoca, öğrencilerini sınıflara ayırıp her gün sınıfa ders verebilir, not verebilir ve yardımcı atayabilir.',
                  style: AppText.body(13, color: AppColors.muted)),
              if (hocasi.isNotEmpty) ...[
                const SectionTitle('Hocası olduğum sınıflar'),
                for (final x in hocasi) satir(x, '${x.ogrenciler.length} öğrenci · ${x.yardimcilar.length} yardımcı'),
              ],
              if (yardimcisi.isNotEmpty) ...[
                const SectionTitle('Yardımcısı olduğum sınıflar'),
                for (final x in yardimcisi) satir(x, 'Hoca: ${x.isim(x.hoca)} · ${x.ogrenciler.length} öğrenci'),
              ],
              if (ogrencisi.isNotEmpty) ...[
                const SectionTitle('Öğrencisi olduğum sınıflar'),
                for (final x in ogrencisi) satir(x, 'Hoca: ${x.isim(x.hoca)}'),
              ],
              if (l.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 30),
                  child: Text(hafiz ? 'Henüz sınıfın yok. "Yeni sınıf" ile oluştur.' : 'Hocan seni bir sınıfa ekleyince burada görünür.',
                      textAlign: TextAlign.center, style: AppText.body(14, color: AppColors.muted)),
                ),
            ]);
          },
        ),
      ),
    );
  }
}

class SinifEkrani extends StatelessWidget {
  const SinifEkrani({super.key, required this.id, required this.me});
  final String id;
  final AppUser me;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Sinif?>(
      stream: Hocalik.sinif(id),
      builder: (context, s) {
        final x = s.data;
        if (x == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Sınıf')),
            body: s.connectionState == ConnectionState.waiting ? const LoadingView() : const Center(child: Text('Bu sınıf artık yok.')),
          );
        }
        final hoca = x.hoca == me.id;
        final yonetir = x.yonetebilir(me.id);
        return Scaffold(
          appBar: AppBar(
            title: Text(x.ad),
            actions: [
              PopupMenuButton<String>(
                onSelected: (v) => _menu(context, x, v),
                itemBuilder: (_) => [
                  if (hoca) const PopupMenuItem(value: 'ad', child: Text('Sınıfın adını değiştir')),
                  if (hoca) const PopupMenuItem(value: 'sil', child: Text('Sınıfı sil')),
                  if (!hoca) const PopupMenuItem(value: 'ayril', child: Text('Sınıftan ayrıl')),
                ],
              ),
            ],
          ),
          body: PatternBackground(
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
              Text('Hoca: ${x.isim(x.hoca)}${x.yardimcilar.isEmpty ? '' : ' · Yardımcı: ${x.yardimcilar.map(x.isim).join(', ')}'}',
                  style: AppText.body(13, color: AppColors.muted)),
              const SizedBox(height: 8),
              _GununDersi(sinif: x, me: me, yonetir: yonetir),
              if (yonetir) ...[
                SectionTitle('Öğrenciler (${x.ogrenciler.length})',
                    trailing: hoca ? TextButton.icon(onPressed: () => _ogrenciEkle(context, x), icon: const Icon(Icons.person_add_alt), label: const Text('Ekle')) : null),
                if (x.ogrenciler.isEmpty)
                  Text(hoca ? 'Öğrencilerini "Ekle" ile bu sınıfa al.' : 'Sınıfta henüz öğrenci yok.', style: AppText.body(13, color: AppColors.muted)),
                for (final o in x.ogrenciler) _OgrenciSatiri(sinif: x, ogrenci: o, me: me),
                SectionTitle('Yardımcılar (${x.yardimcilar.length}/3)',
                    trailing: hoca && x.yardimcilar.length < 3
                        ? TextButton.icon(onPressed: () => _yardimciEkle(context, x), icon: const Icon(Icons.person_add_alt), label: const Text('Ata'))
                        : null),
                Text('Yardımcı sınıfa ders verebilir, okumaları dinleyip not verebilir; sınıfı silemez, kimseyi ekleyip çıkaramaz.',
                    style: AppText.body(12.5, color: AppColors.muted)),
                for (final y in x.yardimcilar)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.support_agent_outlined),
                    title: Text(x.isim(y)),
                    trailing: hoca
                        ? IconButton(
                            tooltip: 'Yardımcılıktan al',
                            icon: Icon(Icons.remove_circle_outline, color: AppColors.danger),
                            onPressed: () => runGuarded(context, () => Hocalik.cikar(x, y)))
                        : null,
                  ),
              ] else ...[
                const SectionTitle('Notlarım'),
                _NotListesi(sinif: x, ogrenci: me.id, me: me),
              ],
            ]),
          ),
        );
      },
    );
  }

  Future<void> _menu(BuildContext context, Sinif x, String v) async {
    if (v == 'ad') {
      final c = TextEditingController(text: x.ad);
      final ad = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Sınıfın adı'),
          content: TextField(controller: c, maxLength: 60),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
            TextButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Kaydet')),
          ],
        ),
      );
      if (ad != null && ad.trim().isNotEmpty && context.mounted) await runGuarded(context, () => Hocalik.sinifAdi(x, ad));
    } else if (v == 'sil' || v == 'ayril') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(v == 'sil' ? 'Sınıf silinsin mi?' : 'Sınıftan ayrılınsın mı?'),
          content: Text(v == 'sil' ? 'Öğrencilerle hoca bağların ve ödevler silinmez.' : 'Hocanla bağın kalır.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
            TextButton(onPressed: () => Navigator.pop(d, true), child: Text(v == 'sil' ? 'Sil' : 'Ayrıl')),
          ],
        ),
      );
      if (ok != true || !context.mounted) return;
      final done = await runGuarded(context, () => v == 'sil' ? Hocalik.sinifSil(x) : Hocalik.cikar(x, me.id));
      if (done && context.mounted) Navigator.pop(context);
    }
  }

  Future<void> _ogrenciEkle(BuildContext context, Sinif x) async {
    final baglar = await HocaService.baglarim(me.id).first;
    final adaylar = baglar.where((b) => b.durum == 'kabul' && b.hoca == me.id && !x.ogrenciler.contains(b.ogrenci)).toList();
    if (!context.mounted) return;
    if (adaylar.isEmpty) {
      showSnack(context, 'Eklenecek öğrenci yok. Önce Hoca – Öğrenci bölümünden öğrencin olsun.');
      return;
    }
    final secilen = await showModalBottomSheet<Bag>(
      context: context,
      backgroundColor: AppColors.ink,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          Padding(padding: const EdgeInsets.all(16), child: Text('Sınıfa öğrenci ekle', style: AppText.display(20))),
          for (final b in adaylar)
            ListTile(leading: const Icon(Icons.person_outline), title: Text(b.karsiAd(me.id)), onTap: () => Navigator.pop(c, b)),
        ]),
      ),
    );
    if (secilen == null || !context.mounted) return;
    await runGuarded(context, () => Hocalik.ogrenciEkle(x, secilen.ogrenci, secilen.karsiAd(me.id)),
        success: '${secilen.karsiAd(me.id)} sınıfa eklendi');
  }

  Future<void> _yardimciEkle(BuildContext context, Sinif x) async {
    final hocalar = await Hocalik.liste(me.gender).first;
    final adaylar = hocalar.where((h) => h.uid != me.id && !x.yardimcilar.contains(h.uid)).toList();
    if (!context.mounted) return;
    final kodC = TextEditingController();
    final secilen = await showModalBottomSheet<(String, String)>(
      context: context,
      backgroundColor: AppColors.ink,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(c).viewInsets.bottom),
          child: ListView(shrinkWrap: true, children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 16, 16, 4), child: Text('Yardımcı ata', style: AppText.display(20))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text('Yalnız aynı cinsiyetten hafızlar yardımcı olabilir.', style: AppText.body(12.5, color: AppColors.muted)),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(child: TextField(controller: kodC, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Hafız Kardeşim kodu'))),
                TextButton(
                  onPressed: () async {
                    final r = await HocaService.koddanBul(kodC.text.trim().toUpperCase());
                    if (!c.mounted) return;
                    if (r == null) {
                      showSnack(c, 'Bu kodla üye bulunamadı.');
                    } else {
                      Navigator.pop(c, r);
                    }
                  },
                  child: const Text('Bul'),
                ),
              ]),
            ),
            for (final h in adaylar)
              ListTile(
                leading: Icon(h.gozcu ? Icons.verified : Icons.person_outline),
                title: Text(h.ad),
                subtitle: Text('${h.sayi} öğrenci'),
                onTap: () => Navigator.pop(c, (h.uid, h.ad)),
              ),
          ]),
        ),
      ),
    );
    if (secilen == null || !context.mounted) return;
    await runGuarded(context, () => Hocalik.yardimciEkle(x, secilen.$1, secilen.$2, me.gender), success: '${secilen.$2} yardımcı atandı');
  }
}

/// Sınıfın günün dersi: hoca ya da yardımcı verir; öğrenci okur.
class _GununDersi extends StatelessWidget {
  const _GununDersi({required this.sinif, required this.me, required this.yonetir});
  final Sinif sinif;
  final AppUser me;
  final bool yonetir;

  List<int> get _ayetler {
    final p = (sinif.odev?['p'] ?? const []) as List;
    return [
      for (var i = 0; i + 1 < p.length; i += 2)
        for (var k = p[i] as int; k <= (p[i + 1] as int); k++) k
    ];
  }

  void _dersVer(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SecEkrani(
          baslik: '${sinif.ad} · günün dersi',
          dugme: 'Sınıfa ders olarak ver',
          gizlemeSor: false,
          onSec: (c, l) async {
            final notC = TextEditingController();
            final not = await showDialog<String>(
              context: c,
              builder: (d) => AlertDialog(
                title: Text('Ders: ${Kuran.etiketListe(l)}'),
                content: TextField(controller: notC, maxLines: 3, decoration: const InputDecoration(hintText: 'Not (isteğe bağlı)')),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
                  TextButton(onPressed: () => Navigator.pop(d, notC.text.trim()), child: const Text('Gönder')),
                ],
              ),
            );
            if (not == null || !c.mounted) return;
            var n = 0;
            final ok = await runGuarded(c, () async => n = await Hocalik.dersVer(sinif, me.id, l, Kuran.etiketListe(l), not));
            if (ok && c.mounted) {
              showSnack(c, 'Ders $n öğrenciye gönderildi');
              secimiKapat(c);
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = sinif.odev;
    final ayetler = _ayetler;
    return OrnateCard(
      highlight: o != null,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('GÜNÜN DERSİ', style: AppText.label()),
        const SizedBox(height: 4),
        if (o == null)
          Text(yonetir ? 'Henüz ders verilmedi.' : 'Hocan henüz ders vermedi.', style: AppText.body(14, color: AppColors.muted))
        else ...[
          Text('📌 ${o['etiket'] ?? ''}', style: AppText.body(15.5, weight: FontWeight.w700, color: AppColors.goldLight)),
          if ((o['not'] ?? '').toString().isNotEmpty) Text('${o['not']}', style: AppText.body(13)),
          if (o['ts'] is Timestamp)
            Text('${sinif.isim('${o['veren'] ?? ''}').isEmpty ? '' : '${sinif.isim('${o['veren']}')} · '}${formatDateTime((o['ts'] as Timestamp).toDate())}',
                style: AppText.body(12, color: AppColors.muted)),
        ],
        if (!yonetir && o != null && ayetler.isNotEmpty) ...[
          const SizedBox(height: 6),
          GoldButton(
            label: 'Dersi oku ve gönder',
            icon: Icons.mic,
            onPressed: () => ezberAc(context, ayetler, 'ses', odev: Hocalik.bagOf(sinif, me.id)),
          ),
          TeslimKarti(bag: Hocalik.bagOf(sinif, me.id), hocayim: false),
        ],
        if (yonetir)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(onPressed: () => _dersVer(context), icon: const Icon(Icons.assignment_outlined), label: Text(o == null ? 'Ders ver' : 'Yeni ders ver')),
          ),
      ]),
    );
  }
}

/// Hoca / yardımcı görünümünde bir öğrenci: dersi bitirdi mi, okuma sesi, not ver, notlar.
class _OgrenciSatiri extends StatelessWidget {
  const _OgrenciSatiri({required this.sinif, required this.ogrenci, required this.me});
  final Sinif sinif;
  final String ogrenci;
  final AppUser me;

  @override
  Widget build(BuildContext context) {
    final hoca = sinif.hoca == me.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: OrnateCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.person_outline, color: AppColors.goldLight),
            const SizedBox(width: 10),
            Expanded(child: Text(sinif.isim(ogrenci), style: AppText.body(15.5, weight: FontWeight.w700))),
            TextButton.icon(
              onPressed: () => notVerPenceresi(context, sinif, me, ogrenci),
              icon: const Icon(Icons.grade_outlined, size: 18),
              label: const Text('Not ver'),
            ),
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'notlar') {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => _NotlarEkrani(sinif: sinif, ogrenci: ogrenci, me: me)));
                } else if (v == 'cikar') {
                  await runGuarded(context, () => Hocalik.cikar(sinif, ogrenci), success: '${sinif.isim(ogrenci)} sınıftan çıkarıldı');
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'notlar', child: Text('Notları')),
                if (hoca) const PopupMenuItem(value: 'cikar', child: Text('Sınıftan çıkar')),
              ],
            ),
          ]),
          if (sinif.odev != null)
            TeslimKarti(bag: Hocalik.bagOf(sinif, ogrenci), hocayim: true, silebilir: hoca),
        ]),
      ),
    );
  }
}

Future<void> notVerPenceresi(BuildContext context, Sinif s, AppUser me, String ogrenci) async {
  var derece = 'iyi';
  final c = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => StatefulBuilder(
      builder: (d, setD) => AlertDialog(
        title: Text('${s.isim(ogrenci)} için not'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in DersNotu.dereceler.entries)
              ChoiceChip(label: Text(e.value), selected: derece == e.key, onSelected: (_) => setD(() => derece = e.key)),
          ]),
          const SizedBox(height: 10),
          TextField(controller: c, maxLines: 3, maxLength: 500, decoration: const InputDecoration(hintText: 'Açıklama (isteğe bağlı)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Kaydet')),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  await runGuarded(context, () => Hocalik.notVer(s, me, ogrenci, derece, c.text), success: 'Not kaydedildi');
}

class _NotlarEkrani extends StatelessWidget {
  const _NotlarEkrani({required this.sinif, required this.ogrenci, required this.me});
  final Sinif sinif;
  final String ogrenci;
  final AppUser me;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('${sinif.isim(ogrenci)} · notlar')),
        body: PatternBackground(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [_NotListesi(sinif: sinif, ogrenci: ogrenci, me: me)]),
        ),
      );
}

class _NotListesi extends StatelessWidget {
  const _NotListesi({required this.sinif, required this.ogrenci, required this.me});
  final Sinif sinif;
  final String ogrenci;
  final AppUser me;
  @override
  Widget build(BuildContext context) => StreamBuilder<List<DersNotu>>(
        stream: Hocalik.notlar(sinif, ogrenci: ogrenci),
        builder: (context, s) {
          if (s.hasError) return Text(errorText(s.error!), style: AppText.body(13));
          final l = s.data ?? const <DersNotu>[];
          if (l.isEmpty) return Text('Henüz not yok.', style: AppText.body(13, color: AppColors.muted));
          return Column(children: [
            for (final n in l)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OrnateCard(
                  padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(n.dereceAdi, style: AppText.body(15, weight: FontWeight.w700, color: AppColors.goldLight)),
                        if (n.metin.isNotEmpty) Text(n.metin, style: AppText.body(13.5)),
                        Text('${n.verenAd}${n.ts == null ? '' : ' · ${formatDateTime(n.ts!)}'}', style: AppText.body(12, color: AppColors.muted)),
                      ]),
                    ),
                    if (n.veren == me.id || sinif.hoca == me.id)
                      IconButton(
                        tooltip: 'Sil',
                        icon: Icon(Icons.delete_outline, color: AppColors.muted),
                        onPressed: () => runGuarded(context, () => Hocalik.notSil(sinif, n)),
                      ),
                  ]),
                ),
              ),
          ]);
        },
      );
}
