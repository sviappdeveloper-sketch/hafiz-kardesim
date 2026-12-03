import 'package:flutter/material.dart';

import '../hafiz/hocalik.dart';
import '../models/constants.dart';
import '../models/models.dart';
import '../services/admin_service.dart';
import '../services/hafiz_duyuru_service.dart';
import '../services/hafiz_duzen_service.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ornaments.dart';

/// Yönetim › Ana ekran (Hafız Kardeşim): bölümlerin sırası ve görünürlüğü, Gündem şeridindeki
/// kartlar ve menü düğmeleri (sıra, görünürlük, ad). Kaydedince bütün üyelerde uygulama
/// güncellemesi gerekmeden uygulanır. Hatim Kardeşim'in ana ekran ayarından ayrıdır.
class AdminAnaEkran extends StatefulWidget {
  const AdminAnaEkran({super.key});
  @override
  State<AdminAnaEkran> createState() => _AdminAnaEkranState();
}

class _AdminAnaEkranState extends State<AdminAnaEkran> {
  late List<String> _bolum, _gundem, _menu;
  late Set<String> _gBolum, _gGundem, _gMenu;
  late Map<String, String> _adlar;
  bool _mesgul = false, _degisti = false;

  static const _bolumBilgi = <String, (IconData, String)>{
    'ozet': (Icons.donut_large_rounded, 'Günlük hedef ve sayılar'),
    'gundem': (Icons.view_carousel_outlined, 'Gündem şeridi (yana kayan kartlar)'),
    'menu': (Icons.grid_view_rounded, 'Menü düğmeleri'),
    'ezan': (Icons.mosque_outlined, 'Ezan vakitleri'),
  };

  static const _gundemBilgi = <String, (IconData, String)>{
    'davet': (Icons.podcasts_rounded, 'Canlı ders davetleri'),
    'duyuru': (Icons.campaign_outlined, 'Yönetici duyurusu'),
    'istek': (Icons.how_to_reg_outlined, 'Hoca/öğrenci istekleri'),
    'teslim': (Icons.task_alt, 'Öğrenci ödev teslimleri (hocaya)'),
    'odev': (Icons.assignment_outlined, 'Hocadan ödevler'),
    'program': (Icons.event_note_rounded, 'Hafızlık Programı'),
    'tekrar': (Icons.replay_circle_filled_outlined, 'Bugünün tekrarı'),
    'devam': (Icons.play_arrow_rounded, 'Devam et (son ders)'),
    'etkinlik': (Icons.celebration_outlined, 'Etkinlik ve Duyurular'),
  };

  static const _menuBilgi = <String, (IconData, String)>{
    'ezber': (Icons.mic_rounded, 'Ezber Oku'),
    'kardes': (Icons.handshake_outlined, 'Kardeşime Dinlet'),
    'hocama': (Icons.record_voice_over_outlined, 'Hocama Dinlet'),
    'dinle': (Icons.headphones_rounded, 'Dinle & Tekrarla'),
    'bul': (Icons.manage_search_rounded, 'Sesle Bul'),
    'hata': (Icons.menu_book_rounded, 'Hata Defteri'),
    'ilerleme': (Icons.insights_rounded, 'İlerlemem'),
    'gecmis': (Icons.history_rounded, 'Ders Geçmişim'),
  };

  /// Adı değiştirilebilenler: menü düğmeleri ve Etkinlik ve Duyurular kartı.
  static final _adiDegisir = {..._menuBilgi.keys, 'etkinlik'};

  @override
  void initState() {
    super.initState();
    _yukle(HafizDuzenService.duzen.value);
    HafizDuzenService.baslat();
    HafizDuzenService.duzen.addListener(_uzaktan);
  }

  @override
  void dispose() {
    HafizDuzenService.duzen.removeListener(_uzaktan);
    super.dispose();
  }

  void _uzaktan() {
    if (!_degisti && mounted) setState(() => _yukle(HafizDuzenService.duzen.value));
  }

  void _yukle(HafizDuzen d) {
    _bolum = d.tumBolumler;
    _gundem = d.tumGundem;
    _menu = d.tumMenu;
    _gBolum = {...d.gizliBolum};
    _gGundem = {...d.gizliGundem};
    _gMenu = {...d.gizliMenu};
    _adlar = {...d.adlar};
  }

  void _degis(VoidCallback f) => setState(() {
        f();
        _degisti = true;
      });

