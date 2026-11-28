# Kurulum

[English](install.md)

Sürüm 1.1.1. İndirmeler: <https://open.noq.works/tr/projeler/purser/#indir> (GitHub sürümünde de
var). Her dosya SHA-256 değeriyle `SHA256SUMS` içinde.

## Özet

1. **Sunucuda: purser install.** Ayrı bir kullanıcı ve yalnız kutunun kullanacağı dar bir kapı kurar. pgBackRest, Borg ve restic ayarlarına bakıp bulduğu depoları önerir. Depo şifresizse açıkça uyarır.
2. **Bilgisayarda: purser-setup.** purser-setup <imaj>.img.xz /dev/diskN. Önce imajın sağlamasını ve kartın çıkarılabilir bir disk olduğunu denetler. Kutunun dilini, saat dilimini, ağını (varsayılan DHCP) ve saat sunucusunu sorar. Diskin silinip silinmeyeceğini sorar; silinecekse yeni kutu kimliğini yazarak onaylarsın. Kartı yazmak için aygıt adını bir kez daha yazarsın.
3. **Kâğıda yaz.** Kart yazılınca iki şey bir kez gösterilir: 12 haneli işlem kodu ve disk silinecekse kurtarma parolası. Kâğıda yazıp "yazdım" diyene kadar kurulum ilerlemez. Bilgisayarda ve sunucuda kopyası kalmaz; fotoğrafını çekme.
4. **Kartı tak, güç ver.** Kart, disk, Ethernet, en son güç. İlk açılış gözetimsizdir: ayarları karttan alır, kurulum bölümünü siler, diski hazırlar (camgöbeği nefes). Bitince ışığın iki ucunda nokta yanar: eşleşmeyi bekliyor.
5. **Sunucuda: purser pair.** Terminalde bir QR kod ve tek satırlık bir belirteç çıkar; on dakika geçerli, tek kullanımlıktır.
6. **Bakım anahtarını aç, QR'ı okut.** Işık mor yanıp söner. Telefonla https://<kimlik>.local adresine gir; kutunun kendi imzalı sertifikası için tarayıcının uyarısını bir kez kabul et. Eşleş'e dokun, QR'ı okut. Saat modülü varsa telefonun saati bu sırada bir kez modüle yazılır.
7. **Anahtarı kapat.** Sayfa, SSH ve kutunun ağdaki görünürlüğü kapanır. Kutu o gece ilk yedeği çeker; sabah ışık yeşilse tamamdır.

## 1. Sunucu

systemd'li Debian 12/13 ya da Ubuntu 24.04+.

```
tar xzf noq-purser-server-1.1.1.tar.gz && cd noq-purser-server-1.1.1
sudo ./install.sh                              # yerel ağ adresini bulur; seçmek için --listen <ip>
sudo nano /etc/purser/source.conf               # SOURCES=("pgbackrest:/var/lib/pgbackrest" "borg:/srv/borg" ...)
sudo purser status
```

`install.sh` kapı kullanıcısını, kapıya ait ayrı bir sshd'yi (tek port, varsayılan 2222, yalnız
kabul edilen kutuların adresleri), gece çalışan `purser-source` işini (`--timer 04:30`) ve alarm
yolunu kurar. Yeniden çalıştırılabilir. Kutudan gelen alarmlar `note <olay>` olarak gelir ve
`source.conf` içindeki `ALERT_CMD` ile yükseltilir (varsayılan: sistem günlüğü). Seçenekler:
`--port`, `--base`, `--user`, `--timer`, `--prefix`; `--uninstall` programları ve birimleri
kaldırır, veriyi bırakır.

## 2. Kart (bilgisayarında)

macOS ya da Linux. Terminal'de:

```
bash <(curl -fsSL https://open.noq.works/files/purser/purser-setup)
```

ya da `noq-purser-setup-1.1.1.tar.gz` dosyasını aç ve `bash purser-setup` çalıştır (Mac'te
`purser-setup.command` dosyasına çift tıklanabilir; ilk kez sağ tık > Aç, imzalı bir uygulama
değil, bir betik).

Araç imajı open.noq.works'ten önbelleğe indirir ve SHA-256 değerini denetler, çıkarılabilir
diskleri (kartı) listeler ve sorar: dil, saat dilimi, ağ (DHCP ya da adres), saat sunucusu
(`gateway` = modem) ve USB diskin silinip hazırlanıp hazırlanmayacağı (onay için yeni kutu
kimliğini yazarsın). `flash.sh` ardından bütün, çıkarılabilir ve en çok 256 GB olmayan diski
reddeder; aygıt adını bir kez daha yazarsın. Yazdıktan sonra işlem kodunu ve disk hazırlanacaksa
kurtarma parolasını bir kez gösterir; kâğıda yaz ve onay sözcüğünü yaz. Ayarlar ve bu tek
kullanımlık sırlar kartın küçük kurulum bölümüne (`PURSERSET`) gider; ilk açılış onları alır ve
bölümü siler. Bilgisayarda hiçbir şey kalmaz. `~/.ssh/id_ed25519.pub` varsa bakım SSH'si için karta
konur (`--no-ssh-key` ile konmaz). Elindeki bir imajla: `purser-setup <imaj.img.xz> <aygıt>`.

## 3. İlk açılış

