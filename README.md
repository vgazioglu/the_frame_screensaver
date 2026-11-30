# The Frame Screensaver

Linux Mint Cinnamon için Samsung The Frame tarzı sanat ekran koruyucusu.

## Servis ve Cinnamon panel uygulamacığı

Boşta kalma eşiğini uygulamanın ayarlarından veya panel uygulamacığından
3, 5, 15, 30, 45 ya da 60 dakika olarak seçebilirsiniz. Bu ayar, tabloların
değişme aralığından bağımsızdır ve çalışan daemon tarafından yeniden başlatma
gerektirmeden okunur.

```bash
./scripts/manage_service.sh enable
./scripts/manage_service.sh install-applet
```

Ardından Cinnamon panelini sağ tıklayıp **Uygulamacıklar > Yüklü** bölümünden
**The Frame Screensaver** uygulamacığını panele ekleyin. Panel menüsünden
servisi başlatıp durdurabilir, boşta kalma süresini değiştirebilir ve
oturum açılışında otomatik başlatmayı açıp kapatabilirsiniz.

Servis durumunu görmek için:

```bash
./scripts/manage_service.sh status
```