  Future<void> _adDegistir(String id, String varsayilan) async {
    final c = TextEditingController(text: _adlar[id] ?? '');
    final v = await showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('Düğmenin adı', style: AppText.display(22)),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Varsayılan: $varsayilan. Boş bırakırsanız varsayılan ad kullanılır.', style: AppText.body(13, color: AppColors.muted)),
          const SizedBox(height: 10),
          TextField(controller: c, autofocus: true, maxLength: 30, decoration: InputDecoration(hintText: varsayilan)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(d, ''), child: const Text('Varsayılana dön')),
          TextButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Tamam')),
        ],
      ),
    );
    if (v == null) return;
    _degis(() {
      if (v.trim().isEmpty) {
        _adlar.remove(id);
      } else {
        _adlar[id] = v.trim();
      }
    });
  }

  Future<void> _kaydet() async {
    if (_gMenu.length >= _menu.length) {
      showSnack(context, 'En az bir menü düğmesi görünür olmalı.');
      return;
    }
    setState(() => _mesgul = true);
    final ok = await runGuarded(
      context,
      () => HafizDuzenService.kaydet(HafizDuzen(
        bolumler: _bolum,
        gizliBolum: _gBolum.toList(),
        gundem: _gundem,
        gizliGundem: _gGundem.toList(),
        menu: _menu,
        gizliMenu: _gMenu.toList(),
        adlar: _adlar,
      )),
      success: 'Ana ekran düzeni kaydedildi. Bütün üyelerde uygulanır.',
    );
    if (!mounted) return;
    setState(() {
      _mesgul = false;
      if (ok) _degisti = false;
    });
  }

  Widget _liste(List<String> ids, Set<String> gizli, Map<String, (IconData, String)> bilgi) {
    return ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      onReorder: (a, b) => _degis(() {
        if (b > a) b--;
        ids.insert(b, ids.removeAt(a));
      }),
      children: [
        for (var i = 0; i < ids.length; i++)
          Padding(
            key: ValueKey(ids[i]),
            padding: const EdgeInsets.only(bottom: 8),
            child: OrnateCard(
              padding: const EdgeInsets.fromLTRB(6, 2, 4, 2),
              child: Row(children: [
                ReorderableDragStartListener(
                  index: i,
                  child: Padding(padding: const EdgeInsets.all(10), child: Icon(Icons.drag_indicator_rounded, color: AppColors.muted)),
                ),
                Icon(bilgi[ids[i]]?.$1 ?? Icons.square_outlined, size: 20, color: AppColors.goldLight),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_adlar[ids[i]] ?? bilgi[ids[i]]?.$2 ?? ids[i],
                        style: AppText.body(14, weight: FontWeight.w600, color: gizli.contains(ids[i]) ? AppColors.muted : AppColors.ivory)),
                    if (_adlar[ids[i]] != null)
                      Text('Varsayılan: ${bilgi[ids[i]]?.$2 ?? ids[i]}', style: AppText.body(11, color: AppColors.muted)),
                  ]),
                ),
                if (_adiDegisir.contains(ids[i]))
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Adını değiştir',
                    onPressed: () => _adDegistir(ids[i], bilgi[ids[i]]?.$2 ?? ids[i]),
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Yukarı',
                  onPressed: i == 0 ? null : () => _degis(() => ids.insert(i - 1, ids.removeAt(i))),
                  icon: const Icon(Icons.keyboard_arrow_up_rounded),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Aşağı',
                  onPressed: i == ids.length - 1 ? null : () => _degis(() => ids.insert(i + 1, ids.removeAt(i))),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded),
                ),
                Switch(
                  value: !gizli.contains(ids[i]),
                  onChanged: (v) => _degis(() => v ? gizli.remove(ids[i]) : gizli.add(ids[i])),
                ),
              ]),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 40), children: [
      Text(
        'Burada yaptığınız değişiklikler kaydedilince bütün üyelerin Hafız Kardeşim ana sayfasında uygulanır; uygulama '
        'güncellemesi gerekmez. Sürükleyerek ya da oklarla sıralayın, anahtarla gizleyin, kalemle adını değiştirin. '
        'Ana sayfa kaymaz: menü düğmeleri kalan yeri doldurur.',
        style: AppText.body(13, color: AppColors.muted),
      ),
      const SizedBox(height: 16),
      const SectionTitle('Ana sayfa bölümleri'),
      const SizedBox(height: 10),
      _liste(_bolum, _gBolum, _bolumBilgi),
      const SizedBox(height: 16),
      const SectionTitle('Gündem şeridi'),
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text('Kart yalnız o an gösterecek bir şey varsa çıkar (ör. davet, ödev).', style: AppText.body(12.5, color: AppColors.muted)),
      ),
      _liste(_gundem, _gGundem, _gundemBilgi),
      const SizedBox(height: 16),
      const SectionTitle('Menü düğmeleri'),
      const SizedBox(height: 10),
      _liste(_menu, _gMenu, _menuBilgi),
      const SizedBox(height: 22),
      GoldButton(label: 'Kaydet ve herkese uygula', icon: Icons.check, busy: _mesgul, onPressed: _degisti ? _kaydet : null),
      const SizedBox(height: 8),
      Center(
        child: TextButton.icon(
          onPressed: () => _degis(() => _yukle(const HafizDuzen())),
          icon: const Icon(Icons.restart_alt),
          label: const Text('Varsayılan düzene dön'),
        ),
      ),
    ]);
  }
}

