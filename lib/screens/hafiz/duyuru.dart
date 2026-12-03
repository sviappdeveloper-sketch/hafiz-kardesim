import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../hafiz/kuran.dart';
import '../../models/models.dart';
import '../../services/hafiz_duyuru_service.dart';
import '../../services/support_service.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/ornaments.dart';
import '../audio_quran_screen.dart';
import '../profile_screen.dart';
import '../qibla_screen.dart';
import '../settings_screen.dart';
import '../support_screen.dart';
import 'ana.dart';
import 'bul.dart';
import 'dinle.dart';
import 'ilerleme.dart';
import 'oku.dart';
import 'program.dart';
import 'sec.dart';

/// Duyurunun tamamı: "Tamam" ve (varsa) "İlgili yere git".
class DuyuruEkrani extends StatelessWidget {
  const DuyuruEkrani({super.key, required this.duyuru, required this.me});
  final HafizDuyuru duyuru;
  final AppUser me;

  @override
  Widget build(BuildContext context) {
    HafizDuyuruService.gorulduYap(duyuru.id);
    final d = duyuru;
    return Scaffold(
      appBar: AppBar(title: const Text(HafizDuyuruService.baslik)),
      body: PatternBackground(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 40), children: [
          OrnateCard(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.campaign_outlined, color: AppColors.goldLight),
                const SizedBox(width: 10),
                Expanded(child: Text('Yöneticiden mesaj', style: AppText.label())),
                if (d.at != null) Text(formatDate(d.at!), style: AppText.body(12, color: AppColors.muted)),
              ]),
              const SizedBox(height: 12),
              SelectableText(d.metin, style: AppText.body(16, height: 1.55)),
            ]),
          ),
          const SizedBox(height: 16),
          if (d.hedef.isNotEmpty) ...[
            GoldButton(
              label: 'İlgili yere git',
              icon: Icons.arrow_forward_rounded,
              onPressed: () {
                Navigator.pop(context);
                HafizGit.ac(context, me, d.hedef);
              },
            ),
            const SizedBox(height: 8),
          ],
          GoldButton(label: 'Tamam', outlined: d.hedef.isNotEmpty, onPressed: () => Navigator.pop(context)),
        ]),
      ),
    );
  }
}

/// Duyurulardaki "ilgili yer" bağlantılarını açar.
class HafizGit {
  HafizGit._();

  /// Ana iskeletin alt sekmesini açar (1: Hoca – Öğrenci, 2: Arkadaşlar). HafizAna kurar.
  static void Function(int)? sekmeAc;

  static void ac(BuildContext context, AppUser me, String hedef) {
    final nav = Navigator.of(context);
    void it(Widget w) => nav.push(MaterialPageRoute(builder: (_) => w));
    final v = HafizHedef.deger(hedef);
    switch (HafizHedef.tur(hedef)) {
      case 'ezber':
      case 'kardes':
        final mod = HafizHedef.tur(hedef) == 'kardes' ? 'kardes' : 'ses';
        it(SecEkrani(
          baslik: mod == 'kardes' ? 'Kardeşime Dinlet' : 'Ezber Oku',
          onSec: (c, l) => Navigator.push(c, MaterialPageRoute(builder: (_) => OkuEkrani(ayetler: l, mod: mod))),
        ));
      case 'sure':
        final s = int.tryParse(v) ?? 0;
        if (s >= 1 && s <= 114 && Kuran.hazir) {
          it(OkuEkrani(ayetler: Kuran.aralik(Kuran.ix(s, 1), Kuran.ix(s, Kuran.ayetSayisi(s))), mod: 'ses'));
        }
      case 'dinle':
        it(SecEkrani(
          baslik: 'Dinle & Tekrarla',
          gizlemeSor: false,
          dugme: 'Dinlemeye başla',
          onSec: (c, l) => Navigator.push(c, MaterialPageRoute(builder: (_) => DinleEkrani(ayetler: l))),
        ));
      case 'bul':
        it(const BulEkrani());
      case 'program':
        it(const ProgramEkrani());
      case 'ilerleme':
        it(const IlerlemeEkrani());
      case 'hata':
        it(const HatalarEkrani());
      case 'gecmis':
        it(const GecmisEkrani());
      case 'hoca':
        sekmeAc?.call(1);
      case 'arkadas':
        sekmeAc?.call(2);
      case 'sesli':
        it(const AudioQuranScreen());
      case 'kible':
        it(const QiblaScreen());
      case 'etkinlik':
        it(const EtkinlikEkrani());
      case 'ezberayar':
        it(const HafizAyarEkrani());
      case 'ayarlar':
        it(const SettingsScreen());
      case 'yedek':
        it(const YedekEkrani());
      case 'profil':
        if (!me.isGuest) it(ProfileScreen(me: me));
      case 'destek':
        it(SupportScreen(me: me));
      case 'yardim':
        it(const YardimEkrani());
      case 'link':
        final u = Uri.tryParse(v);
        if (u != null && (u.scheme == 'https' || u.scheme == 'http')) launchUrl(u, mode: LaunchMode.externalApplication);
    }
  }
}

/// Etkinlik ve Duyurular: yönetici onaylayıp yayınladığı tanıtımlar (Yönetim › Etkinlik ve Duyurular).
class EtkinlikEkrani extends StatelessWidget {
  const EtkinlikEkrani({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Etkinlik ve Duyurular')),
      body: PatternBackground(
        child: StreamBuilder<List<Sponsor>>(
          stream: SupportService.activeSponsors(),
          builder: (context, s) {
            if (!s.hasData) return const LoadingView();
            final l = s.data!;
            if (l.isEmpty) {
              return const EmptyState(title: 'Şimdilik yok', message: 'Yeni etkinlik ve duyurular burada görünecek.');
            }
            return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 40), children: [
              for (final sp in l) ...[SponsorCard(sp), const SizedBox(height: 12)],
            ]);
          },
        ),
      ),
    );
  }
}
