# Geri yükleme

[English](restore.md)

Geri yüklemesi hiç denenmemiş yedek, yedek değildir. Üç ayda bir ve kaynaklarda her değişiklikten
sonra tatbikat yapın.

**Durum:** aşağıdaki elle adımlar diskteki biçimden ve araçların kendi belgelerinden çıkar ve 24 Kas 2026'da kendi
kutumuzda tatbik edildi: PostgreSQL (pgBackRest) ve borg geri açıldı. `purser restore --test` (1.2) gerçek PostgreSQL,
pgBackRest, borg, restic ve bir LUKS2 + btrfs diskle sınandı (`tests/run.sh --restore`); kendi kutumuzun diskinde
henüz çalıştırılmadı.

## Tek komutla tatbikat (1.2)

`purser restore` sunucu paketiyle gelir (`noq-purser-server-<sürüm>.tar.gz`; geri yükleme makinesinde açman yeter,
kurulum gerekmez). Geri yükleme makinesinde, root olarak, disk USB'deyken, açılan `noq-purser-server-<sürüm>/`
dizininde (depodan: `source/purser`):

```sh
sudo ./purser restore --disk /dev/sdX --list                      # nesiller, hükümler, işaretler
sudo ./purser restore --disk /dev/sdX --test <kimlik> --pg-start \
     --pg-query 'SELECT count(*) FROM <bildiğin bir tablo>'
```

Kurtarma parolasını ve kaynak başına aracın parolasını sorar (pgBackRest `repo1-cipher-pass`, borg, restic; ya da
`--pg-cipher-pass-file` vb.). Nesli kutunun listesine karşı denetler, her kaynağı kendi aracıyla `/var/tmp` altında
geçici bir yerde ağsız geri yükler, geri yüklenen veride PostgreSQL'i açar (yalnız soket; sunucunun ana sürümü kurulu
olmalı: `--pg-bin`), `SELECT 1` ve senin sorgunu çalıştırır, geçici yeri siler. Bütün kaynaklar geri gelirse diske
**doğrulanmış iyi (tatbikat <tarih>)** yazar (`denetim/iyi/<kimlik>`). Kutu bunu bir sonraki penceresinde okur: sayfa
gösterir, son iki tatbikatlı nesil takvim ne derse desin korunur, üç aylık hatırlatma yeniden başlar. Şüphesi
kutunun başında kaldırılmamış nesil tatbik edilir ama işaretlenmez. `--no-mark` diski olduğu gibi bırakır (o zaman
disk hiç okuma-yazma açılmaz); bütün seçenekler `--help`'te. Aşağıdaki elle adımlar aynısını elle yapar.

Büyük kaynaklar zaman ve yer ister: liste denetimi bütün nesli okur, pgBackRest geri yüklemesi veritabanının boyu kadar
yer ister, borg en yeni arşivin her parçasını okur ve çözer (`--borg-extract <yol>` her şeyi okumak yerine tek bir yolu
çıkarır). Geçici yerde geri yüklenmiş veri durur: güvendiğin bir makine kullan.

### Bir olaydan sonra hangi nesle dönülür

"Doğrulanmış iyi" şu demektir: bu nesilden geri yükleme o gün çalıştı ve içerik denetlendi. "Temiz" demek değildir:
yavaşça şifrelenmiş ya da bozulmuş veri de hatasız geri yüklenir. Dönüş noktası üç bilginin kesiştiği yerdir:

1. olayın başladığı an (bunu en iyi insan ve adli inceleme bilir);
2. kutunun hükmü: o andan önceki şüphesiz ya da şüphesi kaldırılmış nesiller (`son-saglam` kutunun kendi tahminidir);
3. tatbikat işareti: o nesilden dönüşün çalıştığının kanıtı.

**Kural:** olayın başlangıcından önceki en yeni doğrulanmış iyi nesle dön. Yoksa, olaydan önceki şüphesiz en yeni nesli
önce tatbik et, sonra ona dön.

Gerekenler: disk, korunan sunucuya erişimi olmayan temiz bir Linux makine (ağı kapalı bir
dizüstü ya da sanal makine), kâğıt paket (disk kurtarma parolası, araçların parolaları ve
anahtarları) ve LUKS başlığı bozuksa başlık yedeği (`luks-baslik.img`). Kutunun kendisi gerekmez.

## 1. Diski salt okunur aç

```sh
lsblk -o NAME,SIZE,MODEL,TRAN                     # USB diski bul, ör. /dev/sdX
# yalnız LUKS başlığı bozuksa:
cryptsetup luksHeaderRestore /dev/sdX --header-backup-file luks-baslik.img
cryptsetup open --readonly /dev/sdX purser-restore   # kurtarma parolasını sorar
mkdir -p /mnt/purser && mount -o ro /dev/mapper/purser-restore /mnt/purser
```

