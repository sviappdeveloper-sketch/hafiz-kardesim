import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/models.dart';
import '../services/push_service.dart';
import '../utils/format.dart';
import 'hoca_service.dart';

/// Hoca listesindeki bir hafız ("Ders vermeye / takip etmeye hazırım").
class HocaKaydi {
  HocaKaydi(this.uid, this.m);
  final String uid;
  final Map<String, dynamic> m;
  String get ad => (m['ad'] ?? '') as String;
  String get gender => (m['gender'] ?? '') as String;
  bool get ders => m['ders'] == true;
  bool get takip => m['takip'] == true;
  bool get gozcu => m['gozcu'] == true;
  int get sayi => (m['sayi'] as num?)?.toInt() ?? 0;
  String get tanitim => (m['tanitim'] ?? '') as String;
  bool get hazir => ders || takip;
}

/// Talebelerin hocaya verdiği takdir: ortalama (1-5) ve sayısı.
class Takdir {
  const Takdir(this.ortalama, this.sayi);
  final double ortalama;
  final int sayi;

  /// Sıralama puanı: az oyla çok yükselmesin diye ortalama, oy sayısıyla yumuşatılır.
  double get derece => sayi == 0 ? 0 : (ortalama * sayi + 3.5 * 3) / (sayi + 3);
}

/// Sınıf: hocanın öğrencilerinden oluşan ders grubu.
class Sinif {
  Sinif(this.id, this.m);
  final String id;
  final Map<String, dynamic> m;
  String get hoca => m['hoca'] as String;
  String get ad => (m['ad'] ?? '') as String;
  List<String> get ogrenciler => [for (final x in (m['ogrenciler'] ?? const []) as List) '$x'];
  List<String> get yardimcilar => [for (final x in (m['yardimcilar'] ?? const []) as List) '$x'];
  List<String> get uyeler => [for (final x in (m['uyeler'] ?? const []) as List) '$x'];
  String isim(String uid) => (((m['adlar'] ?? const {}) as Map)[uid] ?? '') as String;
  Map<String, dynamic>? get odev => (m['odev'] as Map?)?.cast<String, dynamic>();
  bool yonetebilir(String me) => me == hoca || yardimcilar.contains(me);
}

/// Hocanın / yardımcının öğrenciye verdiği not.
class DersNotu {
  DersNotu(this.id, this.m);
  final String id;
  final Map<String, dynamic> m;
  String get ogrenci => (m['ogrenci'] ?? '') as String;
  String get veren => (m['veren'] ?? '') as String;
  String get verenAd => (m['verenAd'] ?? '') as String;
  String get derece => (m['derece'] ?? '') as String;
  String get metin => (m['metin'] ?? '') as String;
  DateTime? get ts => (m['ts'] as Timestamp?)?.toDate();

  static const dereceler = {'pekiyi': 'Pekiyi', 'iyi': 'İyi', 'orta': 'Orta', 'tekrar': 'Tekrar etmeli'};
  String get dereceAdi => dereceler[derece] ?? derece;
}

/// Gözcü durumu (users.hafizGozcu).
class Gozcu {
  Gozcu._();
  static const istek = 'istek', teklif = 'teklif', onayli = 'onayli', red = 'red';
  static String etiket(String d) => switch (d) {
        istek => 'İsteğin yönetici onayında',
        teklif => 'Yönetici seni gözcü olarak atamak istiyor',
        onayli => '✓ Gözcüsün',
        red => 'Gözcülük isteğin kabul edilmedi',
        _ => '',
      };
}

class Hocalik {
  Hocalik._();
  static final _db = FirebaseFirestore.instance;
  static CollectionReference<Map<String, dynamic>> get hocalar => _db.collection('hafizHocalar');
  static CollectionReference<Map<String, dynamic>> get siniflar => _db.collection('hafizSinif');
  static DocumentReference<Map<String, dynamic>> get ayar => _db.collection('app').doc('hafizAyar');
  static CollectionReference<Map<String, dynamic>> get users => _db.collection('users');

  // ---------------- ayar ----------------
  /// Gözcü onayı açık mı (açıksa yalnız yöneticinin onayladığı gözcüler hoca listesine çıkar).
  static Stream<bool> gozcuOnayi() => ayar.snapshots().map((d) => d.data()?['gozcuOnayi'] == true);
  static Future<void> gozcuOnayiYap(bool v) => ayar.set({'gozcuOnayi': v}, SetOptions(merge: true));

