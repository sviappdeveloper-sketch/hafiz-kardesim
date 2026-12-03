import 'package:flutter/material.dart';

import '../../hafiz/kayit.dart';
import '../../hafiz/program.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ornaments.dart';
import 'dinle.dart';
import 'oku.dart';

/// Hafızlık Programı: her gün Sabak (yeni ders), Sabki (yakın tekrar), Manzil (eski tekrar).
class ProgramEkrani extends StatelessWidget {
  const ProgramEkrani({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Kayit.i,
      builder: (context, _) {
        if (!Program.kurulu) return const ProgramKurEkrani();
        return const _ProgramGunu();
      },
    );
  }
}

class _ProgramGunu extends StatelessWidget {
  const _ProgramGunu();

  Future<void> _oku(BuildContext context, Gunluk g, Parca p) async {
    final bas = DateTime.now().millisecondsSinceEpoch;
    final hedef = p.ayetler;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => OkuEkrani(ayetler: hedef, mod: 'ses')));
    // Döndükten sonra: bu parçanın en az %90'ı okunduysa ve puan iyiyse kendiliğinden işaretle.
    final okunan = <int>{};
    var puanTop = 0, n = 0;
    for (final o in Kayit.i.gecmis) {
      if (o.ts < bas) break;
      if (o.tur != 'ses') continue;
      okunan.addAll(o.ayetler);
      puanTop += o.puan;
      n++;
    }
    if (n == 0 || !context.mounted) return;
    final kapsanan = hedef.where(okunan.contains).length;
    final puan = puanTop ~/ n;
    final tamam = kapsanan >= hedef.length * .9 && puan >= 70;
    if (tamam) Program.isaretle(Program.bugun(), p.id, true);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(tamam
          ? 'Tamamlandı ✓ (%$puan)'
          : puan < 70
              ? 'Puan %$puan — biraz daha çalışıp tekrar oku. Hocana dinlettiysen elle işaretleyebilirsin.'
              : 'Parçanın tamamı okunmadı ($kapsanan/${hedef.length} ayet).'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final g = Program.bugun();
    final kalan = Program.kalanGun();
    final bitis = DateTime.now().add(Duration(days: kalan));
    const aylar = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Hafızlık Programı'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'ayar') {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const ProgramKurEkrani(duzenle: true)));
              } else if (v == 'nasil') {
                _nasil(context);
              } else if (v == 'sil') {
                final e = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: const Text('Program sıfırlansın mı?'),
                    content: const Text('Programdaki ilerlemen silinir. Ezber kayıtların ve ders geçmişin silinmez.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Vazgeç')),
                      TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Sıfırla')),
                    ],
                  ),
                );
                if (e == true) Program.sil();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'ayar', child: Text('Programı düzenle')),
              PopupMenuItem(value: 'nasil', child: Text('Nasıl çalışır?')),
              PopupMenuItem(value: 'sil', child: Text('Programı sıfırla')),
            ],
          ),
        ],
      ),
      body: PatternBackground(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          OrnateCard(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text('Hafızlık yolculuğun', style: AppText.body(15, weight: FontWeight.w700))),
                Text('%${(Program.oran * 100).toStringAsFixed(1).replaceAll('.', ',')}', style: AppText.number(20, color: AppColors.goldLight)),
              ]),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: Program.oran,
                  minHeight: 8,
                  backgroundColor: AppColors.inkDeep,
                  color: AppColors.gold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${Program.sayfaYazi(Program.ilerleme)} / ${Program.sayfaYazi(Program.toplam)} · '
                '${Program.yon == 'sondan' ? '30. cüzden başa doğru' : 'Fâtiha\'dan sona doğru'}',
                style: AppText.body(12.5, color: AppColors.muted),
              ),
              if (kalan > 0)
                Text('Bu hızla tahmini bitiş: ${aylar[bitis.month - 1]} ${bitis.year} (~$kalan gün)',
                    style: AppText.body(12.5, color: AppColors.gold)),
            ]),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('BUGÜN · ${g.tamamSayisi}/${g.hepsi.length} TAMAM', style: AppText.label()),
          ),
          if (g.hepsiBitti)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OrnateCard(
                highlight: true,
                padding: const EdgeInsets.all(14),
                child: Text('Bugünün dersleri bitti. Allah kabul etsin! 🌙', style: AppText.body(15, weight: FontWeight.w700)),
              ),
            ),
          _Bolum(
            baslik: '1 · Sabak — yeni ders',
            aciklama: g.sabak.isEmpty
                ? 'Tebrikler, programdaki bütün sayfaları ezberledin! Artık sabki ve manzil ile ezberini koru.'
                : 'Önce birkaç kez dinle, sonra bölüm bölüm ezberle ve oku. ${Program.sayfaYazi(g.sabakSay)}.',
            parcalar: g.sabak,
            g: g,
            oku: (p) => _oku(context, g, p),
            ikon: Icons.auto_stories_rounded,
          ),
          _Bolum(
            baslik: '2 · Sabki — yakın tekrar',
            aciklama: g.sabki.isEmpty
                ? 'Yeni dersten önceki sayfalar burada tekrar edilecek. Henüz yok.'
                : 'Yeni dersten hemen önceki ${Program.sayfaYazi(g.sabakBas - g.sabkiBas)}. Ezberden, akıcı oku.',
            parcalar: g.sabki,
            g: g,
            oku: (p) => _oku(context, g, p),
            ikon: Icons.replay_rounded,
          ),
          _Bolum(
            baslik: '3 · Manzil — eski tekrar',
            aciklama: g.manzil.isEmpty
                ? 'Ezberin sabki kısmını aşınca eski sayfaların sırayla tekrarı burada başlar.'
                : 'Eski ezberinden bugünün payı: ${Program.sayfaYazi(g.manzilSay)}. Yarın kaldığı yerden devam eder.',
            parcalar: g.manzil,
            g: g,
            oku: (p) => _oku(context, g, p),
            ikon: Icons.history_edu_rounded,
          ),
          const SizedBox(height: 6),
          Text(
            'Ezber Oku ile okuduğun parça %90 ve üzeri okunup puanın %70 ve üstündeyse kendiliğinden işaretlenir. '
            'Hocana ya da kardeşine dinlettiysen kutuyu kendin işaretleyebilirsin.',
            style: AppText.body(12, color: AppColors.muted),
          ),
        ]),
      ),
    );
  }
}

