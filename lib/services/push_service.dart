import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/models.dart';
import '../screens/hafiz/canli.dart';
import 'notification_service.dart';

/// Uygulamanın gezgini: bildirime dokununca ilgili ekranı açmak için.
final navKey = GlobalKey<NavigatorState>();

/// Telefona anlık bildirim (Firebase Cloud Messaging).
///
/// Uygulama kapalıyken ya da arka plandayken de gelir: canlı ders daveti, hoca/öğrenci isteği,
/// yeni ödev, ödev teslimi, arkadaşlık isteği ve mesajı. Bildirimleri sunucudaki işlevler
/// (firebase/functions) gönderir; telefon yalnızca kendi bildirim anahtarını pushTokens/{uid}
/// belgesine yazar (o belgeyi yalnızca sunucu okuyabilir).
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
      unawaited(_sunucuDurumu());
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
      sunucuAcik = d.data()?['hafiz'] == true;
    } catch (_) {}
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
    if (tur == 'canli' && id.isNotEmpty) {
      // Ana ekran kurulduktan sonra açılsın.
      Future<void>.delayed(const Duration(milliseconds: 600), () {
        navKey.currentState?.push(MaterialPageRoute(builder: (_) => CanliEkrani(id: id, me: me)));
      });
    }
  }
}