  // ---------------- gözcülük ----------------
  static Stream<String> gozcuDurumum(String uid) => users.doc(uid).snapshots().map((d) => (d.data()?['hafizGozcu'] ?? '') as String);
  static Future<void> gozcuIstegi(String uid, String durum) => users.doc(uid).update({'hafizGozcu': durum});

  /// Yönetici: gözcülük durumunu değiştirir. Gözcülük kalkar ve onay açıksa üye listeden de çıkar.
  static Future<void> yoneticiGozcu(String uid, String durum) async {
    await users.doc(uid).update({'hafizGozcu': durum});
    if (durum != Gozcu.onayli) {
      final d = await hocalar.doc(uid).get();
      if (d.exists) await hocalar.doc(uid).delete();
    }
  }

  static Stream<List<AppUser>> gozcuDurumundakiler(String durum) =>
      users.where('hafizGozcu', isEqualTo: durum).snapshots().map((s) => s.docs.map(AppUser.fromDoc).toList());

  // ---------------- hoca listesi ----------------
  static Stream<HocaKaydi?> kaydim(String uid) => hocalar.doc(uid).snapshots().map((d) => d.exists ? HocaKaydi(d.id, d.data()!) : null);

  /// "Hazırım" bilgisini yazar. Gözcü rozeti üyenin onaylı durumundan gelir.
  static Future<void> hazirim(AppUser me, {required bool ders, required bool takip, required String tanitim, required int sayi, required bool gozcu}) =>
      hocalar.doc(me.id).set({
        'ad': me.name,
        'gender': me.gender,
        'ders': ders,
        'takip': takip,
        'sayi': sayi,
        'gozcu': gozcu,
        'tanitim': tanitim.trim(),
        'at': FieldValue.serverTimestamp(),
      });

  /// Hocanın öğrenci sayısını günceller (yalnız kendi kaydı varsa).
  static Future<void> sayiYaz(AppUser me, int sayi, bool gozcu) async {
    try {
      final d = await hocalar.doc(me.id).get();
      if (!d.exists) return;
      final m = d.data()!;
      if (m['sayi'] == sayi && m['gozcu'] == gozcu && m['ad'] == me.name) return;
      await hocalar.doc(me.id).update({'sayi': sayi, 'gozcu': gozcu, 'ad': me.name});
    } catch (_) {}
  }

  static Future<void> listedenCik(String uid) => hocalar.doc(uid).delete();

  /// Aynı cinsiyetten, hazır olan hocalar (hanımlara hanım, beylere bey hocalar).
  static Stream<List<HocaKaydi>> liste(String gender) =>
      hocalar.where('gender', isEqualTo: gender).snapshots().map((s) => [for (final d in s.docs) HocaKaydi(d.id, d.data())]);

  // ---------------- takdir ----------------
  static Future<Takdir> takdir(String hoca) async {
    try {
      final a = await hocalar.doc(hoca).collection('takdir').aggregate(count(), average('puan')).get();
      return Takdir(a.getAverage('puan') ?? 0, a.count ?? 0);
    } catch (_) {
      return const Takdir(0, 0);
    }
  }

  static Future<int?> takdirim(String hoca, String me) async {
    final d = await hocalar.doc(hoca).collection('takdir').doc(me).get();
    return (d.data()?['puan'] as num?)?.toInt();
  }

  static Future<void> takdirEt(String hoca, String me, int puan) =>
      hocalar.doc(hoca).collection('takdir').doc(me).set({'puan': puan, 'at': FieldValue.serverTimestamp()});

  // ---------------- sınıflar ----------------
  static Stream<List<Sinif>> siniflarim(String me) => siniflar
      .where('uyeler', arrayContains: me)
      .snapshots()
      .map((s) => [for (final d in s.docs) Sinif(d.id, d.data())]..sort((a, b) => a.ad.compareTo(b.ad)));

  static Stream<Sinif?> sinif(String id) => siniflar.doc(id).snapshots().map((d) => d.exists ? Sinif(d.id, d.data()!) : null);

