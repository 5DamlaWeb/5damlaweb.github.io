# 5Damla · Akıllı Sulama Web Paneli

🌐 **Canlı Web Adresi:** [https://axiommmm.github.io/5DamlaWeb/](https://axiommmm.github.io/5DamlaWeb/)

<p align="center">
  <a href="https://axiommmm.github.io/5DamlaWeb/">
    <img src="qr/5Damla_QR.png" alt="5Damla Akıllı Sulama Karekod" width="320" />
  </a>
</p>

Mevcut tarımsal sulama altyapısını (damla, yağmurlama, salma) ek donanım masrafı zorunluluğu olmadan optimize eden **Online + Offline Hibrit LightGBM** tabanlı akıllı sulama karar destek platformunun **Masaüstü ve Mobil Uyumlu (Responsive) Flutter Web** sürümüdür.

## Öne Çıkan Özellikler

- **Masaüstü & Mobil Uyumlu (Responsive) Web Paneli:**
  - Geniş ekranlarda (`>= 960px`) sol menü (`5Damla Web`), hızlı tarla geçiş listesi, çok sütunlu tarla kartları ve iki sütunlu yan yana karar/telemetri paneli.
  - Telefon ve tablet tarayıcılarında tek sütunlu alt menü düzeni.
- **İstemci Taraflı Online + Offline Hibrit LightGBM Motoru:**
  - **Model A (`LightGBM Online` – 18 girdi):** Canlı toprak nemi + güncel hava ve 24s yağış tahminiyle karar üretir.
  - **Model B (`LightGBM Offline` – 19 girdi):** İnternet kesikken son önbellek hava kaydı ve sensör nem düşüş trendiyle yağış tahminsiz çalışır.
  - **Canlı İnternet Anahtarı:** `Bugün` sekmesinden interneti açıp kapatarak Online ve Offline karar/komut davranışını anında karşılaştırabilirsiniz.
- **Hazır 7 Senaryo Tarlası & Anomali Tespiti:**
  - İlk açılışta *Normal Sulama*, *Yağmurlu Hava*, *Boru Patlağı*, *Açık Kalan Vana*, *Sensör Kablo Kopması*, *İnternet Yok & Sıcak Şoku* ve *Kaçak Su Girişi* senaryoları doğrudan yüklü gelir.
- **Röle Kutusu ve Otomasyon Uzaktan Müdahale:**
  - *Acil Kapat*, *Elle Başlat (15 / 30 dk)* ve *Otomatiğe Dön* komutları (çevrimdışı modda yerel Bluetooth bağlantı simülasyonuyla).
- **90 Günlük Sezon Simülasyonu & Tasarruf Analizi:**
  - Su tasarrufu, kök altına kaçak önleme, pompa saati ve isteğe bağlı TL elektrik/mazot kazancı hesabı.

## Yerelde Çalıştırma

```bash
flutter pub get
flutter run -d chrome
```

## Üretim (Production) Web Derlemesi

```bash
flutter build web --release
```

Derlenen statik web dosyaları `build/web/` klasöründe oluşur ve doğrudan GitHub Pages, Netlify, Vercel veya herhangi bir statik web sunucusunda barındırılabilir.
