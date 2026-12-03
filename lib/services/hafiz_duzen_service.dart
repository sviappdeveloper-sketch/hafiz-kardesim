import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'settings_service.dart';

/// Hafız Kardeşim ana sayfa düzeni. Yönetici, Yönetim › Ana ekran'dan bölümlerin sırasını ve
/// görünürlüğünü, "Gündem" şeridindeki kartların sırasını/görünürlüğünü ve menü düğmelerinin
/// sırasını, görünürlüğünü ve adlarını değiştirir. Ayar Firestore'daki `app/hafizAnasayfa`
/// belgesinde durur (Hatim Kardeşim'in `app/anasayfa` belgesinden ayrı); bütün üyelerde uygulama
/// güncellemesi gerekmeden uygulanır. Son ayar telefonda da saklanır.
class HafizDuzen {
  const HafizDuzen({
    this.bolumler = varsayilanBolumler,
    this.gizliBolum = const [],
    this.gundem = varsayilanGundem,
    this.gizliGundem = const [],
    this.menu = varsayilanMenu,
    this.gizliMenu = const [],
    this.adlar = const {},
  });

  /// Ana sayfa bölümleri (yukarıdan aşağı). Sayfa kaymaz; menü kalan yeri doldurur.
  static const varsayilanBolumler = ['ozet', 'gundem', 'menu', 'ezan'];

  /// Gündem şeridi (yana kaydırılan kartlar). Yalnız o an gösterecek bir şeyi olan kart çıkar.
  static const varsayilanGundem = ['davet', 'duyuru', 'istek', 'teslim', 'odev', 'program', 'tekrar', 'devam', 'etkinlik'];

  /// Menü düğmeleri.
  static const varsayilanMenu = ['ezber', 'kardes', 'hocama', 'dinle', 'bul', 'hata', 'ilerleme', 'gecmis'];

  final List<String> bolumler, gizliBolum, gundem, gizliGundem, menu, gizliMenu;

  /// Yöneticinin düğmelere verdiği adlar (kimlik → ad). Boşsa uygulamanın kendi adı.
  final Map<String, String> adlar;

  List<String> get gorunenBolumler => _tamamla(bolumler, varsayilanBolumler).where((x) => !gizliBolum.contains(x)).toList();
  List<String> get gorunenGundem => _tamamla(gundem, varsayilanGundem).where((x) => !gizliGundem.contains(x)).toList();
  List<String> get gorunenMenu => _tamamla(menu, varsayilanMenu).where((x) => !gizliMenu.contains(x)).toList();
  List<String> get tumBolumler => _tamamla(bolumler, varsayilanBolumler);
  List<String> get tumGundem => _tamamla(gundem, varsayilanGundem);
  List<String> get tumMenu => _tamamla(menu, varsayilanMenu);

  String ad(String id, String varsayilan) {
    final a = (adlar[id] ?? '').trim();
    return a.isEmpty ? varsayilan : a;
  }

  /// Yeni sürümde eklenen ama ayarda olmayanlar sona eklenir; bilinmeyenler atılır.
  static List<String> _tamamla(List<String> l, List<String> hepsi) =>
      [...l.where(hepsi.contains), ...hepsi.where((x) => !l.contains(x))];

  Map<String, dynamic> toMap() => {
        'bolumler': bolumler,
        'gizliBolum': gizliBolum,
        'gundem': gundem,
        'gizliGundem': gizliGundem,
        'menu': menu,
        'gizliMenu': gizliMenu,
        'adlar': adlar,
      };

  static List<String> _liste(Object? o) => o is List ? o.map((e) => '$e').toList() : const [];

  factory HafizDuzen.fromMap(Map<String, dynamic>? m) {
    if (m == null) return const HafizDuzen();
    final b = _liste(m['bolumler']), g = _liste(m['gundem']), mn = _liste(m['menu']);
    return HafizDuzen(
      bolumler: b.isEmpty ? varsayilanBolumler : b,
      gizliBolum: _liste(m['gizliBolum']),
      gundem: g.isEmpty ? varsayilanGundem : g,
      gizliGundem: _liste(m['gizliGundem']),
      menu: mn.isEmpty ? varsayilanMenu : mn,
      // Menü hiç boş kalmasın: hepsi gizlendiyse varsayılan görünür.
      gizliMenu: _liste(m['gizliMenu']).length >= varsayilanMenu.length ? const [] : _liste(m['gizliMenu']),
      adlar: {
        if (m['adlar'] is Map)
          for (final e in (m['adlar'] as Map).entries)
            if ('${e.value}'.trim().isNotEmpty) '${e.key}': '${e.value}'.trim(),
      },
    );
  }
}

class HafizDuzenService {
  HafizDuzenService._();

  static final doc = FirebaseFirestore.instance.collection('app').doc('hafizAnasayfa');
  static final duzen = ValueNotifier<HafizDuzen>(const HafizDuzen());
  static StreamSubscription<dynamic>? _sub;
  static const _onbellek = 'hafizAnaDuzen';

  /// Oturum açıldıktan sonra çağrılır (birden çok çağrı zararsız).
  static void baslat() {
    if (_sub == null) {
      try {
        final c = SettingsService.prefs.getString(_onbellek);
        if (c != null) duzen.value = HafizDuzen.fromMap(jsonDecode(c) as Map<String, dynamic>);
      } catch (_) {}
    }
    _sub ??= doc.snapshots().listen((s) {
      final d = HafizDuzen.fromMap(s.data());
      duzen.value = d;
      SettingsService.prefs.setString(_onbellek, jsonEncode(d.toMap()));
    }, onError: (_) => _sub = null);
  }

  /// Yönetici: düzeni kaydeder (herkese uygulanır).
  static Future<void> kaydet(HafizDuzen d) => doc.set({...d.toMap(), 'updatedAt': FieldValue.serverTimestamp()});
}