class _Bolum extends StatelessWidget {
  const _Bolum({required this.baslik, required this.aciklama, required this.parcalar, required this.g, required this.oku, required this.ikon});
  final String baslik, aciklama;
  final List<Parca> parcalar;
  final Gunluk g;
  final void Function(Parca) oku;
  final IconData ikon;

  @override
  Widget build(BuildContext context) {
    final ok = g.ok;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: OrnateCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(ikon, color: AppColors.goldLight, size: 22),
            const SizedBox(width: 8),
            Expanded(child: Text(baslik, style: AppText.body(15.5, weight: FontWeight.w700))),
          ]),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(aciklama, style: AppText.body(12.5, color: AppColors.muted)),
          ),
          for (final p in parcalar)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Row(children: [
                Checkbox(
                  value: ok.contains(p.id),
                  activeColor: AppColors.gold,
                  onChanged: (v) => Program.isaretle(g, p.id, v ?? false),
                ),
                Expanded(
                  child: Text(p.etiket,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.body(14,
                          weight: FontWeight.w600, color: ok.contains(p.id) ? AppColors.muted : AppColors.ivory)),
                ),
                IconButton(
                  tooltip: 'Dinle',
                  icon: Icon(Icons.headphones_rounded, color: AppColors.goldLight),
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DinleEkrani(ayetler: p.ayetler))),
                ),
                IconButton(
                  tooltip: 'Ezber Oku',
                  icon: Icon(Icons.mic_rounded, color: AppColors.goldLight),
                  onPressed: () => oku(p),
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}

void _nasil(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.ink,
    builder: (c) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .7,
      builder: (c, s) => ListView(controller: s, padding: const EdgeInsets.all(20), children: [
        Text('Sabak – Sabki – Manzil', style: AppText.display(20)),
        const SizedBox(height: 10),
        Text(
          'Hızlı hafız yetiştiren kurslarda kullanılan bu usulde her gün üç iş yapılır:\n\n'
          '• Sabak (yeni ders): Bugün ezberleyeceğin yeni sayfa(lar). Önce kâriden birkaç kez dinle, '
          'sonra ayet ayet ezberle, en sonda hepsini birden oku.\n\n'
          '• Sabki (yakın tekrar): Yeni dersten hemen önceki son sayfalar. Yeni ezber en çabuk burada unutulur; '
          'her gün akıcı okunur.\n\n'
          '• Manzil (eski tekrar): Daha eski ezberin her gün bir payı. Kaldığı yerden döner; böylece bütün ezber '
          'düzenli aralıklarla tekrar edilmiş olur.\n\n'
          'İpuçları: Yeni dersi sabah zihin dinçken çalış. Tekrarın, yeni dersten daha çok zaman alması normaldir. '
          'Her gün aynı mushaftan çalış. Bir günü kaçırırsan program kaldığın yerden devam eder; ama mümkünse '
          'manzili hiç aksatma.',
          style: AppText.body(14.5),
        ),
      ]),
    ),
  );
}