  static Future<void> sinifAc(AppUser me, String ad) async {
    final a = ad.trim();
    if (a.isEmpty) throw HatimException('Sınıfa bir ad ver.');
    await siniflar.add({
      'hoca': me.id,
      'ad': a.length > 60 ? a.substring(0, 60) : a,
      'ogrenciler': <String>[],
      'yardimcilar': <String>[],
      'uyeler': [me.id],
      'adlar': {me.id: me.name},
      'olusturma': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> sinifAdi(Sinif s, String ad) => siniflar.doc(s.id).update({'ad': ad.trim()});
  static Future<void> sinifSil(Sinif s) => siniflar.doc(s.id).delete();

  static Future<void> ogrenciEkle(Sinif s, String uid, String ad) async {
    if (s.ogrenciler.contains(uid)) return;
    if (s.ogrenciler.length >= 60) throw HatimException('Bir sınıfta en çok 60 öğrenci olabilir.');
    await siniflar.doc(s.id).update({
      'ogrenciler': FieldValue.arrayUnion([uid]),
      'uyeler': FieldValue.arrayUnion([uid]),
      'adlar.$uid': ad,
      'eklenen': uid,
    });
  }

  static Future<void> yardimciEkle(Sinif s, String uid, String ad, String meCinsiyet) async {
    if (s.yardimcilar.contains(uid)) return;
    if (uid == s.hoca) throw HatimException('Kendini yardımcı atayamazsın.');
    if (s.yardimcilar.length >= 3) throw HatimException('Bir sınıfa en çok 3 yardımcı atanabilir.');
    await HocaService.cinsiyetKontrol(s.hoca, uid, aCinsiyet: meCinsiyet);
    final u = await users.doc(uid).get();
    if ((u.data()?['hafizRol'] ?? '') != 'hafiz') throw HatimException('Yardımcı olarak yalnız hafızlar atanabilir.');
    await siniflar.doc(s.id).update({
      'yardimcilar': FieldValue.arrayUnion([uid]),
      'uyeler': FieldValue.arrayUnion([uid]),
      'adlar.$uid': ad,
      'eklenen': uid,
    });
  }

  /// Hoca bir üyeyi çıkarır (ya da üye kendisi ayrılır).
  static Future<void> cikar(Sinif s, String uid) => siniflar.doc(s.id).update({
        'ogrenciler': FieldValue.arrayRemove([uid]),
        'yardimcilar': FieldValue.arrayRemove([uid]),
        'uyeler': FieldValue.arrayRemove([uid]),
      });

  /// Sınıfa günün dersini verir: sınıf belgesine ve her öğrencinin hoca bağına aynı ödev yazılır
  /// (öğrenci "Ödevi oku" → "Dersi bitirdim" ile sesini gönderir; hoca ve yardımcılar dinler).
  static Future<int> dersVer(Sinif s, String me, List<int> ayetler, String etiket, String not) async {
    final odev = {
      'p': HocaService.sikistir(ayetler),
      'etiket': etiket,
      'not': not,
      'ts': Timestamp.now(),
      'sinif': s.id,
      'veren': me,
    };
    await siniflar.doc(s.id).update({'odev': odev});
    var n = 0;
    for (final o in s.ogrenciler) {
      final bagId = '${s.hoca}_$o';
      try {
        await HocaService.baglar.doc(bagId).update({'odev': odev});
        n++;
        PushService.haber('odev', bagId);
      } catch (_) {}
    }
    return n;
  }

  /// Sınıf ödevinin öğrenci için bağ görünümü (teslim kartı için).
  static Bag bagOf(Sinif s, String ogrenci) => Bag('${s.hoca}_$ogrenci', {
        'hoca': s.hoca,
        'ogrenci': ogrenci,
        'uyeler': [s.hoca, ogrenci],
        'adlar': {s.hoca: s.isim(s.hoca), ogrenci: s.isim(ogrenci)},
        'durum': 'kabul',
        if (s.odev != null) 'odev': s.odev,
      });

  // ---------------- notlar ----------------
  static CollectionReference<Map<String, dynamic>> _notlar(String sid) => siniflar.doc(sid).collection('notlar');

  static Stream<List<DersNotu>> notlar(Sinif s, {String? ogrenci}) {
    Query<Map<String, dynamic>> q = _notlar(s.id);
    if (ogrenci != null) q = q.where('ogrenci', isEqualTo: ogrenci);
    return q.snapshots().map((x) => [for (final d in x.docs) DersNotu(d.id, d.data())]
      ..sort((a, b) => (b.ts ?? DateTime(2100)).compareTo(a.ts ?? DateTime(2100))));
  }

  static Future<void> notVer(Sinif s, AppUser me, String ogrenci, String derece, String metin) => _notlar(s.id).add({
        'ogrenci': ogrenci,
        'veren': me.id,
        'verenAd': me.name,
        'derece': derece,
        'metin': metin.trim(),
        'ts': FieldValue.serverTimestamp(),
      });

  static Future<void> notSil(Sinif s, DersNotu n) => _notlar(s.id).doc(n.id).delete();
}
