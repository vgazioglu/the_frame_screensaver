# The Frame Screensaver

Linux Mint Cinnamon için Samsung The Frame tarzı sanat ekran koruyucusu.

## Gereksinimler

- **Masaüstü ortamı:** Linux Mint Cinnamon (X11)
- **Flutter SDK:** `Dart >= 3.13.7` ve Linux masaüstü desteği etkin (`flutter config --enable-linux-desktop`)
- **Sistem paketleri:**

```bash
sudo apt update
sudo apt install -y git curl clang cmake ninja-build pkg-config \
  libgtk-3-dev liblzma-dev python3 libxss1 x11-xserver-utils x11-utils dbus
```

## İlk Kurulum (Git Üzerinden)

1. **Repoyu klonlayın** (herhangi bir dizine klonlayabilirsiniz):

   ```bash
   git clone https://github.com/vgazioglu/the_frame_screensaver.git
   cd the_frame_screensaver
   ```

2. **Uygulamayı derleyin:**

   ```bash
   flutter config --enable-linux-desktop
   flutter pub get
   flutter build linux --release
   ```

3. **İsteğe bağlı olarak pencere modunda önizleyin:**

   ```bash
   ./run_preview.sh --windowed
   ```

4. **Arka plan servisini ve Cinnamon panel uygulamacığını kurun:**

   ```bash
   ./scripts/manage_service.sh enable
   ./scripts/manage_service.sh install-applet
   ```

5. **Cinnamon paneline ekleyin:**
   Cinnamon paneline sağ tıklayıp **Uygulamacıklar > Yüklü** bölümünden **The Frame Screensaver** uygulamacığını panele ekleyin.

## Servis ve Cinnamon Panel Uygulamacığı

Boşta kalma eşiğini uygulamanın ayarlarından veya panel uygulamacığından `3`, `5`, `15`, `30`, `45` ya da `60` dakika olarak seçebilirsiniz. Bu ayar, tabloların değişme aralığından bağımsızdır ve çalışan daemon tarafından yeniden başlatma gerektirmeden okunur.

Paneldeki **Asılı Müze Tablosu** sembolik ikonu servis aktifken net (içinde tablo siluetiyle), durdurulmuşken soluk görünür. Panel menüsünden servisi başlatıp durdurabilir, boşta kalma süresini değiştirebilir ve oturum açılışında otomatik başlatmayı açıp kapatabilirsiniz.

## Yönetim ve Kaldırma Komutları

```bash
# Servis durumunu ve canlı logları görüntüle
./scripts/manage_service.sh status
journalctl --user -u the-frame-screensaver.service -f

# Servisi manuel başlat / durdur / yeniden başlat
./scripts/manage_service.sh start
./scripts/manage_service.sh stop
./scripts/manage_service.sh restart

# Servisi ve otomatik başlatmayı tamamen kaldır
./scripts/manage_service.sh disable
```