/// Yönetici: duyurunun "İlgili yere git" düğmesinin açacağı yeri seçer. İptalde null döner.
Future<String?> hafizHedefSec(BuildContext context, String simdiki) {
  var tur = HafizHedef.tur(simdiki);
  if (!HafizHedef.secenekler.any((o) => o.$1 == tur)) tur = '';
  final deger = TextEditingController(text: HafizHedef.deger(simdiki));
  return showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(builder: (c, setD) {
      final s = HafizHedef.secenekler.firstWhere((o) => o.$1 == tur);
      return AlertDialog(
        title: Text('İlgili yer', style: AppText.display(22)),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Duyuruyu açan üye "İlgili yere git" düğmesine basınca burası açılır.', style: AppText.body(13, color: AppColors.muted)),
            const SizedBox(height: 10),
            DropdownButton<String>(
              isExpanded: true,
              value: tur,
              items: [for (final o in HafizHedef.secenekler) DropdownMenuItem(value: o.$1, child: Text(o.$2, style: AppText.body(14)))],
              onChanged: (v) => setD(() => tur = v ?? ''),
            ),
            if (s.$3)
              TextField(
                controller: deger,
                keyboardType: tur == 'link' ? TextInputType.url : TextInputType.number,
                decoration: InputDecoration(labelText: s.$4),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
          TextButton(
            onPressed: () {
              final v = deger.text.trim();
              if (s.$3 && v.isEmpty) return;
              Navigator.pop(c, tur.isEmpty ? '' : (s.$3 ? '$tur:$v' : tur));
            },
            child: const Text('Tamam'),
          ),
        ],
      );
    }),
  );
}

/// Yönetim › Duyuru: bütün Hafız Kardeşim üyelerine "Hafız Kardeşim" başlıklı bildirim.
class AdminDuyuru extends StatefulWidget {
  const AdminDuyuru({super.key});
  @override
  State<AdminDuyuru> createState() => _AdminDuyuruState();
}

class _AdminDuyuruState extends State<AdminDuyuru> {
  final _metin = TextEditingController();
  bool _mesgul = false;
  String _hedef = '';

