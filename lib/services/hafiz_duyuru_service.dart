import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../utils/format.dart';
import 'push_service.dart';
import 'settings_service.dart';

/// Hafız Kardeşim yöneticisinden herkese genel mesaj (duyuru).
///
/// Hatim Kardeşim'in duyurularından tamamen ayrıdır (başka koleksiyon, başka bildirim konusu):
///  1. Yönetici Yönetim › Duyuru'dan yazar; mesaj `hafizDuyurular` koleksiyonuna yazılır
///     (yalnız yönetici yazabilir, üyeler okur).
///  2. Hafız Kardeşim bildirim sunucusu (cloudflare/bildirim, /bildir tur=duyuru) belgeyi okur,
///     yazanın yönetici olduğunu denetler ve "hafiz-duyuru" konusuna abone bütün telefonlara
///     "Hafız Kardeşim" başlıklı bildirim gönderir.
///  3. Uygulama açılınca son duyuru, görülmediyse ana sayfadaki Gündem şeridinde de görünür.
///  4. İsteğe bağlı "ilgili yer" (hedef): duyurunun içindeki "İlgili yere git" düğmesi uygulamanın
///     o bölümünü açar. Yönetici gönderdikten sonra da değiştirebilir.
class HafizDuyuru {
  HafizDuyuru(this.id, this.metin, this.at, this.hedef);
  final String id, metin, hedef;
  final DateTime? at;
}

class HafizDuyuruService {
  HafizDuyuruService._();

  static const konu = 'hafiz-duyuru';
  static const baslik = 'Hafız Kardeşim';
  static final _col = FirebaseFirestore.instance.collection('hafizDuyurular');

  static HafizDuyuru _of(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? {};
    final t = m['at'];
    return HafizDuyuru(d.id, (m['text'] ?? '') as String, t is Timestamp ? t.toDate() : null, (m['hedef'] ?? '') as String);
  }

  static Future<HafizDuyuru?> tek(String id) async {
    try {
      final d = await _col.doc(id).get();
      return d.exists ? _of(d) : null;
    } catch (_) {
      return null;
    }
  }

  static Stream<List<HafizDuyuru>> son({int limit = 20}) =>
      _col.orderBy('at', descending: true).limit(limit).snapshots().map((s) => s.docs.map(_of).toList());

  static String? get _goruldu => SettingsService.prefs.getString('hafizDuyuruGoruldu');
  static Future<void> gorulduYap(String id) => SettingsService.prefs.setString('hafizDuyuruGoruldu', id);

  /// Ana sayfada gösterilecek görülmemiş son duyuru (en fazla 14 günlük).
  static Stream<HafizDuyuru?> gorulmemis() => son(limit: 1).map((l) {
        if (l.isEmpty) return null;
        final d = l.first;
        if (d.id == _goruldu) return null;
        if (d.at != null && DateTime.now().difference(d.at!) > const Duration(days: 14)) return null;
        return d;
      });

  /// Yönetici: mesajı kaydeder ve herkese bildirim gönderir. Bildirim gönderilemezse hata verir
  /// (mesaj yine de uygulama içinde görünür).
  static Future<void> gonder(String metin, {String hedef = ''}) async {
    final t = metin.trim();
    if (t.isEmpty) throw HatimException('Mesaj boş olamaz.');
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) throw HatimException('Oturum yok.');
    final ref = await _col.add({
      'text': t,
      'at': FieldValue.serverTimestamp(),
      'by': u.uid,
      if (hedef.trim().isNotEmpty) 'hedef': hedef.trim(),
    });
    final url = await PushService.sunucuAdresi();
    if (url == null) {
      throw HatimException('Mesaj uygulamada yayınlandı. Telefon bildirimi için bildirim sunucusu henüz kurulmadı.');
    }
    final tok = await u.getIdToken(true);
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final r = await c.postUrl(Uri.parse('$url/bildir'));
      r.headers.set('authorization', 'Bearer $tok');
      r.headers.contentType = ContentType.json;
      r.add(utf8.encode(jsonEncode({'tur': 'duyuru', 'id': ref.id})));
      final s = await r.close().timeout(const Duration(seconds: 20));
      final govde = await s.transform(utf8.decoder).join();
      Map<String, dynamic> j = {};
      try {
        j = jsonDecode(govde) as Map<String, dynamic>;
      } catch (_) {}
      if (s.statusCode != 200 || j['ok'] != true || j['atlandi'] != null || j['hata'] != null) {
        throw HatimException('Mesaj uygulamada yayınlandı ama telefon bildirimi gönderilemedi (${j['hata'] ?? j['atlandi'] ?? s.statusCode}).');
      }
    } finally {
      c.close(force: true);
    }
  }

  /// Yönetici: ilgili yeri değiştirir (boşsa kaldırır).
  static Future<void> hedefYap(String id, String hedef) =>
      _col.doc(id).update({'hedef': hedef.trim().isEmpty ? FieldValue.delete() : hedef.trim()});

  /// Yönetici: duyuruyu kaldırır (gönderilmiş bildirimler geri alınamaz).
  static Future<void> sil(String id) => _col.doc(id).delete();
}

/// Duyurudaki "İlgili yere git" düğmesinin açabileceği yerler. Biçim: "ad" ya da "ad:değer".
class HafizHedef {
  HafizHedef._();

  /// (ad, yöneticiye görünen açıklama, değer gerekir mi, değer ipucu)
  static const secenekler = <(String, String, bool, String)>[
    ('', 'Yok (yalnızca mesaj)', false, ''),
    ('ezber', 'Ezber Oku', false, ''),
    ('sure', 'Ezber Oku: belirli sure', true, 'Sure numarası (1-114)'),
    ('kardes', 'Kardeşime Dinlet', false, ''),
    ('dinle', 'Dinle & Tekrarla', false, ''),
    ('bul', 'Sesle Bul', false, ''),
    ('program', 'Hafızlık Programı', false, ''),
    ('ilerleme', 'İlerlemem', false, ''),
    ('hata', 'Hata Defteri', false, ''),
    ('gecmis', 'Ders Geçmişim', false, ''),
    ('hoca', 'Hoca – Öğrenci', false, ''),
    ('arkadas', 'Arkadaşlar', false, ''),
    ('sesli', 'Sesli Kur\'an', false, ''),
    ('kible', 'Kıble pusulası', false, ''),
    ('etkinlik', 'Etkinlik ve Duyurular', false, ''),
    ('ezberayar', 'Ezber ayarları', false, ''),
    ('ayarlar', 'Uygulama ayarları', false, ''),
    ('yedek', 'Yedekleme', false, ''),
    ('profil', 'Profilim', false, ''),
    ('destek', 'Destek ve İletişim', false, ''),
    ('yardim', 'Nasıl kullanılır', false, ''),
    ('link', 'İnternet bağlantısı', true, 'https://…'),
  ];

  static String tur(String h) => h.split(':').first;
  static String deger(String h) {
    final i = h.indexOf(':');
    return i < 0 ? '' : h.substring(i + 1);
  }

  static String etiket(String h) {
    if (h.isEmpty) return '';
    final o = secenekler.where((o) => o.$1 == tur(h)).firstOrNull;
    if (o == null) return h;
    final v = deger(h);
    return v.isEmpty ? o.$2 : '${o.$2}: $v';
  }
}
