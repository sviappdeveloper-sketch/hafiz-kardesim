# Hafız Kardeşim — Claude devir notu

Bu dosya, uygulamada hangi Claude hesabı veya oturumu çalışırsa çalışsın kaldığı yerden devam edebilmesi için tutulur.
GitHub: `sviappdeveloper-sketch/hafiz-kardesim` (şimdilik herkese açık depo)

## Çalışma kuralları (her oturumda uy)
- Kullanıcı kodlama bilmiyor ve Türkçe yazıyor. Türkçe ve sade cevap ver.
- Kullanıcı açıkça istemedikçe son kayıtlı sürümdeki hiçbir özelliği silme veya kaybetme. Değiştirmeden önce mevcut olanı diğer dallar dahil kontrol et.
- Uygulamaları birbirine karıştırma. Bir uygulamanın Firebase, giriş veya mağaza ayarı değişirken diğerlerinin ayarına dokunma.
- Geliştirici adını her yerde tam olarak **Svi App Developer** diye yaz. Site sviapp.com, iletişim adresi iletisim@sviapp.com, e-postaların gönderen adresi noreply@sviapp.com.
- Derlemeyi teslim ederken yalnızca APK dosyasının kendisini gönder. Zip, rar veya yanında başka dosya olmasın.
- Tüm testlerde (TestFlight ve Play) sitaresivi@icloud.com test kullanıcısı olarak ekli olsun.
- Mağaza ve konsol adımlarını (AdMob, Play Console, App Store Connect, Firebase) mümkün olduğunca kendin yap.
- Derlemeler ücretsiz yoldan, GitHub Actions ile yapılıyor. Codemagic dakikaları bitti.
- **Bu dosyayı güncel tut:** Her oturumun sonunda yaptığın işi tarihiyle "Son işlemler" bölümünün en üstüne ekle, "Bekleyen işler" bölümünü güncelle, sonra commit'leyip push'la.

## Uygulama durumu
- **Firebase Crashlytics (2026-12-07):** `firebase_crashlytics`; main.dart'taki `_hataKaydet` (FlutterError + PlatformDispatcher) hataları Crashlytics'e de yollar. Android'de Gradle eklentisi yok; `tool/ci_android.py` `res/values/crashlytics.xml` ile `com.crashlytics.RequireBuildId=false` yazar (yoksa açılışta çöker). Raporlar: Firebase konsolu (ortak hatim-kardesim projesi) > Crashlytics; Hafız raporları paket adı com.sviapp.hafiz_kardesim altında. Otomatik testler (denetle.yml / derle.yml: analyze + flutter test) ve anahtarsız Play yükleme (`play-yukle.yml`) zaten vardı.
- Tarteel tarzı ezber dinletme uygulaması. Flutter + Firebase, sürüm **1.0.1**.
- App Store'da yayında. Google Play'de kapalı testte; kullanıcı Android test kullanıcısı topluyor.
- Üyelik hesapları Hatim Kardeşim ile ortak. Giriş ve kayıt metinleri Hafız Kardeşim'e özel olmalı.
- Ortak Firestore kuralları bu depodaki `firebase/` klasöründe. Kurallar değişince Firebase'e otomatik yükleniyor (`kurallar.yml`) ve yayından önce test ediliyor.
- Derlemeler ayın 1'inde ve 15'inde yapılıyor. Commit mesajında `[derle]` geçerse de derleme başlıyor. Kullanıcı her değişiklikte değil, 1–2 haftada bir derleme istiyor. GitHub depolama kotası için derleme çıktıları küçük tutulmalı.
- Depo ücretsiz Actions için şimdilik açık. Kota yenilenince özel yapılacak.
- Lisans: Hugging Face'teki Quran-Lab/zipformer_p-arabic-v3 ve Muno459/zipformer_p-quran modelleri ticari olmayan lisanslı. Uygulama **ücretsiz kalmalı**: satış, abonelik, reklam veya gelir olmayacak. HF erişim anahtarı `HF_TOKEN` adıyla GitHub Actions secret'larında kayıtlı.
- Logo koyu lacivert zemin üzerinde gümüş "حافظ" hattı. Tasarım lacivert ve gümüş renklerde.
- Dallar: main, aab, apk, asc-gonder, ekran, ios-dene, ios-yayin, log, log-asc, log-ios, log-model, log-denetle, log-bildirim, model-yokla, web-surumu.

