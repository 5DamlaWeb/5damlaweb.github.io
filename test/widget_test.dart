import 'dart:math' as math;

import 'package:akilli_sulama/main.dart';
import 'package:akilli_sulama/models/parcel_profile.dart';
import 'package:akilli_sulama/models/telemetry_snapshot.dart';
import 'package:akilli_sulama/models/user_account.dart';
import 'package:akilli_sulama/services/auth_service.dart';
import 'package:akilli_sulama/services/irrigation_service.dart';
import 'package:akilli_sulama/services/parcel_storage.dart';
import 'package:akilli_sulama/services/sensor_data_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FixedSensorSource implements SensorDataSource {
  @override
  Future<TelemetrySnapshot> fetchLatest(
    ParcelProfile parcel, {
    ManualObservation? manualObservation,
    bool forceRandomRefresh = false,
  }) async {
    const weather = WeatherReading(
      temperatureC: 27,
      humidityPercent: 45,
      windSpeedKmh: 10,
      rainfallForecast24hMm: 0,
    );
    if (parcel.sensorCount == 0) {
      final obs = manualObservation ?? const ManualObservation();
      return TelemetrySnapshot(
        recordedAt: DateTime(2026, 7, 1, 6),
        isSimulated: true,
        appliedWaterMm: 14,
        rootZoneStorageGainMm: 9,
        readings: const [],
        weather: weather,
        manualObservation: obs,
      );
    }
    return TelemetrySnapshot(
      recordedAt: DateTime(2026, 7, 1, 6),
      isSimulated: true,
      appliedWaterMm: 20,
      rootZoneStorageGainMm: 11,
      readings: [
        for (final d in parcel.sensorDepthsCm)
          SoilMoistureReading(
            depthCm: d,
            moistureBeforePercent: 12.0,
            moistureAfterPercent: d <= 20 ? 13.2 : 15.0,
            role: d > parcel.rootDepthCm
                ? SensorRole.deepControl
                : SensorRole.rootZone,
          ),
      ],
      weather: weather,
    );
  }
}