  Future<void> _gonder() async {
    final t = _metin.text.trim();
    if (t.isEmpty) {
      showSnack(context, 'Önce mesajı yazın.');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Herkese gönderilsin mi?', style: AppText.display(22)),
        content: Text(
            'Hafız Kardeşim\'i kullanan herkese "${HafizDuyuruService.baslik}" başlıklı bildirim gider:\n\n$t'
            '${_hedef.isEmpty ? '' : '\n\nİlgili yer: ${HafizHedef.etiket(_hedef)}'}',
            style: AppText.body(14)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Gönder')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _mesgul = true);
    final tamam = await runGuarded(context, () => HafizDuyuruService.gonder(t, hedef: _hedef), success: 'Mesaj herkese gönderildi.');
    if (!mounted) return;
    setState(() {
      _mesgul = false;
      if (tamam) _hedef = '';
    });
    if (tamam) _metin.clear();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Herkese genel mesaj', style: AppText.display(22)),
      const SizedBox(height: 6),
      Text(
          'Yazdığınız mesaj Hafız Kardeşim üyelerinin telefonuna "${HafizDuyuruService.baslik}" başlığıyla bildirim olarak gider '
          've uygulama açılınca ana sayfanın Gündem şeridinde de görünür. Hatim Kardeşim duyurularından ayrıdır.',
          style: AppText.body(13, color: AppColors.muted)),
      const SizedBox(height: 14),
      TextField(
        controller: _metin,
        maxLines: 6,
        maxLength: 1000,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Mesajınız'),
      ),
      OrnateCard(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        onTap: () async {
          final h = await hafizHedefSec(context, _hedef);
          if (h != null && mounted) setState(() => _hedef = h);
        },
        child: Row(children: [
          Icon(Icons.place_outlined, color: AppColors.goldLight),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('İlgili yer (isteğe bağlı)', style: AppText.body(14, weight: FontWeight.w700)),
              Text(_hedef.isEmpty ? 'Yok: yalnızca mesaj gösterilir' : HafizHedef.etiket(_hedef), style: AppText.body(12.5, color: AppColors.muted)),
            ]),
          ),
          Icon(Icons.edit_outlined, color: AppColors.muted),
        ]),
      ),
      const SizedBox(height: 10),
      GoldButton(label: 'Herkese gönder', icon: Icons.campaign_outlined, busy: _mesgul, onPressed: _gonder),
      const SizedBox(height: 24),
      Text('Gönderilenler', style: AppText.label()),
      const SizedBox(height: 8),
      StreamBuilder<List<HafizDuyuru>>(
        stream: HafizDuyuruService.son(),
        builder: (context, s) {
          if (s.hasError) return Text(errorText(s.error!), style: AppText.body(13));
          final l = s.data ?? const <HafizDuyuru>[];
          if (l.isEmpty) return Text('Henüz mesaj gönderilmedi.', style: AppText.body(13, color: AppColors.muted));
          return Column(children: [
            for (final d in l)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OrnateCard(
                  padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (d.at != null) Text(formatDateTime(d.at!), style: AppText.body(12, color: AppColors.muted)),
                        Text(d.metin, style: AppText.body(14)),
                        if (d.hedef.isNotEmpty)
                          Text('İlgili yer: ${HafizHedef.etiket(d.hedef)}',
                              style: AppText.body(12, color: AppColors.gold, weight: FontWeight.w600)),
                      ]),
                    ),
                    IconButton(
                      tooltip: 'İlgili yeri değiştir',
                      icon: Icon(Icons.place_outlined, color: AppColors.goldLight),
                      onPressed: () async {
                        final h = await hafizHedefSec(context, d.hedef);
                        if (h == null || !context.mounted) return;
                        await runGuarded(context, () => HafizDuyuruService.hedefYap(d.id, h), success: 'İlgili yer kaydedildi.');
                      },
                    ),
                    IconButton(
                      tooltip: 'Uygulamadan kaldır',
                      icon: Icon(Icons.delete_outline, color: AppColors.danger),
                      onPressed: () => runGuarded(context, () => HafizDuyuruService.sil(d.id), success: 'Mesaj kaldırıldı.'),
                    ),
                  ]),
                ),
              ),
          ]);
        },
      ),
    ]);
  }
}

/// Yönetim › Gözcüler: hafızların gözcülük istekleri, onaylı gözcüler, teklifler ve
/// "Hoca listesinde yalnız gözcüler görünsün" ayarı.
class AdminGozculer extends StatelessWidget {
  const AdminGozculer({super.key});