Kart, USB disk, Ethernet, en son güç. İlk açılış gözetimsizdir: ayarlar karttan alınır, disk
yalnız onayladığın işaretle silinip LUKS2 + btrfs olarak hazırlanır, öz sınama çalışır. Disk
hazırlanırken çubuk camgöbeği nefes alır; iki ucunda nokta olan beyaz çubuk eşleşmeyi beklediğini
gösterir. Saat kaynağı yoksa (modem NTP'si ya da pil saati) kutu yedek almaz; saat modülü için
[hardware.tr.md](hardware.tr.md).

## 4. Eşleşme

```
sudo purser pair                 # QR kod ve tek satır belirteç; 10 dakika, tek kullanımlık
```

Bakım anahtarını aç (çubuk mor yanıp söner). Telefonda `https://<kimlik>.local` adresini aç
(kimlik kart etiketinde, örn. `k7rt.local`), kutunun kendi imzalı sertifikası için uyarıyı bir kez
geç, Eşleş'e dokun ve kodu okut (ya da satırı yapıştır). Kutu sunucunun anahtar parmak izini
denetler, sunucu kutunun anahtarını yalnız onun adresinden kabul eder; pil saati varsa telefonun
saati ona yazılır. Anahtarı kapat: sayfa, SSH ve mDNS kapanır. Kutu ilk neslini o gece çeker.

## Yerinde güncelleme (kart değişmeden)

Yalnız kutu yazılımı değişen sürümlerde kart değiştirmek gerekmez. Bakım anahtarını aç ve kartı kurduğun
bilgisayardan (anahtarı kutuda olan) sürüm sayfasındaki `purser-box-update` ile `noq-purser-box-<sürüm>.tar.gz`
dosyalarını, `SHA256SUMS` ile aynı klasöre indirip çalıştır:

```sh
bash purser-box-update <kutunun adresi>
```

Betik paketi `SHA256SUMS`'a karşı denetler. Gece işi çalışıyorsa hiçbir şey yapmaz. Kurulu dosyaları kutuda
`/root/purser-before-<sürüm>-*.tar.gz` olarak saklar, yeni dosyaları `box/install.sh --root /` ile koyar
(apt yok, kutu yine hiçbir şey indirmez) ve sayfayı yeniden başlatır. Ayarlar, durum, anahtarlar ve disk
olduğu gibi kalır. Son satır eski sürüme dönüş komutudur. Taban sistemi (Armbian, paketler) yenileyen
sürümlerde ise aşağıdaki kart taşıma gerekir.

## Yeni SD karta taşıma (güncelleme)

Kutu kendini hiç güncellemez. Güncellemek için yeni imaj üretip durumu taşıyın: disk anahtarı,
LUKS başlık yedeği, bildirim adresi, kutunun SSH anahtarı, kapının ana bilgisayar anahtarı,
`purser.conf` ve `/var/lib/purser`. Bir Linux makinede (korunan sunucuda değil: disk anahtarı ona
hiç değmemeli):

```sh
# tek kart okuyucu yeter: durumu imaja taşı, sonra yaz
xz -dk out/noq-purser-….img.xz                                       # .img'yi verir
image/purser-card-migrate --from /dev/sdX --to out/noq-purser-….img   # okuyucuda eski kart
image/flash.sh out/noq-purser-….img /dev/sdX                           # okuyucuda yeni kart
# ya da iki okuyucuyla: önce yaz, sonra karttan karta taşı
image/purser-card-migrate --from /dev/sdX --to /dev/sdY
```

`purser-card-migrate` imajı değiştirdikten sonra yeni bir `.img.sha256` yazar; `flash.sh` yazdığı
dosyayı denetler. Yeni imaja gömülü `setup.conf` korunur: anahtarları (ör. sabit adres) ilk
açılışta taşınan `purser.conf`'un önüne geçer. Kurulumda verilen sabit adres `purser.conf`'ta
(`NET_ADDRESS`) durur ve yeniden uygulanır; eski kartın işletim sisteminde elle yapılmış ağ ayarları
taşınmaz.

Taşınanlar: `purser.conf`, kutu kimliği, disk anahtarı, LUKS başlık yedeği, bildirim adresi, kutunun SSH
anahtarı ve kapının ana bilgisayar anahtarı, sayfanın sertifikası, bakım SSH anahtarları, saat dilimi ve
`/var/lib/purser`.

Mac'te: `purser-card-migrate` Linux ister (kartlarda ext4 var). Ağı kapatılmış bir Linux sanal makinesi (ör.
UTM, QEMU arka ucu, Debian) ve ona verilen harici bir USB kart okuyucu kullanın; yerleşik SD yuvası sanal
makineye verilemez. Açma ve taşıma işini `/dev/shm` içinde (bellekte) yapın, disk anahtarı sanal makinenin
diskine hiç inmesin; sonra sanal makineyi kapatın. `flash.sh` macOS'ta da çalışır.

Eski kart salt okunur bağlanır ve değişmeden kalır. İlk açılışta kutu taşınan yapılandırmayı ve
diski LUKS UUID'siyle bulur, sahiplenir ve gece işini sürdürür. Prototipten gelen kartta işlem kodu
yoktur: gece işi yine çalışır, haftalık hatırlatma konsolda `setup-code` ister. Prototipin artık
kullanılmayan donanım için yazdığı anahtarlar yok sayılır.

Taşımadan sonra, imaja taşıdıysanız, imaj dosyası disk anahtarını içerir: silin.

## Testler

```sh
tests/run.sh                    # donanımsız bütün takımlar, atılabilir bir kapsayıcıda
tests/run.sh --server-install   # Debian 13, Ubuntu 24.04, Ubuntu 26.04 üzerinde sunucu kurulumu
tests/run.sh --image-tools      # flash.sh ve purser-card-migrate
```

Docker gerekir; döngü aygıtlı ayrıcalıklı kapsayıcılar çalıştırır; bir test makinesinde çalıştırın.