Future<void> _pick(WidgetTester tester, String label, String item) async {
  final target = find.ancestor(
    of: find.text(label).first,
    matching: find.byType(TextField),
  );
  await tester.ensureVisible(target.first);
  await tester.pumpAndSettle();
  await tester.tap(target.first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(item).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Kayıt -> Tarlalarım -> 4 adımlı Tarla Kurulumu -> Çiftçi ekranı -> Onaylı silme -> Çıkış akışı',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final auth = InMemoryAuthService();
      final storage = InMemoryParcelStorage();

      await tester.pumpWidget(
        AkilliSulamaApp(
          service: MockIrrigationService(),
          storage: storage,
          sensorSource: _FixedSensorSource(),
          authService: auth,
        ),
      );
      await tester.pumpAndSettle();

      // 1. Giriş ekranı gelir -> Yeni Hesap Oluştur
      expect(find.text('Hesabınıza Giriş Yapın'), findsOneWidget);
      await tester.tap(find.text('Yeni Hesap Oluştur'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Ad Soyad'),
        'Ali Yılmaz',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Telefon veya E-posta'),
        '05321234567',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Şifre'),
        '1234',
      );
      await tester.tap(find.text('Hesap Oluştur ve Devam Et'));
      await tester.pumpAndSettle();

      // 2. Boş Tarlalarım ekranı görünür -> Yeni Tarla Ekle
      expect(find.text('Merhaba, Ali'), findsOneWidget);
      expect(find.text('Henüz Kayıtlı Tarlanız Yok'), findsOneWidget);

      await tester.tap(find.text('Yeni Tarla Ekle'));
      await tester.pumpAndSettle();

      // 3. Adım 1/4: Tarla & Ürün
      expect(find.text('Tarla Kurulumu'), findsOneWidget);
      expect(find.text('ADIM 1 / 4'), findsOneWidget);

      // Boş ilerleyince doğrulama çalışır
      await tester.tap(find.text('Kaydet ve İlerle'));
      await tester.pumpAndSettle();
      expect(find.text('Ürün seçin'), findsOneWidget);

      await _pick(tester, 'Ürün', 'Mısır');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Tarla adı'),
        'Dere Kenarı Mısır',
      );
      await tester.tap(find.widgetWithText(TextFormField, 'Ekim tarihi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tamam'));
      await tester.pumpAndSettle();

      await _pick(tester, 'Bölge', 'Ege');
      await tester.ensureVisible(find.text('Parsel × dekar'));
      await tester.tap(find.text('Parsel × dekar'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Parsel sayısı'),
        '3',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Her parselin alanı'),
        '10',
      );
      await tester.pumpAndSettle();
      expect(find.text('Toplam alan: 30 dekar'), findsOneWidget);

      await tester.tap(find.text('Kaydet ve İlerle'));
      await tester.pumpAndSettle();

      // 4. Adım 2/4: Toprak (kök derinliği 90 otomatik gelmiş)
      expect(find.text('ADIM 2 / 4'), findsOneWidget);
      expect(find.text('90'), findsOneWidget);
      await _pick(tester, 'Toprak bünye sınıfı', 'Kumlu tın');
      await _pick(tester, 'Çakıl oranı', 'Az');
      await tester.tap(find.text('Kaydet ve İlerle'));
      await tester.pumpAndSettle();

      // 5. Adım 3/4: Sistem ("Sistem yok (Salma)" seçilince Bağlantı biçimi gizlenir; Damla'da açılır)
      expect(find.text('ADIM 3 / 4'), findsOneWidget);
      await _pick(tester, 'Mevcut sulama sistemi', 'Sistem yok (Salma)');
      expect(find.text('Bağlantı biçimi'), findsNothing);
      expect(find.textContaining('telefonunuza bildirim'), findsOneWidget);

      await _pick(tester, 'Mevcut sulama sistemi', 'Damla');
      expect(find.text('Bağlantı biçimi'), findsOneWidget);
      await _pick(tester, 'Bağlantı biçimi', 'Elle sulama (telefona bildirim)');
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Sistem debisi'),
        '12,5',
      );
      await tester.tap(find.text('Kaydet ve İlerle'));
      await tester.pumpAndSettle();

      // 6. Adım 4/4: Sensör çifti + 2'li cm derinlik (60 ve 10 yazıldığında 10 üst / 60 derin ayrılır)
      expect(find.text('ADIM 4 / 4'), findsOneWidget);
      await _pick(tester, 'Toprak nemi sensör çifti sayısı', '2 çift');
      await tester.enterText(
        find.widgetWithText(TextFormField, '1. Derinlik'),
        '30',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, '2. Derinlik'),
        '30',
      );
      await tester.tap(find.text('Kurulumu Tamamla'));
      await tester.pumpAndSettle();
      expect(find.text('Farklı değer girin'), findsWidgets);

      await tester.enterText(
        find.widgetWithText(TextFormField, '1. Derinlik'),
        '60',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, '2. Derinlik'),
        '10',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Üst sensör: 10 cm  ·  Derin sensör: 60 cm'),
        findsOneWidget,
      );
      await tester.tap(find.text('Kurulumu Tamamla'));
      await tester.pumpAndSettle();

      // 7. Çiftçi ekranı açıldı
      final user = await auth.getCurrentUser();
      final savedList = await storage.loadAll(user!.id);
      expect(savedList.length, 1);
      expect(savedList.first.name, 'Dere Kenarı Mısır');
      expect(savedList.first.flowM3PerHour, 12.5);
      expect(savedList.first.areaDekar, 30);
      expect(savedList.first.sensorDepthsCm, [10, 60]);

      expect(find.text('Dere Kenarı Mısır'), findsOneWidget);
      expect(find.text('BUGÜNKÜ SULAMA KARARI'), findsOneWidget);
      expect(find.textContaining('Bugün Sula'), findsOneWidget);
      expect(find.text('Durumu Yenile'), findsOneWidget);
      expect(find.text('Tarla Değiştir'), findsOneWidget);
      // Elle dakika girme kutusu yok; otomatik vana sayacı özeti aşağı kaydırınca görünür:
      final todayScroll = find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Son Sulama · Vana Sayacı'),
        200,
        scrollable: todayScroll,
      );
      await tester.pumpAndSettle();
      expect(find.text('Kaç dakika suladınız?'), findsNothing);
      expect(find.text('Son Sulama · Vana Sayacı'), findsOneWidget);
      expect(find.text('Otomatik Ölçüm'), findsOneWidget);

      // 8. Tasarruf sekmesinde sezon seçici en üstte, çizgi grafiği yok, yeşil kart tıklanabilir
      await tester.tap(find.text('Tasarruf'));
      await tester.pumpAndSettle();
      expect(find.text('Normal sezon'), findsOneWidget);
      expect(find.text('90 GÜNLÜK TAHMİNİ KAZANCINIZ'), findsOneWidget);
      expect(find.text('Su Tasarrufu'), findsOneWidget);
      expect(find.text('ÖRNEK HAFTALIK TOPRAK NEMİ TAKİBİ'), findsNothing);

      await tester.tap(find.textContaining('saat az pompa'));
      await tester.pumpAndSettle();
      expect(find.text('Pompa & Enerji Kazancı'), findsOneWidget);

      await tester.tap(find.textContaining('kaçak önlendi').first);
      await tester.pumpAndSettle();
      expect(find.text('Önlenen Su Kaçağı'), findsOneWidget);

      await tester.ensureVisible(find.text('Hesapla'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, '1 saatlik pompa gideri'),
        '200',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hesapla'));
      await tester.pumpAndSettle();
      expect(find.textContaining('TL tasarruf'), findsWidgets);

      // 9. Tarlam sekmesinde Uyarılar ve Son Sulamalar ayrı çerçevelerde görünür; onaylı silme çalışır
      await tester.tap(find.text('Tarlam'));
      await tester.pumpAndSettle();
      expect(find.text('Uyarılar'), findsOneWidget);
      expect(find.text('Son Sulamalar'), findsOneWidget);
      final historyScroll = find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .last;
      await tester.scrollUntilVisible(
        find.text('Tarla & Bağlantı Ayarları'),
        250,
        scrollable: historyScroll,
      );
      await tester.ensureVisible(find.text('Tarla & Bağlantı Ayarları'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tarla & Bağlantı Ayarları'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Bu Tarlayı Sil'),
        250,
        scrollable: historyScroll,
      );
      await tester.ensureVisible(find.text('Bu Tarlayı Sil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bu Tarlayı Sil'));
      await tester.pumpAndSettle();
      expect(
        find.text('Tarlayı Silmek İstediğinize Emin Misiniz?'),
        findsOneWidget,
      );

      // Vazgeç deyince silinmez
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect((await storage.loadAll(user.id)).length, 1);

      // Evet, Sil deyince silinir ve Tarlalarım ekranına döner
      await tester.tap(find.text('Bu Tarlayı Sil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Evet, Sil'));
      await tester.pumpAndSettle();
      expect((await storage.loadAll(user.id)).isEmpty, isTrue);
      expect(find.text('Henüz Kayıtlı Tarlanız Yok'), findsOneWidget);

      // 10. Örnek Tarla ile Dene çalışır
      await tester.tap(find.text('Örnek Tarla ile Hemen Dene'));
      await tester.pumpAndSettle();
      expect(find.text('Örnek Domates Tarlası'), findsOneWidget);
    },
  );

  testWidgets(
    'Sensörsüz (0 sensör) kurulumda çiftçiye sade toprak tavı seçimi gösterilir',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final user = UserAccount(
        id: 'farmer-test',
        fullName: 'Mehmet Demir',
        identifier: 'mehmet@ornek.com',
        password: '1234',
        createdAt: DateTime(2026, 5, 1),
      );
      final auth = InMemoryAuthService(initialUser: user);
      final storage = InMemoryParcelStorage();
      await storage.saveAll(user.id, [
        ParcelProfile(
          id: 'p-1',
          name: 'Güney Domates',
          crop: Crop.tomato,
          plantingDate: DateTime(2026, 5, 1),
          region: Region.mediterranean,
          areaDekar: 15,
          soilTexture: SoilTexture.loam,
          gravel: GravelLevel.none,
          rootDepthCm: 60,
          systemType: SystemType.floodSurface,
          integrationMode: IntegrationMode.advisory,
          flowM3PerHour: 25,
          sensorCount: 0,
          sensorDepthsCm: const [],
        ),
      ]);

      await tester.pumpWidget(
        AkilliSulamaApp(
          service: MockIrrigationService(),
          storage: storage,
          sensorSource: _FixedSensorSource(),
          authService: auth,
        ),
      );
      await tester.pumpAndSettle();

      // Tarlalarım ekranından Güney Domates tarlasını aç
      expect(find.text('Güney Domates'), findsOneWidget);
      await tester.tap(find.text('Güney Domates'));
      await tester.pumpAndSettle();

      expect(find.text('Bugün Toprağın Tavı Nasıl?'), findsOneWidget);
      expect(find.text('Tavında (nemli)'), findsOneWidget);
      expect(find.textContaining('Bugün Sula'), findsOneWidget);

      await tester.ensureVisible(find.text('Tavında (nemli)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tavında (nemli)'));
      await tester.pumpAndSettle();
      expect(find.text('Bugün Sulama Yok'), findsOneWidget);

      await tester.ensureVisible(find.text('Islak / çamurlu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Islak / çamurlu'));
      await tester.pumpAndSettle();
      expect(find.text('Sulamayı Hemen Kapatın'), findsOneWidget);
    },
  );

  testWidgets(
    'İlk yüklemede 7 hazır senaryo tarlası doğrudan açılır; anomali uyarısı ve yenileme çalışır',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({});

      await tester.pumpWidget(
        AkilliSulamaApp(
          service: TrainedMlIrrigationService(),
          storage: SharedPrefsParcelStorage(),
          sensorSource: RandomSensorDataSource(random: math.Random(5)),
          authService: SharedPrefsAuthService(),
        ),
      );
      await tester.pumpAndSettle();

      // Kayıt ekranına takılmadan doğrudan Örnek Çiftçi ve 7 hazır senaryo açılır
      expect(find.text('Merhaba, Örnek'), findsOneWidget);
      expect(find.text('7 Adet'), findsOneWidget);
      expect(find.text('Senaryo 1 · Normal Sulama'), findsOneWidget);
      expect(find.text('Senaryo 3 · Boru Patlağı Anomalisi'), findsOneWidget);
      expect(find.text('Anomali: Boru Patlağı!'), findsOneWidget);

      // Boru Patlağı senaryosuna dokununca kırmızı acil anomali kartı en üstte çıkar
      await tester.tap(find.text('Senaryo 3 · Boru Patlağı Anomalisi'));
      await tester.pumpAndSettle();
      expect(find.text('ACİL ANORMAL DURUM UYARISI!'), findsOneWidget);
      expect(find.text('Boru Patlağı veya Tıkanıklık Şüphesi'), findsOneWidget);

      // Durumu Yenile'ye basınca rastgele canlı veriye geçer ve "Senaryoya Dön" açılır
      await tester.scrollUntilVisible(
        find.text('Durumu Yenile'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ListView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(find.text('Durumu Yenile'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Durumu Yenile'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView).first, const Offset(0, 3000));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Senaryoya Dön'),
        -200,
        scrollable: find
            .descendant(
              of: find.byType(ListView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Senaryoya Dön'), findsOneWidget);

      // Senaryoya Dön'e basınca tekrar Boru Patlağı anomalisine döner
      await tester.tap(find.text('Senaryoya Dön'));
      await tester.pumpAndSettle();
      expect(find.text('Boru Patlağı veya Tıkanıklık Şüphesi'), findsOneWidget);
    },
  );

  testWidgets(
    'İnternet anahtarı Online/Offline değiştirir; Röle modunda uzaktan komut internetle veya Bluetooth ile gider',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        AkilliSulamaApp(
          service: TrainedMlIrrigationService(),
          storage: SharedPrefsParcelStorage(),
          sensorSource: RandomSensorDataSource(random: math.Random(5)),
          authService: SharedPrefsAuthService(),
        ),
      );
      await tester.pumpAndSettle();

      // Senaryo 3 (Röle Kutusu) aç
      await tester.tap(find.text('Senaryo 3 · Boru Patlağı Anomalisi'));
      await tester.pumpAndSettle();

      final todayScroll = find
          .descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          )
          .first;

      expect(find.text('İnternet Bağlantısı: Açık'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Uzaktan Müdahale'),
        200,
        scrollable: todayScroll,
      );
      expect(find.text('İnternet ile'), findsOneWidget);

      // İnternet açıkken Acil Kapat doğrudan çalışır
      await tester.ensureVisible(find.text('Acil Kapat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Acil Kapat'));
      await tester.pumpAndSettle();
      expect(find.textContaining('uzaktan KAPATILDI'), findsOneWidget);
      expect(find.textContaining('Acil Kapat gönderildi (İnternet)'),
          findsOneWidget);

      // İnterneti kapat -> Offline, komut için Bluetooth gerekir
      await tester.drag(find.byType(ListView).first, const Offset(0, 3000));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.text('İnternet Bağlantısı: Kapalı'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Kutuya Bluetooth ile Bağlan'),
        200,
        scrollable: todayScroll,
      );
      expect(find.text('Bağlantı yok'), findsOneWidget);
      expect(find.text('Acil Kapat'), findsNothing);

      await tester.ensureVisible(find.text('Kutuya Bluetooth ile Bağlan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kutuya Bluetooth ile Bağlan'));
      await tester.pumpAndSettle();
      expect(find.text('Bluetooth ile'), findsOneWidget);
      await tester.ensureVisible(find.text('Otomatiğe Dön'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Otomatiğe Dön'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Otomatik moda dönüldü (Bluetooth)'),
          findsOneWidget);
    },
  );

  testWidgets(
    'Elle Sulama modundaki tarlada uzaktan komut düğmeleri gösterilmez',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        AkilliSulamaApp(
          service: TrainedMlIrrigationService(),
          storage: SharedPrefsParcelStorage(),
          sensorSource: RandomSensorDataSource(random: math.Random(5)),
          authService: SharedPrefsAuthService(),
        ),
      );
      await tester.pumpAndSettle();

      // Senaryo 1 Elle Sulama (Advisory)
      await tester.tap(find.text('Senaryo 1 · Normal Sulama'));
      await tester.pumpAndSettle();
      expect(find.text('Acil Kapat'), findsNothing);
      expect(find.textContaining('Elle sulama modunda'), findsOneWidget);
    },
  );

  testWidgets(
    'Geniş masaüstü web ekranında (1440x900) sol menü, çok sütunlu ızgara ve yan yana paneller taşmadan çalışır',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        AkilliSulamaApp(
          service: TrainedMlIrrigationService(),
          storage: SharedPrefsParcelStorage(),
          sensorSource: RandomSensorDataSource(random: math.Random(5)),
          authService: SharedPrefsAuthService(),
        ),
      );
      await tester.pumpAndSettle();

      // Masaüstü çok sütunlu Tarlalarım ızgarası
      expect(find.text('5Damla · Tarlalarım Web Paneli'), findsOneWidget);
      expect(find.text('Senaryo 1 · Normal Sulama'), findsOneWidget);
      expect(find.text('Senaryo 4 · Açık Kalan Vana'), findsOneWidget);

      // Bir tarlayı açınca sol kenar menüsü (5Damla Web + HIZLI TARLA GEÇİŞİ) gelir
      await tester.tap(find.text('Senaryo 1 · Normal Sulama'));
      await tester.pumpAndSettle();
      expect(find.text('5Damla Web'), findsOneWidget);
      expect(find.text('HIZLI TARLA GEÇİŞİ'), findsOneWidget);

      // Sol menüden doğrudan Senaryo 4'e tek tıkla geçiş
      await tester.tap(find.text('Senaryo 4 · Açık Kalan Vana').first);
      await tester.pumpAndSettle();
      expect(find.text('Sulamayı Hemen Kapatın'), findsOneWidget);

      // Tasarruf ve Tarlam sekmeleri geniş düzende hatasız açılır
      await tester.tap(find.text('Tasarruf'));
      await tester.pumpAndSettle();
      expect(find.text('90 GÜNLÜK KIYASLAMA'), findsOneWidget);

      await tester.tap(find.text('Tarlam'));
      await tester.pumpAndSettle();
      expect(find.text('Tarla Bilgilerim'), findsOneWidget);
    },
  );
}
