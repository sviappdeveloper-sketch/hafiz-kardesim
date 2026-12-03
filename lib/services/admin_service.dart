import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/constants.dart';
import '../models/models.dart';
import '../utils/format.dart';
import '../l10n/l10n.dart';
import 'hatim_service.dart';

/// Yönetici işlemleri: üyeler, engelleme, gruplar. Sunucu kuralları bu işlemlere
/// yalnızca e-postası doğrulanmış yönetici hesabında izin verir.
class AdminService {
  static final _db = FirebaseFirestore.instance;

  /// Üyeler, en yeni kayıt en üstte.
  static Stream<List<AppUser>> members({int limit = 500}) => _db
      .collection('users')
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(AppUser.fromDoc).toList());

  /// Üyenin e-posta adresi (yalnızca yönetici okuyabilir).
  static Future<String?> emailOf(String uid) async {
    final d = await _db.collection('userPrivate').doc(uid).get();
    return d.data()?['email'] as String?;
  }

  static Future<int> groupCountOf(String uid) async {
    final s = await _db.collection('groups').where('memberIds', arrayContains: uid).count().get();
    return s.count ?? 0;
  }

  static Future<void> setBlocked(String uid, bool blocked) => _db.collection('users').doc(uid).update({
        'blocked': blocked,
        'blockedAt': blocked ? FieldValue.serverTimestamp() : FieldValue.delete(),
      });

  static const Map<String, Object> _zeroStats = {'totalJuzRead': 0, 'monthReads': <String, Object>{}, 'monthLast': <String, Object>{}};

  /// Üyenin okuma istatistiklerini (toplam ve aylık cüz sayıları) sıfırlar ve devam eden
  /// gruplarda okuduğu cüzlerin "okundu" işaretini kaldırır (cüzler boşa çıkar). Hesap kalır.
  static Future<int> resetReadingStats(String uid) async {
    await _db.collection('users').doc(uid).update(_zeroStats);
    return clearDoneJuzOf(uid);
  }

  /// Üyenin tamamlanmamış gruplarda okuduğu bütün cüzleri boşa çıkarır (istatistiğe dokunmaz).
  /// Kaç cüz boşaltıldığını döndürür.
  static Future<int> clearDoneJuzOf(String uid) async {
    final s = await _db.collection('juz').where('uid', isEqualTo: uid).get();
    var n = 0;
    for (final d in s.docs) {
      final j = Juz.fromDoc(d);
      if (!j.isDone) continue;
      if (await clearJuz(j.groupId, j.number, adjustStats: false, skipCompleted: true)) n++;
    }
    return n;
  }

  /// Yönetici, bir gruptaki alınmış ya da okunmuş cüzü boşa çıkarır: "okundu" işareti ve okuyan
  /// bilgisi kalkar, grup sayaçları düşer. [adjustStats] açıksa okunmuş cüz üyenin toplam ve o ayki
  /// sayısından da düşülür. Tamamlanmış hatimden cüz çıkarılırsa hatim yeniden "devam ediyor" olur.
  /// [skipCompleted] açıksa tamamlanmış gruplara dokunulmaz. İşlem yapıldıysa true döner.
  static Future<bool> clearJuz(String gid, int number, {bool adjustStats = true, bool skipCompleted = false}) {
    final gRef = _db.collection('groups').doc(gid);
    final jRef = _db.collection('juz').doc('${gid}_$number');
    return _db.runTransaction<bool>((tx) async {
      final gSnap = await tx.get(gRef);
      final jSnap = await tx.get(jRef);
      if (!gSnap.exists || !jSnap.exists) return false;
      final g = HatimGroup.fromDoc(gSnap);
      final j = Juz.fromDoc(jSnap);
      if (j.isEmpty || j.uid == null) return false;
      if (skipCompleted && g.isCompleted) return false;
      final uid = j.uid!;
      DocumentSnapshot<Map<String, dynamic>>? uSnap;
      final uRef = _db.collection('users').doc(uid);
      if (adjustStats && j.isDone) uSnap = await tx.get(uRef);

      tx.update(jRef, {
        'uid': null,
        'userName': null,
        'status': JuzStatus.empty,
        'endAt': null,
        'volunteer': false,
        'doneAt': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      final taken = (g.takenCount - 1).clamp(0, 30);
      final done = (g.doneCount - (j.isDone ? 1 : 0)).clamp(0, 30);
      final mine = (g.juzCounts[uid] ?? 1) - 1;
      tx.update(gRef, {
        'takenCount': taken,
        'doneCount': done,
        'juzCounts.$uid': mine <= 0 ? FieldValue.delete() : mine,
        if (g.isActive || g.isCompleted) 'status': GroupStatus.forming,
        if (g.isCompleted && g.hatimCount > 0) 'hatimCount': g.hatimCount - 1,
        if (g.isCompleted) 'finishedAt': FieldValue.delete(),
      });

      final u = uSnap?.data();
      if (u != null) {
        final total = ((u['totalJuzRead'] ?? 0) as num).toInt();
        final doneAt = (jSnap.data()?['doneAt'] as Timestamp?)?.toDate() ?? j.updatedAt;
        final data = <String, Object>{'totalJuzRead': total > 0 ? total - 1 : 0};
        if (doneAt != null) {
          final key = HatimService.monthKey(doneAt);
          final m = (((u['monthReads'] ?? const {}) as Map)[key] as num?)?.toInt() ?? 0;
          if (m > 1) {
            data['monthReads.$key'] = m - 1;
          } else if (m == 1) {
            data['monthReads.$key'] = FieldValue.delete();
            data['monthLast.$key'] = FieldValue.delete();
          }
        }
        tx.update(uRef, data);
      }
      return true;
    });
  }

  /// Yönetici, üyenin toplam ve belirli bir aydaki cüz sayısını elle ayarlar.
  static Future<void> setReadCounts(String uid, {required int total, required String monthKey, required int month, required bool monthHadValue}) {
    final data = <String, Object>{'totalJuzRead': total < 0 ? 0 : total};
    if (month <= 0) {
      data['monthReads.$monthKey'] = FieldValue.delete();
      data['monthLast.$monthKey'] = FieldValue.delete();
    } else {
      data['monthReads.$monthKey'] = month;
      // Sıralamada eşitlik bozucu tarih yoksa şimdiki zamanı yaz.
      if (!monthHadValue) data['monthLast.$monthKey'] = FieldValue.serverTimestamp();
    }
    return _db.collection('users').doc(uid).update(data);
  }

  /// Birden çok üyenin okuma istatistiklerini sıfırlar (450'lik paketlerle) ve devam eden
  /// gruplarda okudukları cüzlerin "okundu" işaretini kaldırır.
  static Future<int> resetReadingStatsMany(Iterable<String> uids) async {
    final ids = uids.toList();
    for (var i = 0; i < ids.length; i += 450) {
      final batch = _db.batch();
      for (final id in ids.skip(i).take(450)) {
        batch.update(_db.collection('users').doc(id), _zeroStats);
      }
      await batch.commit();
    }
    var n = 0;
    for (final id in ids) {
      n += await clearDoneJuzOf(id);
    }
    return n;
  }

  /// Üyeye şifre yenileme e-postası gönderir (şifreler hiçbir yerde görülemez).
  static Future<void> sendPasswordReset(String email) async {
    try {
      final auth = FirebaseAuth.instance;
      await auth.setLanguageCode(Lang.code);
      await auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      throw HatimException(e.message ?? lt('E-posta gönderilemedi.'));
    }
  }

  /// Bütün gruplar, en yenisi en üstte.
  static Stream<List<HatimGroup>> allGroups({int limit = 300}) => _db
      .collection('groups')
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((s) => s.docs.map(HatimGroup.fromDoc).toList());

  /// Grubu ve 30 cüz kaydını siler.
  static Future<void> deleteGroup(String gid) async {
    final juz = await _db.collection('juz').where('groupId', isEqualTo: gid).get();
    final batch = _db.batch();
    for (final d in juz.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_db.collection('groups').doc(gid));
    await batch.commit();
  }
}
