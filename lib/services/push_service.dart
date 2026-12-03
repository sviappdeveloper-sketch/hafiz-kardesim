import 'dart:async';
import 'dart:io';

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../screens/hafiz/canli.dart';
import '../screens/hafiz/duyuru.dart';
import 'hafiz_duyuru_service.dart';
import 'notification_service.dart';

/// Uygulamanın gezgini: bildirime dokununca ilgili ekranı açmak için.
final navKey = GlobalKey<NavigatorState>();

/// Telefona anlık bildirim (Firebase Cloud Messaging).
///
/// Uygulama kapalıyken ya da arka plandayken de gelir: canlı ders daveti, hoca/öğrenci isteği,
/// yeni ödev, ödev teslimi, arkadaşlık isteği. Bildirimleri ücretsiz Cloudflare sunucusu
/// (cloudflare/bildirim) gönderir: uygulama yalnız "ne oldu" bilgisini ([haber]) iletir, sunucu
/// Firestore'daki belgeden alıcıyı ve metni kendisi çıkarır. Telefon kendi bildirim anahtarını
/// pushTokens/{uid} belgesine yazar (o belgeyi yalnızca sunucu okuyabilir).
class PushService {
  PushService._();

  static AppUser? _me;
  static String? _token;
  static StreamSubscription<String>? _yenilenme;
  static StreamSubscription<RemoteMessage>? _acildi, _onde;
  static String? _bekleyen;

  /// Sunucudaki bildirim işlevleri yayında mı (app/push.hafiz). Açıksa uygulama arka plandayken
  /// kendi yerel bildirimini göstermez; aynı haber iki kez görünmesin.
  static bool sunucuAcik = false;

  /// Bildirim sunucusunun adresi (app/push.url; yayın iş akışı yazar).
  static String? _url;
  static Future<void>? _durum;

  static Future<void> start(AppUser me) async {
    _me = me;
    if (kIsWeb || me.isGuest) return;
    final b = _bekleyen;
    if (b != null) {
      _bekleyen = null;
      ac(b);
    }
    try {
      final fm = FirebaseMessaging.instance;
      // iPhone: uygulama ekrandayken FCM bir şey göstermez, uygulamanın kendi bildirimi gelir.
      await fm.setForegroundNotificationPresentationOptions(alert: false, badge: false, sound: false);
      _acildi ??= FirebaseMessaging.onMessageOpenedApp.listen((m) => ac(_yuk(m)));
      _onde ??= FirebaseMessaging.onMessage.listen(_ondeGeldi);
      final ilk = await fm.getInitialMessage();
      if (ilk != null) ac(_yuk(ilk));
      _durum = _sunucuDurumu();
      final izin = await fm.requestPermission(alert: true, badge: true, sound: true);
      if (izin.authorizationStatus == AuthorizationStatus.denied) return;
      if (Platform.isIOS) {
        // iPhone'da önce Apple'ın anahtarı gelmeli.
        String? apns;
        for (var i = 0; i < 10 && apns == null; i++) {
          apns = await fm.getAPNSToken();
          if (apns == null) await Future<void>.delayed(const Duration(seconds: 1));
        }
        if (apns == null) return;
      }
      final t = await fm.getToken();
      if (t != null) await _kaydet(t);
      // Yöneticinin herkese gönderdiği Hafız Kardeşim duyuruları (Hatim Kardeşim'inkinden ayrı konu).
      try {
        await fm.subscribeToTopic(HafizDuyuruService.konu);
      } catch (e) {
        debugPrint('Duyuru aboneliği: $e');
      }
      _yenilenme ??= fm.onTokenRefresh.listen(_kaydet);
    } catch (e) {
      debugPrint('Anlık bildirim başlatılamadı: $e');
    }
  }