/// Programı kurma / düzenleme.
class ProgramKurEkrani extends StatefulWidget {
  const ProgramKurEkrani({super.key, this.duzenle = false});
  final bool duzenle;
  @override
  State<ProgramKurEkrani> createState() => _ProgramKurEkraniState();
}

class _ProgramKurEkraniState extends State<ProgramKurEkrani> {
  late String _yon = Program.kurulu ? Program.yon : 'bastan';
  late int _sb = Program.kurulu ? Program.sabakBirim : 2;
  late int _sk = Program.kurulu ? Program.sabkiSayfa : 10;
  late int _mz = Program.kurulu ? Program.manzilSayfa : 10;
  int _hazir = 0;

  Widget _secim<T>(String baslik, String alt, T deger, List<(T, String)> l, ValueChanged<T> f) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: OrnateCard(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(baslik, style: AppText.body(15, weight: FontWeight.w700)),
                Text(alt, style: AppText.body(12, color: AppColors.muted)),
              ]),
            ),
            DropdownButton<T>(
              value: deger,
              underline: const SizedBox(),
              dropdownColor: AppColors.ink,
              items: [for (final x in l) DropdownMenuItem(value: x.$1, child: Text(x.$2))],
              onChanged: (v) {
                if (v != null) setState(() => f(v));
              },
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final duzenle = widget.duzenle && Program.kurulu;
    return Scaffold(
      appBar: AppBar(title: Text(duzenle ? 'Programı düzenle' : 'Hafızlık Programı')),
      body: PatternBackground(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 40), children: [
          if (!duzenle) ...[
            Text('Sabak · Sabki · Manzil', style: AppText.display(22)),
            const SizedBox(height: 6),
            Text(
              'Her gün yeni ders, yakın tekrar ve eski tekrar. Program her sabah bugünün derslerini hazırlar; '
              'Ezber Oku ile okudukça kendiliğinden işaretlenir.',
              style: AppText.body(13.5, color: AppColors.muted),
            ),
            const SizedBox(height: 14),
            _secim('Nereden başlıyorsun?', 'Çocuklar ve yeni başlayanlar çoğu zaman 30. cüzden başlar', _yon,
                const [('bastan', 'Baştan (Fâtiha)'), ('sondan', 'Sondan (30. cüz)')], (v) => _yon = v),
            _secim('Ezberinde hazır olan', _yon == 'sondan' ? '30. cüzden geriye doğru' : '1. cüzden başlayarak', _hazir,
                [(0, 'Yok'), for (var c = 1; c <= 29; c++) (c, '$c cüz')], (v) => _hazir = v),
          ],
          _secim('Günlük yeni ders (sabak)', 'Başlangıçta az tut, alıştıkça artır', _sb,
              const [(1, 'Yarım sayfa'), (2, '1 sayfa'), (3, '1,5 sayfa'), (4, '2 sayfa'), (6, '3 sayfa')], (v) => _sb = v),
          _secim('Yakın tekrar (sabki)', 'Yeni dersten önceki son sayfalar', _sk,
              const [(5, 'Son 5 sayfa'), (10, 'Son 10 sayfa'), (20, 'Son 1 cüz')], (v) => _sk = v),
          _secim('Eski tekrar (manzil)', 'Her gün eski ezberden okunacak miktar', _mz,
              const [(5, 'Günde 5 sayfa'), (10, 'Günde yarım cüz'), (20, 'Günde 1 cüz'), (40, 'Günde 2 cüz')], (v) => _mz = v),
          const SizedBox(height: 6),
          Builder(builder: (_) {
            final gun = (Program.toplam / _sb).ceil();
            return Text('Bu ayarla yeni ders tek başına yaklaşık ${(gun / 30).round()} ayda biter (her gün çalışırsan).',
                style: AppText.body(12.5, color: AppColors.gold));
          }),
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: Icon(duzenle ? Icons.save_rounded : Icons.play_arrow_rounded),
            label: Text(duzenle ? 'Kaydet' : 'Programı başlat'),
            onPressed: () {
              if (duzenle) {
                Program.ayarla(sb: _sb, sk: _sk, mz: _mz);
                Navigator.pop(context);
              } else {
                Program.kur(yon: _yon, sb: _sb, sk: _sk, mz: _mz, hazirCuz: _hazir);
              }
            },
          ),
          if (!duzenle) ...[
            const SizedBox(height: 10),
            TextButton(onPressed: () => _nasil(context), child: const Text('Bu usul nasıl çalışır?')),
          ],
        ]),
      ),
    );
  }
}