## Kullanıcının önemli istekleri (kalıcı)
- Ezber Oku hızlı ve gerçek zamanlı olmalı. Okunmamış kelimeler asla gösterilmemeli. Doğru okunan kelime hata sayılmamalı. Seri (hadr) okuma hata üretmemeli. Tekrar okuma ve kendini düzeltme takip edilmeli.
- Okuma sayfası düz beyaz olmalı, harflerin üstüne bir şey çizilmemeli. Besmele her zaman açık görünmeli. Sayfa yumuşak kaymalı, okuma sureden sureye kendiliğinden geçmeli.
- Hoca ve öğrenci eşleşmesi yalnızca kadın–kadın veya erkek–erkek olabilir. Suistimal bildirimi var ve yönetici bunları görebiliyor.
- Telefonun geri hareketi ana menüye doğru adım adım geri götürmeli; ana menüde "Uygulamadan çıkılsın mı?" sorulmalı. iPhone'da üstte geri oku olmalı.
- Kurrâlar arasında Sudais olmayacak.

## Son işlemler (en yeni en üstte)
- 2026-12-09: Kullanıcı Tarteel'in kısa ekran videosunu gönderdi (yalnız karelerine bakılabildi, ses dinlenemedi). PR ile (dal `claude/tarteel-takip`):
  - **Ezber Oku Tarteel tarzı:** okunan kelime açık mavi (`MushafGorunum.okunanRenk`); altında hafif saydam **takip oku** (`konum` parametresi, `_okla`, kelimeden kelimeye kayar). Açılmış ayetler tekrar edilince ok geri gider (`Eslestirici.konum/okunan`, `FonemYolu.geri`: ses geri bağlamda oturursa okunan kelime). Gizli sayfada ayet gülleri numarasıyla silik görünür (sayfa iskeleti). Başlıkta canlı "Sure / Sayfa | Cüz | s:a"; altta kırmızı noktalı dinleme süresi. Canlı derste de ok var. Eşleştirici eşikleri değişmedi.
  - Dinle & Tekrarla: "Ayeti tekrar dinle" eksi/artı (`_ekTekrarDegis`).
  - Ana sayfa: ezan kartı gündem kartı boyunda (`PrayerCard(kompakt: true)`, dokununca tam kart alttan açılır); menü düğmeleri kalan yeri doldurur (en çok 132 px).
  - HOCALIĞIM dar düğme (`HocalikKarti`), seçenekler `HocalikDetay` alt penceresinde.
  - Ezber Oku > Sayfa: sayfa numarası elle yazılabilir (`_SayfaGiris`).
  - Kullanıcı: şikâyetlerin üçü de var (geç açılma, doğru okunana hata, takılma). `fonemHizala` ayarlandı: söylenen kelime sondaki 2-3 ses beklenmeden açılır (eşik .66), temkinde yarıya yakın duyulan kelimeden sonra 1 sağlam kelime yeter, doğru sayma `oran>=.55 || (oran>=.4 && ünsüz>=.85)`, kalite eşiği .56/.5, kuyruktan yakalama 75 seste. Yeni testler: gecikme (Yâsîn 1-12, adımların ≤%10'unda 1 kelimeden fazla geride) ve %12 hareke karışmasında hata yok; CI'da 39 test geçti.
  - Kullanıcı deneme APK istedi: `derle.yml` PR dalından (claude/tarteel-takip) elle çalıştırıldı, derleme 57 (1.0.2+2, commit e7d0a57). **Dikkat:** `apk` ve `aab` dalları şu an main değil bu dalın derlemesi; PR birleşmeden Play'e AAB yükleme.
  - Dinlerken alttaki satırda (ve canlı derste hocanın "Telefon duydu" satırında) ham fonemler yerine okunan yerin mushaf yazısı (`Eslestirici.sonOkunanMetin`). Garip metin şikâyetinin sebebi buydu.
- 2026-12-07: Gemini işçi düzeni kuruldu: `AGENTS.md`, `GEMINI.md`, `docs/ARCHITECTURE.md` eklendi. Claude mimar; işler `gemini-task` etiketli issue olarak (İngilizce) açılır, Gemini/Jules `gemini/` ile başlayan dalda PR açar, Claude inceler, kullanıcı birleştirir. Mimari değişince `docs/ARCHITECTURE.md` de güncellenir.
- 2026-12-07 18:30: Kullanıcı onayıyla **Play Veri güvenliği formu baştan dolduruldu** ve incelemeye gönderildi (yalnız bu değişiklik): toplanır, paylaşılmaz, aktarımda şifreli; hesap: kullanıcı adı+şifre ve OAuth, silme URL'si https://sviappdeveloper-sketch.github.io/hafiz-kardesim/hesap-silme.html. Türler: Ad, E-posta, Kullanıcı kimlikleri (zorunlu; işlevsellik + hesap yönetimi), Diğer bilgiler (cinsiyet/rol; zorunlu, işlevsellik), Diğer uygulama içi mesajlar, Fotoğraflar (katkı talebi görseli), Konuşma veya ses kayıtları (ödev sesi), Kullanıcı tarafından oluşturulan diğer içerikler (hepsi isteğe bağlı, işlevsellik), Kilitlenme günlükleri (zorunlu, analiz).
- 2026-12-07 14:50: App Store Uygulama Gizliliği'ne 'Crash Data' eklendi ve yayımlandı. ~~Play Veri güvenliği formu 'veri toplanmıyor' diyordu~~ (18:30'da düzeltildi) (oysa hesap/e-posta/ad toplanıyor); Crashlytics'li ilk derleme Play'e gitmeden önce form baştan doğru doldurulmalı (kullanıcıya soruldu).
- 2026-12-07: Kullanıcı (Bulmaca Sayfası oturumundan) tüm uygulamalara test + otomatik yükleme + çökme raporu istedi. Hafız'da test ve Play yükleme zaten vardı; yalnız **Crashlytics** eklendi (kod). Kullanıcının 1–2 haftada bir derleme kuralı gereği `[derle]` kullanılmadı; bir sonraki planlı derlemeyle (15 Aralık) gelir.
- 2026-12-03: **Hocalık sistemi** (`lib/hafiz/hocalik.dart`, ekranlar `lib/screens/hafiz/hocalik.dart`, yönetim `AdminGozculer` in `admin_hafiz.dart`):
  - Hafızlar Hoca–Öğrenci ekranındaki "HOCALIĞIM" kartından **Ders vermeye hazırım / Takip etmeye hazırım** der → `hafizHocalar/{uid}` (ad, gender, ders, takip, sayi, gozcu, tanitim). Liste **yalnız aynı cinsiyete** görünür (kural: `resource.data.gender == benimCinsiyet()`).
  - Talebe "Ders için hocanı seç" → liste talebe **takdirine** (`hafizHocalar/{uid}/takdir/{ogr}` 1-5, yalnız bağı kabul edilmiş talebe; ortalama aggregate ile, az oyda yumuşatılmış derece) göre sıralı; dokununca hocaya istek (mevcut hafizBag).
  - **Gözcü** = yöneticinin onayladığı hafız (`users.hafizGozcu`: istek/teklif/onayli/red; kural `gozcuOk`). Hafız istek gönderir ya da yönetici teklif eder (Yönetim › Gözcüler). Kullanıcı isteği: **şimdilik onay gerekmesin**, ama hazır olsun → `app/hafizAyar.gozcuOnayi` (varsayılan kapalı); açılınca yalnız gözcüler hazır olabilir/listede görünür.
  - **Sınıflar** `hafizSinif/{id}` (hoca, ad, ogrenciler ≤60, yardimcilar ≤3, uyeler, adlar, odev): hoca bağlı öğrencilerini ekler (her yazmada bir kişi, `eklenen` ile kuralda bağ/cinsiyet denetimi), **günün dersi** sınıf belgesine ve her öğrencinin bağına aynı `odev` (`sinif`, `veren`, `ts`) olarak yazılır; teslim mevcut akışla (sinif alanı) gider. **Yardımcı** (aynı cinsiyet hafız): ders verir (bağa yalnız `odev`, kural `yardimciOdevOk`), teslimleri dinler (`teslimYardimcisi`), not verir; ekleyip çıkaramaz, silemez. **Notlar** `hafizSinif/{id}/notlar` (derece pekiyi/iyi/orta/tekrar + metin); öğrenci yalnız kendi notunu görür.
  - Talebe ödev dışında **"Okumamı gönder"** ile istediği yeri okuyup ses+sonuç gönderir (teslim `serbest: true`). Talebe hocasına **takdir** verir.
  - Kurallar ve emülatör testleri eklendi (`firebase/test/test.mjs` hocalık bölümü).