## 2. Nesli seç

```sh
ls /mnt/purser/nesil/            # gen-<kimlik>: günlük, uzun-<kimlik>: haftalık/aylık (budanmış)
ls /mnt/purser/denetim/supheli/  # şüpheli nesiller ...
ls /mnt/purser/denetim/temiz/    # ... ve kutunun başında şüphesi kaldırılanlar
cat /mnt/purser/denetim/meta/<kimlik>      # bayt, dosya, süre, uyarılar, şüphe
```

Şüpheli olmayan en yeni nesli ya da kaldırılmamış ilk şüpheliden eskisini seçin. Kullanmadan önce
listesiyle karşılaştırın:

```sh
cd /mnt/purser/nesil/gen-<kimlik>
grep -v '^#' /mnt/purser/denetim/liste/<kimlik>.list | sha256sum --quiet -c
# budanmış uzun saklama kopyası listenin bir kısmını taşır:
cd /mnt/purser/nesil/uzun-<kimlik>
grep -v '^#' /mnt/purser/denetim/liste/<kimlik>.list | sha256sum --quiet -c --ignore-missing
```

## 3. Araçla geri yükle

Önce gereken depoyu yazılabilir bir çalışma alanına kopyalayın (disk salt okunur kalır):

```sh
cp -a /mnt/purser/nesil/gen-<kimlik>/<kaynak> /restore/repo
```

- **pgBackRest**: bir pgBackRest yapılandırmasını kopyaya yöneltin (`repo1-path=/restore/repo`,
  kâğıt paketten stanza adı ve `repo1-cipher-pass`), sonra `pgbackrest --stanza=<stanza> restore`.
  Haftalık/aylık kopyada (`uzun-<kimlik>`) WAL arşivi yoktur: `--type=none` ile geri yükleyin
  (`archive-copy=y` gerekir; tam yedeğin WAL'ını kendi içinde taşır). pgBackRest zaman çizelgesi
  ilerlemediği için uyarır; tatbikatta beklenen budur. `--type=immediate` da denenebilir.
- **borg**: `borg list /restore/repo`, sonra `borg extract /restore/repo::<arşiv>` (kâğıt paketten
  parola ya da anahtar dökümü).
- **restic**: `restic -r /restore/repo snapshots`, sonra
  `restic -r /restore/repo restore <görüntü> --target /restore/out`.
- **dir**: dosyalar düz kopyadır.

Sonra bildiğiniz bir şeyi denetleyin: bir dosyanın içeriği, bir sorgunun sonucu.

## 4. Çalışanı işaretle

`purser restore --test` bunu senin yerine yapar. Elle, geri yükleme makinesinde disk okuma-yazma bağlıyken:

```sh
install -d -m 0700 /mnt/purser/denetim/iyi
printf 'yol=tatbikat\nat=%s\nkaynaklar=%s\n' "$(date +%s)" "pgbackrest:acildi,borg-yerel:okundu" \
  > /mnt/purser/denetim/iyi/<kimlik>
```

Yalnız her kaynağı gerçekten geri getiren bir tatbikat için. Kutu son iki tatbikatlı nesli korur. Birini sonsuza dek
korumak için: seri konsolda `pin <kimlik>` (işlem kodu) ya da burada `touch /mnt/purser/denetim/pin/<kimlik>`. Kutunun
başında `good <kimlik>` bir nesli tatbikatsız, elle işaretler: ayrı gösterilen bir nottur ("elle, tatbikatsız"),
hiçbir şeyi korumaz ve tatbikat sayılmaz; `ungood <kimlik>` iki işareti de kaldırır.

## 5. Kapat

```sh
umount /mnt/purser && cryptsetup close purser-restore
```

Diski kutuya geri takın. Kutu onu LUKS UUID'siyle bulur; başka bir şey gerekmez.

## Diskin düzeni

```
nesil/gen-<kimlik>           salt okunur btrfs görüntüsü, gecede bir
nesil/uzun-<kimlik>          salt okunur haftalık/aylık kopya (pgBackRest en yeni tam yedeğe budanmış)
denetim/liste/<kimlik>.list  neslin kutunun doğruladığı listesi (gerçek özetler)
denetim/meta/<kimlik>        bayt= dosya= sure= uyari= suphe=
denetim/supheli/<kimlik>     şüpheli neslin neden kodları
denetim/temiz/<kimlik>       şüphe kutunun başında kaldırıldı
denetim/pin/<kimlik>         sabitlenmiş
denetim/ozet/<kimlik>        kutu sayfası için özet: boyutlar ve sayılar (yol yok)
denetim/iyi/<kimlik>         doğrulanmış iyi: yol=tatbikat (tatbikat) ya da yol=elle (elle), at=, kaynaklar=
hazirlik                     hazırlık alanı (yarım olabilir; asla buradan geri yükleme yapmayın)
```