  /// Oturum kapanınca bu telefonun anahtarı geçersiz kılınır (başka hesabın bildirimi gelmesin).
  static Future<void> stop() async {
    final me = _me, t = _token;
    _me = null;
    _token = null;
    if (me != null && t != null) {
      try {
        await FirebaseFirestore.instance
            .collection('pushTokens')
            .doc(me.id)
            .update({FieldPath(['hafiz', t]): FieldValue.delete()});
      } catch (_) {}
    }
    try {
      if (!kIsWeb) await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  static Future<void> _kaydet(String t) async {
    final me = _me;
    if (me == null) return;
    _token = t;
    final ref = FirebaseFirestore.instance.collection('pushTokens').doc(me.id);
    try {
      await ref.set({
        'hafiz': {t: FieldValue.serverTimestamp()}
      }, SetOptions(merge: true));
    } catch (e) {
      // Eski telefonların anahtarları birikip sınır dolduysa: yalnız bu telefon kalır.
      try {
        await ref.update({
          'hafiz': {t: FieldValue.serverTimestamp()}
        });
      } catch (_) {
        debugPrint('Bildirim anahtarı kaydedilemedi: $e');
      }
    }
  }

  static Future<void> _sunucuDurumu() async {
    try {
      final d = await FirebaseFirestore.instance.collection('app').doc('push').get();
      final u = d.data()?['url'];
      _url = u is String && u.startsWith('https://') ? u : null;
      sunucuAcik = d.data()?['hafiz'] == true && _url != null;
    } catch (_) {}
  }

  /// Bildirim sunucusunun adresi (kurulmadıysa null).
  static Future<String?> sunucuAdresi() async {
    await (_durum = _sunucuDurumu());
    return _url;
  }

  /// Karşı tarafın telefonuna bildirim gitsin: [tur] canli, canliCevap, bag, odev, teslim, arkadas;
  /// [id] ilgili belge. Arka planda gönderilir; hata olursa sessizce geçilir (uygulama akışı beklemez).
  static void haber(String tur, String id) {
    if (kIsWeb) return;
    unawaited(() async {
      try {
        await (_durum ??= _sunucuDurumu());
        final url = _url;
        final u = FirebaseAuth.instance.currentUser;
        if (url == null || u == null || u.isAnonymous) return;
        final tok = await u.getIdToken();
        final c = HttpClient()..connectionTimeout = const Duration(seconds: 8);
        try {
          final r = await c.postUrl(Uri.parse('$url/bildir'));
          r.headers.set('authorization', 'Bearer $tok');
          r.headers.contentType = ContentType.json;
          r.write(jsonEncode({'tur': tur, 'id': id}));
          final s = await r.close().timeout(const Duration(seconds: 12));
          await s.drain<void>();
        } finally {
          c.close();
        }
      } catch (e) {
        debugPrint('Bildirim haberi gönderilemedi: $e');
      }
    }());
  }

  static String _yuk(RemoteMessage m) => '${m.data['tur'] ?? ''}:${m.data['id'] ?? ''}';

  /// Uygulama ekrandayken gelen anlık bildirim. Uygulamanın kendi dinleyicisi olmayan haberler
  /// (ödev, teslim, mesaj, kabul) yerel bildirim olarak gösterilir; diğerlerini uygulama zaten gösteriyor.
  static void _ondeGeldi(RemoteMessage m) {
    if (m.data['onde'] != '1') return;
    final n = m.notification;
    if (n == null) return;
    NotificationService.anlik(n.title ?? 'Hafız Kardeşim', n.body ?? '', yuk: _yuk(m));
  }

  /// Bildirime dokunuldu: "tur:id". Canlı ders davetinde doğrudan derse girilir.
  static void ac(String? yuk) {
    if (yuk == null || yuk.isEmpty) return;
    final me = _me;
    if (me == null) {
      _bekleyen = yuk;
      return;
    }
    final i = yuk.indexOf(':');
    final tur = i < 0 ? yuk : yuk.substring(0, i);
    final id = i < 0 ? '' : yuk.substring(i + 1);
    if (tur == 'duyuru' && id.isNotEmpty) {
      Future<void>.delayed(const Duration(milliseconds: 600), () async {
        final d = await HafizDuyuruService.tek(id);
        if (d == null) return;
        navKey.currentState?.push(MaterialPageRoute(builder: (_) => DuyuruEkrani(duyuru: d, me: me)));
      });
      return;
    }
    if (tur == 'canli' && id.isNotEmpty) {
      // Ana ekran kurulduktan sonra açılsın.
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        navKey.currentState?.push(MaterialPageRoute(builder: (_) => CanliEkrani(id: id, me: me)));
      });
    }
  }
}