  Future<void> _teklif(BuildContext context) async {
    final uyeler = await AdminService.members().first;
    final adaylar = uyeler.where((u) => u.hafizRol == HafizRol.hafiz && u.hafizGozcu != Gozcu.onayli && u.hafizGozcu != Gozcu.teklif).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    if (!context.mounted) return;
    final ara = ValueNotifier<String>('');
    final u = await showModalBottomSheet<AppUser>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.ink,
      builder: (c) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(c).size.height * .75,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                autofocus: true,
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Hafız ara'),
                onChanged: (v) => ara.value = v.toLowerCase(),
              ),
            ),
            Expanded(
              child: ValueListenableBuilder<String>(
                valueListenable: ara,
                builder: (c, q, _) {
                  final l = adaylar.where((x) => q.isEmpty || x.name.toLowerCase().contains(q)).toList();
                  if (l.isEmpty) return Center(child: Text('Hafız bulunamadı.', style: AppText.body(14, color: AppColors.muted)));
                  return ListView(children: [
                    for (final x in l)
                      ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: Text(x.name),
                        subtitle: Text(Gender.label(x.gender)),
                        onTap: () => Navigator.pop(c, x),
                      ),
                  ]);
                },
              ),
            ),
          ]),
        ),
      ),
    );
    if (u == null || !context.mounted) return;
    await runGuarded(context, () => Hocalik.yoneticiGozcu(u.id, Gozcu.teklif),
        success: '${u.name} için gözcülük teklifi gönderildi. Kabul edince gözcü olur.');
  }

  Widget _liste(String durum, String bos, List<(String, IconData, String)> isler) => StreamBuilder<List<AppUser>>(
        stream: Hocalik.gozcuDurumundakiler(durum),
        builder: (context, s) {
          if (s.hasError) return Text(errorText(s.error!), style: AppText.body(13));
          final l = s.data ?? const <AppUser>[];
          if (l.isEmpty) return Text(bos, style: AppText.body(13, color: AppColors.muted));
          return Column(children: [
            for (final u in l)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OrnateCard(
                  padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(u.name, style: AppText.body(15, weight: FontWeight.w700)),
                        Text(Gender.label(u.gender), style: AppText.body(12, color: AppColors.muted)),
                      ]),
                    ),
                    for (final i in isler)
                      IconButton(
                        tooltip: i.$3,
                        icon: Icon(i.$2, color: i.$1 == Gozcu.onayli ? AppColors.done : AppColors.danger),
                        onPressed: () => runGuarded(context, () => Hocalik.yoneticiGozcu(u.id, i.$1), success: '${u.name}: ${i.$3}'),
                      ),
                  ]),
                ),
              ),
          ]);
        },
      );

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 40), children: [
      Text(
        'Gözcü, yöneticinin onayladığı hafızdır; hoca listesinde ✓ Gözcü rozetiyle görünür. Hafızlar istek gönderir ya da '
        'sen teklif edersin. Aşağıdaki ayar açıkken hoca listesinde yalnız gözcüler görünür; kapalıyken "Ders vermeye / '
        'takip etmeye hazırım" diyen bütün hafızlar görünür. Liste her zaman yalnız aynı cinsiyete görünür.',
        style: AppText.body(13, color: AppColors.muted),
      ),
      const SizedBox(height: 8),
      StreamBuilder<bool>(
        stream: Hocalik.gozcuOnayi(),
        builder: (context, s) => OrnateCard(
          padding: const EdgeInsets.fromLTRB(14, 4, 8, 4),
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: s.data ?? false,
            onChanged: (v) => runGuarded(context, () => Hocalik.gozcuOnayiYap(v),
                success: v ? 'Hoca listesinde artık yalnız gözcüler görünür' : 'Hazır olan bütün hafızlar listede görünür'),
            title: Text('Gözcü onayı gereksin', style: AppText.body(15, weight: FontWeight.w700)),
            subtitle: Text('Açıksa yalnız onaylı gözcüler ders verebilir / takip edebilir', style: AppText.body(12, color: AppColors.muted)),
          ),
        ),
      ),
      const SizedBox(height: 10),
      GoldButton(label: 'Bir hafıza gözcülük teklif et', icon: Icons.verified_outlined, outlined: true, onPressed: () => _teklif(context)),
      const SizedBox(height: 16),
      const SectionTitle('Gözcülük istekleri'),
      _liste(Gozcu.istek, 'Bekleyen istek yok.', const [(Gozcu.onayli, Icons.check_circle_outline, 'Onayla'), (Gozcu.red, Icons.cancel_outlined, 'Reddet')]),
      const SizedBox(height: 12),
      const SectionTitle('Gözcüler'),
      _liste(Gozcu.onayli, 'Henüz gözcü yok.', const [('', Icons.remove_circle_outline, 'Gözcülükten al')]),
      const SizedBox(height: 12),
      const SectionTitle('Cevap bekleyen teklifler'),
      _liste(Gozcu.teklif, 'Bekleyen teklif yok.', const [('', Icons.undo, 'Teklifi geri al')]),
    ]);
  }
}

/// Yönetim sekme başlığı: bekleyen gözcülük isteği sayısıyla.
class AdminGozcuSekmesi extends StatelessWidget {
  const AdminGozcuSekmesi({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<List<AppUser>>(
        stream: Hocalik.gozcuDurumundakiler(Gozcu.istek),
        builder: (context, s) {
          final n = s.data?.length ?? 0;
          return Text(n > 0 ? 'Gözcüler ($n)' : 'Gözcüler');
        },
      );
}