- 2026-12-03: Hata düzeltme: Hafızlık Programı'nda "Programı başlat" çöküyordu (`_Map<dynamic,dynamic>` tür hatası, `Program._gunler`). Boş gün kaydı doğru türde açılıyor; `_gunler` her türdeki kaydı güvenle okuyor.
- 2026-12-03: **Ana sayfa sabit** (aşağı yukarı kaymaz): başlık, özet (hedef halkası + sayılar), **Gündem şeridi** (yana kayan kartlar: canlı davet, duyuru, istek, teslim, ödev, Hafızlık Programı, tekrar, devam, etkinlik), menü düğmeleri (kalan yeri doldurur), ezan vakitleri. Çok küçük ekranda sığmazsa kaydırılabilir olur. Yöneticide başlıkta kalem simgesi → Yönetim › Ana ekran.
- 2026-12-03: **Yönetim paneli Hatim Kardeşim ile eşitlendi** (Hafız'a uygun): yeni sekmeler **Ana ekran** (`lib/screens/admin_hafiz.dart`, ayar `app/hafizAnasayfa`, servis `hafiz_duzen_service.dart`: bölüm/gündem/menü sırası, gizleme, düğme adları) ve **Duyuru** (`hafiz_duyuru_service.dart`, koleksiyon `hafizDuyurular`, FCM konusu `hafiz-duyuru`, başlık "Hafız Kardeşim", "İlgili yer" hedefleri; bildirim Hafız'ın kendi sunucusu `cloudflare/bildirim` /bildir tur=duyuru ile gider — sunucu kurulana kadar yalnız uygulama içinde görünür). "Katkı sunanlar" sekmesi "Etkinlik ve Duyurular" oldu; üyelere `EtkinlikEkrani` (gündem kartı). Üye bilgilerinde **ad değişikliği geçmişi** (updateName artık nameHistory yazar). Gruplarda yöneticinin **cüzü gruptan silmesi** ve istatistik sıfırlamada okunan cüzlerin boşaltılması (AdminService Hatim ile aynı). Kurallara `hafizDuyurular` + testleri eklendi.
- 2026-12-03: **Drive geri yükleme** ana sayfadan kaldırıldı: üye bir telefonda ilk kez açınca (geçmiş boşsa) bir kez soruluyor (`hfGeriYukleSoruldu_<uid>`); sonra Daha fazla › AYARLAR › "Yedekleme ve geri yükleme".
- 2026-12-03: **Hafızlık Programı (Sabak – Sabki – Manzil)** eklendi. Ana sayfada kart → `lib/screens/hafiz/program.dart`, mantık `lib/hafiz/program.dart`. Kurulum: yön (baştan Fâtiha / sondan 30. cüz), hazır ezber (cüz), günlük sabak (yarım–3 sayfa), sabki (son 5/10/20 sayfa), manzil (günde 5/10/20/40 sayfa). Birim = yarım Medine sayfası (sayfa yazı uzunluğuna göre ikiye bölünür). Günün planı ilk açılışta sabitlenir; sabki/manzil 10 sayfalık parçalara bölünür. Ezber Oku ile parça ≥%90 okunur ve puan ≥%70 ise kendiliğinden işaretlenir; elle de işaretlenebilir. Sabak bitince ilerleme, manzil bitince manzil sırası ilerler. Veri `Kayit` dosyasında `prog` anahtarında (yedekle birlikte gider). Kullanıcı APK istediği için `[derle]` ile derlendi.
- 2026-12-01: Kullanıcı isteğiyle mağazalara gönderildi. Play: AAB 49 (commit 45410c2) kapalı test (alpha) kanalına yüklendi. iOS: sürüm **1.0.2+2** yapıldı, `app-store/metadata.json` whatsNew yazıldı, main `ios-yayin` dalına ileri sarılarak iPhone derlemesi + TestFlight + mağaza sayfası çalıştırıldı. Ardından main `asc-gonder` dalına ileri sarıldı: 1.0.2 (derleme 1004) **Apple incelemesine gönderildi**. Not: anlık bildirim sunucusu kurulumu (Cloudflare) bitmediyse bildirimler henüz çalışmaz; yenilikler metninde bu yüzden anılmadı.
- 2026-11-29: Ana menüdeyken geri yapınca "Uygulamadan çıkılsın mı?" soruluyor (yalnız Hafız Kardeşim; diğer sekmelerde geri önce ana menüye döner).
- 2026-11-29: **Anlık bildirim** (uygulama kapalıyken de), **kartsız/Blaze'siz**: kullanıcı Cloudflare'i seçti. Sunucu `cloudflare/bildirim/worker.js` (Cloudflare Workers ücretsiz). Uygulama olaydan sonra `PushService.haber(tur, id)` ile yalnız tur+belge kimliği gönderir (Firebase oturum anahtarıyla); sunucu anahtarı doğrular, belgeyi Firestore'dan okuyup gönderenin yetkisini denetler, alıcıyı/metni belgeden çıkarır, FCM ile yollar, aynı olayı bir kez gönderir. Olaylar: canlı ders daveti/cevabı, hoca-öğrenci isteği/kabulü, yeni ödev, ödev teslimi, arkadaşlık isteği/kabulü. Anahtarlar `pushTokens/{uid}.hafiz` (yalnız sunucu okur). Yayın `bildirim.yml` (Google anahtarını her yayında kendisi yeniler, `app/push` {hafiz, url} yazar; sonuç `log-bildirim`). Cloud Functions denemesi kaldırıldı.
- 2026-11-29: **Ders hatırlatmaları**: Ayarlar › Bildirimler › Ders hatırlatmaları (varsayılan 08:30, 13:30, 20:30; saatler değiştirilebilir). Bugünün tekrarı, hocanın teslim edilmemiş ödevi, seri. O gün çalışıldıysa akşamki gelmez.
- 2026-11-29: **Akıcılık**: Kur'an yazı tipleri `assets/google_fonts/` içinde (internetten inmiyor). Kur'an metni/meal ayrı işçide (compute) çözülüyor, açılışta hazırlanıyor. Mushaf görünümü sayfa başına RepaintBoundary, sayfa sayfa satır dizme, uzun bölümde kademeli çizim; kelime çerçeve payı sabit (işaret gelince satır zıplamaz). Ezber Oku kaydırması üst üste başlamıyor. Kulak iş parçacığı zayıf telefonda 2. Kur'an okuyucuda iki parmak büyütme diske her adımda yazmıyor.
- 2026-11-29: **Canlı ders**: işaretler, sıra, "telefon duydu" ve hoca komutları WebRTC veri kanalıyla anında (~50 ms); Firestore arkadan (kanal açıkken ses tanıma yazımı 4 sn'de bir).
- 2026-11-29: Dallarda denetim: `denetle.yml` (analyze + test + deneme APK), sonuç `log-denetle` dalında.
- 2026-11-27: Kurallar güncellendi: yönetici gruptan cüz silebiliyor (Hatim Kardeşim 1.1.10 için).
- 2026-11-24: Google Play'e yükleme iş akışı eklendi (anahtarsız, github-deploy hizmet hesabıyla).
- 2026-11-24: Hatim Kardeşim'deki yönetici duyuruları için kural eklendi.
- 2026-11-24: Kayıtta "Hafız mısın? Talebe misin?" sorusu soruluyor. Cevap Profilim'den değiştirilebiliyor ve adın altında görünüyor.
- 2026-11-24: Firebase yayını anahtarsız yapılıyor (Workload Identity Federation). Hosting'e assetlinks.json eklendi.
- 2026-11-24: Ayet numarası her yazı tipinde halkanın içinde görünüyor. Arkadaş mesajları için kural eklendi. Play için AAB `aab` dalına konuyor.
- 2026-11-23: Güvenlik: arkadaşlık ve hoca–öğrenci kuralları sıkılaştırıldı.
- 2026-11-20: 1.0.1 sürümü çıktı: canlı derste uygulama içi sesli bağlantı (WebRTC ve TURN sunucusu), hoca komutları, ödev teslimi ("Dersi bitirdim"), Dinle & Tekrarla iyileştirmeleri, Suistimal sekmesi, "Reklam ver" düğmesinin adı "İşbirliği kur / katkı sun" oldu, arkadaşlık isteği iptali. Ayrıca yeni Play yükleme anahtarı alındı.

## Bekleyen işler / kontrol edilecekler
- Tarteel tarzı takibi (mavi kelime, takip oku, tekrarda okun geri gelmesi) telefonda dene; kullanıcıdan takipte somut şikâyetleri (gecikme mi, yanlış hata mı, takılma mı) al ve eşleştiriciyi ona göre ayarla.
- Hocalık sistemini telefonda dene: hazırım, hoca listesi (iki cinsiyetle), takdir sıralaması, sınıf/ders/yardımcı/not, okumamı gönder. Gözcülük teklifi için hafıza bildirim yok (yalnız HOCALIĞIM kartında görünür); istenirse sunucu bildirimi eklenebilir.
- Hafızlık Programı'nı telefonda dene (kurulum, otomatik işaretleme, ertesi gün planın ilerlemesi). İstenirse ders hatırlatmalarına program durumu eklenebilir.
- Anlık bildirim için kullanıcı adımları: Cloudflare hesabı aç → API token ("Edit Cloudflare Workers") + Account ID'yi GitHub secret olarak ekle (CLOUDFLARE_API_TOKEN, CLOUDFLARE_ACCOUNT_ID) → Cloud Shell'de `tool/bildirim_kurulum.sh` → Actions › "Bildirim sunucusunu yayınla" › Run. iPhone için Apple Developer'da APNs anahtarı (.p8) oluşturup Firebase › Proje ayarları › Cloud Messaging'e yükle.
- Yeni derlemede telefonda dene: canlı derste işaretlerin hızı, uzun bölümde (cüz) Ezber Oku akıcılığı, ders hatırlatmaları.
- Ezber Oku'yu akışlı (streaming) Kur'an ses modeline (zipformer) geçirme kararı verildi. `model-yokla` ve `log-model` dallarındaki durumu kontrol et.
- iOS 1.0.2 incelemede (1 Aralık); sonucu kontrol et. Play'de kapalı testte AAB 49 (1.0.1); main'deki 1.0.2 değişikliği yeni AAB üretirse sonraki yüklemede onu kullan.
- Play'de kapalı testten üretime (production) geçiş, test kullanıcıları tamamlanınca yapılacak.
- Kota yenilenince depoyu özele çevir.
