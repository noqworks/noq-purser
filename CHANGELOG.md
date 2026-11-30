# Changelog / Değişiklikler

## Unreleased

### English

- **Longer night window: `MAX_MIN` 80 → 180 minutes.** On 30 November 2026 the box left a generation
  half-pulled (`partial`): a new pgBackRest full backup on Sunday and a differential one on top of it
  meant tens of gigabytes of new files, pulled and read back over the Orange Pi Zero 3's USB 2 in a window that
  started at 05:15. The half-filled staging area is kept and resumes the next night, but in a full-backup
  week it can fall behind every night. Existing boxes keep their own `purser.conf`; raise `MAX_MIN`
  there (maintenance SSH) or leave it.
- **Documentation: take daily pgBackRest backups as `incr`, not `diff`.** A differential backup grows
  until the next full one; an incremental one carries only that day's change, which is what the box
  pulls each night.

### Türkçe

- **Daha uzun gece penceresi: `MAX_MIN` 80 → 180 dakika.** 30 Kasım 2026'da kutu bir nesli yarım bıraktı
  (`partial`): pazar günü alınan yeni pgBackRest tam yedeği ve üstüne fark yedeği onlarca GB yeni
  dosya demekti; bunlar 05:15'te başlayan pencerede Orange Pi Zero 3'ün USB 2'si üzerinden çekilip geri
  okunacaktı. Yarım hazırlık alanı saklanır ve ertesi gece kaldığı yerden sürer, ama tam yedek haftasında
  her gece geride kalabilir. Kurulu kutular kendi `purser.conf`unu tutar; `MAX_MIN`'i orada (bakım SSH'si)
  yükseltebilir ya da bırakabilirsiniz.
- **Belge: günlük pgBackRest yedeğini `diff` değil `incr` alın.** Fark yedeği bir sonraki tam yedeğe kadar
  büyür; artırımlı yedek yalnız o günün değişikliğini taşır ve kutu her gece onu çeker.

## 1.2.2 — 2026-11-29

### English

- **Weekly pgBackRest expiry is a warning, not a false suspicion.** On an allowed prune day, a
  source that keeps one full backup may replace nearly its whole repository. A mass deletion is
  now `prune_mass_delete` (warning) only when every deleted path is inside a backup label that
  disappeared completely or at the oldest edge of the WAL archive, a new full backup remains,
  the newest label was not lost without a newer replacement, and no immutable file changed.
  Those proven deletions are left out of the all-sources mass count.
- The boundary stays strict: one path outside the form, one file deleted from a label that
  remains, a deletion from the middle of the archive, no full backup left, or the same cleanup
  outside the prune day remains suspect and stops deletion. Borg and restic keep their previous
  conservative mass-deletion rule because their object deletions do not prove a complete,
  healthy prune from file names alone.
- Tests: the reduced one-full-backup incident, all four boundary cases, deleting every label,
  the all-sources remainder, notification text and the box-page reason parser.

### Türkçe

- **Haftalık pgBackRest expire artık yanlış şüphe değil, uyarı.** İzinli temizlik gününde tek tam
  yedek tutan bir kaynak deponun neredeyse tamamını yenileyebilir. Toplu silme artık yalnız
  silinen her yol bütünüyle kalkmış bir yedek etiketi içinde ya da WAL arşivinin en eski
  ucundaysa, yeni bir tam yedek kalmışsa, en yeni etiket daha yenisi gelmeden kaybolmamışsa ve
  değişmez dosya değişmemişse `prune_mass_delete` (uyarı) olur. Kanıtlanan bu silmeler bütün
  kaynakların toplu silme hesabından çıkarılır.
- Sınır sert kalır: kalıp dışındaki tek yol, kalan etiketin içinden tek dosya, arşivin ortasından
  silme, hiç tam yedek kalmaması ya da aynı temizliğin izinli gün dışında yapılması şüphelidir ve
  silmeyi durdurur. Borg ve restic nesnelerinin silinmesi yalnız dosya adlarından eksiksiz ve
  sağlam bir budamayı kanıtlamadığından önceki temkinli toplu silme kuralı değişmedi.
- Sınamalar: tek tam yedek olayının küçültülmüş hali, dört sınır örneğinin tamamı, bütün
  etiketlerin silinmesi, bütün kaynaklar hesabında kalan silmeler, bildirim metni ve kutu
  sayfasının neden ayrıştırıcısı.

## 1.2.1 — 2026-11-29

### English

- **Clear a suspicion from the box page.** A suspect generation's detail now has "Clear the suspicion": the page
  shows the findings, asks for the operation code and clears the mark the console's `clear <id>` writes
  (`denetim/temiz/<id>`). The id is checked before the code, so a wrong request costs no code attempt. The
  notification says it was cleared from the page. The status card points to the red generation.
- **Update a running box in place.** `purser-box-update <box address>` (macOS or Linux, maintenance switch on)
  checks `noq-purser-box-<version>.tar.gz` against `SHA256SUMS`, keeps the installed files on the box, installs
  offline (`box/install.sh --root /`, no apt) and names the way back. Settings, state, keys and the disk are not
  touched. The release now carries the box package and the script.
- Release notes: every release on the download page had the first preview's summary; each now has its own.
- Tests: `tests/unit/clear.sh` (two suspects, deletion resuming only when none is left, a generation without a
  suspicion, ids that are not one, the page refusing a different id typed back before any code check).

### Türkçe

- **Şüphe kutunun sayfasından kaldırılır.** Şüpheli neslin ayrıntısında "Şüpheyi kaldır" var: sayfa bulguları
  gösterir, işlem kodunu ister ve konsoldaki `clear <kimlik>` ile aynı işareti yazar (`denetim/temiz/<kimlik>`).
  Kimlik koddan önce denetlenir; yanlış istek kod denemesi harcamaz. Bildirim sayfadan kaldırıldığını söyler.
  Durum kartı kırmızı nesli gösterir.
- **Çalışan kutu yerinde güncellenir.** `purser-box-update <kutunun adresi>` (macOS ya da Linux, bakım anahtarı
  açık) `noq-purser-box-<sürüm>.tar.gz`'yi `SHA256SUMS`'a karşı denetler, kurulu dosyaları kutuda saklar,
  çevrimdışı kurar (`box/install.sh --root /`, apt yok) ve dönüş yolunu yazar. Ayarlara, duruma, anahtarlara ve
  diske dokunmaz. Sürüm artık kutu paketini ve betiği de taşır.
- Sürüm notları: indirme sayfasındaki her sürümde ilk önizlemenin özeti yazıyordu; artık her sürümün kendi özeti var.
- Sınamalar: `tests/unit/clear.sh` (iki şüpheli; silme yalnız hiç şüpheli kalmayınca sürer, şüphesiz nesil,
  kimlik olmayan değerler, sayfanın başka bir kimliği kod denetiminden önce reddetmesi).

## 1.2.0 — 2026-11-27 (not released on its own; verified on a box as 1.2.1 / ayrıca yayımlanmadı, kutuda 1.2.1 olarak doğrulandı)

### English

- **"Verified good", earned by a restore drill.** `purser restore --test <id>` (server package, run on any other
  Linux machine with the box's disk attached) checks the generation against the box's list and brings every
  source back with its own tool, in scratch space and without network: pgBackRest restore (`--type=immediate`;
  weekly/monthly copies `--type=none`), optionally PostgreSQL started on it (socket only) with `SELECT 1` and a query
  of your own; the newest borg archive read in full (`extract --dry-run`) or one path extracted; restic `check` and
  restore; plain directories by the list. When every source came back it writes `denetim/iyi/<id>` on the disk
  (`yol=tatbikat`, time, per-source results). The box reads it in its next window, shows "verified good (drill
  <date>)", reports it once (`note drill_ok`) and **keeps the newest two drilled generations** whatever the
  calendar does (`DRILL_KEEP=2`, also when the disk is full). A generation with an uncleared suspicion is drilled
  but never marked, and the box ignores a mark on it. A mark only keeps: it deletes nothing, clears no suspicion and
  silences no signal. The server cannot place one (the gate has no such verb; its data lands under `nesil/`).
- **By hand: `good <id>` / `ungood <id>`** at the serial console (operation code, the id typed back). The hand
  mark (`yol=elle`) is a note shown apart ("by hand, no drill", dashed badge): it keeps nothing and is no drill.
  `ungood` removes either mark; nothing is deleted at that moment.
- **`purser restore`**: `--list` (generations with verdict, suspicion, pins and marks, and the rule for choosing a
  return point), `--copy <id> --source <name> --to <dir>`. The disk is opened read-only; only writing the mark
  reopens it read-write (`--no-mark` never does).
- **Three-month drill reminder** (MIMARI §7): 90 days after the newest drill, or after the first generation when
  there was none, a notification at most every 30 days (`drill_old`), a line in `status` and on the page. **The light
  does not change for it.** `DRILL_MAX_DAYS=90`.
- **Box page**: "Last restore drill" in the box card (and "due" when it is); the drill and hand marks look different
  in the timeline; the detail names what came back per source and whether the generation is kept as a drilled one.
- **Moving to a new SD card keeps the box as it was.** `purser-card-migrate` now also copies the box id
  (`/etc/purser/id`; before, the new card made a new one), the time zone (`/etc/timezone`, `/etc/localtime`; before,
  the new card ran its nightly job at 05:15 UTC), the page's certificate and the maintenance SSH keys. The first boot
  of a moved card applies the fixed address from the moved `purser.conf` again (before, it came up on DHCP and the
  gate, which admits one address, refused it).
- `purser status` on the server names the last drill a box reported.
- Tests: `tests/unit/good.sh` (the mark's form, links, suspects, the drill class in retention and on a full disk,
  good / ungood at the console, the reminder never touching the light, the page's parser); `tests/run.sh --restore`
  runs `purser restore --test` against real PostgreSQL, pgBackRest, borg and restic and a real LUKS2 + btrfs disk
  (read-only disk, read-write disk, suspect, damaged, wrong cipher pass, weekly copy, the box reading the mark);
  card migration and the moved card's address.
- **Generations as a horizontal timeline on the box page.** The newest is on the right with a "today" mark after
  it; gaps between nights are drawn. Each generation shows its date and time, size, the difference to the previous
  generation (files added / deleted / changed, size change), the verdict in the light's colours (green OK, yellow
  warning, red suspicion; a red ring once the suspicion was cleared at the box), source freshness, whether the
  server took the acknowledgement, and whether it is pinned. The chosen generation opens below: audit findings in
  words, files read back, time taken, the server's own check (`clean=`), retention class and restore drill
  (see "verified good" above). Phone and wide screen, light and dark, Turkish and English.
- **The box records what the timeline needs.** At publish time a summary is written next to the audit record
  (`denetim/ozet/<id>`: total bytes and files, added / deleted / changed against the previous generation, size
  change, freshness and the server's check from its list, stale sources from its note). Counts and source names
  only; no path. Generations published before this release get one later from the lists the box keeps
  (at most 8 per window). The acks the server took are kept on the SD card (`onaylar`). `nesiller` carries these
  as `key=value` fields after its three old ones. Pin and clear at the box refresh the list at once.
- The page lists every generation on the disk (before: the 14 newest), oldest first.
- Tests: the summary against an independent count of the stored lists and trees, the ack taken / waiting / sent
  next night, pin refreshing the list, the later summary equal to the night's, the page's parser on old, new and
  hostile lines, an adopted disk's generations summarised later.

### Türkçe

- **"Doğrulanmış iyi", geri yükleme tatbikatıyla kazanılır.** `purser restore --test <kimlik>` (sunucu paketi; kutunun
  diski takılı başka herhangi bir Linux makinede) nesli kutunun listesine karşı denetler ve her kaynağı kendi
  aracıyla, geçici bir yerde ve ağsız geri getirir: pgBackRest geri yüklemesi (`--type=immediate`; haftalık / aylık
  kopyalar `--type=none`), isteğe bağlı olarak üstünde PostgreSQL açılışı (yalnız soket) ve `SELECT 1` ile kendi
  sorgun; en yeni borg arşivinin tamamının okunması (`extract --dry-run`) ya da bir yolun çıkarılması; restic `check`
  ve geri yükleme; düz klasörler listeyle. Bütün kaynaklar geri gelirse diske `denetim/iyi/<kimlik>` yazar
  (`yol=tatbikat`, an, kaynak başına sonuç). Kutu bunu bir sonraki penceresinde okur, "doğrulanmış iyi (tatbikat
  <tarih>)" diye gösterir, bir kez bildirir (`note drill_ok`) ve **son iki tatbikatlı nesli** takvim ne derse desin
  korur (`DRILL_KEEP=2`, disk dolduğunda da). Şüphesi kaldırılmamış nesil tatbik edilir ama işaretlenmez; kutu da
  üstündeki işareti yok sayar. İşaret yalnız korur: hiçbir şey silmez, şüpheyi kaldırmaz, hiçbir sinyali susturmaz.
  Sunucu işaret koyamaz (kapıda böyle bir fiil yok; verisi `nesil/` altına düşer).
- **Elle: `good <kimlik>` / `ungood <kimlik>`** seri konsolda (işlem kodu, kimlik yeniden yazılır). Elle işaret
  (`yol=elle`) ayrı gösterilen bir nottur ("elle, tatbikatsız", kesik çizgili rozet): hiçbir şeyi korumaz, tatbikat
  sayılmaz. `ungood` iki işareti de kaldırır; o anda hiçbir şey silinmez.
- **`purser restore`**: `--list` (nesiller; hüküm, şüphe, sabitleme, işaretler ve dönüş noktası kuralı),
  `--copy <kimlik> --source <ad> --to <dizin>`. Disk salt okunur açılır; yalnız işareti yazmak için okuma-yazma
  yeniden açılır (`--no-mark` hiç açmaz).
- **Üç aylık tatbikat hatırlatması** (MIMARI §7): en yeni tatbikattan, hiç yoksa ilk nesilden 90 gün sonra en çok 30
  günde bir bildirim (`drill_old`), `status`'ta ve sayfada bir satır. **Işık bunun için değişmez.** `DRILL_MAX_DAYS=90`.
- **Kutu sayfası**: kutu kartında "Son geri yükleme tatbikatı" (zamanı geldiyse uyarıyla); çizelgede tatbikat ve elle
  işaret farklı görünür; ayrıntı kaynak başına neyin geri geldiğini ve neslin tatbikatlı olarak korunup korunmadığını
  söyler.
- **Yeni SD karta geçiş kutuyu olduğu gibi taşır.** `purser-card-migrate` artık kutu kimliğini (`/etc/purser/id`;
  önceden yeni kart yeni kimlik üretiyordu), saat dilimini (`/etc/timezone`, `/etc/localtime`; önceden yeni kart gece
  işini 05:15 UTC'de çalıştırıyordu), sayfa sertifikasını ve bakım SSH anahtarlarını da taşır. Taşınan kartın ilk
  açılışı taşınan `purser.conf`'taki sabit adresi yeniden uygular (önceden DHCP ile açılıyordu ve tek adres kabul eden
  kapı onu reddediyordu).
- Sunucuda `purser status`, bir kutunun bildirdiği son tatbikatı yazar.
- Sınamalar: `tests/unit/good.sh` (işaretin biçimi, bağlar, şüpheliler, saklamada ve dolu diskte tatbikat sınıfı,
  konsolda good / ungood, ışığa hiç dokunmayan hatırlatma, sayfanın ayrıştırıcısı); `tests/run.sh --restore`,
  `purser restore --test`'i gerçek PostgreSQL, pgBackRest, borg ve restic ile gerçek bir LUKS2 + btrfs diske karşı
  çalıştırır (salt okunur disk, okuma-yazma disk, şüpheli, bozuk, yanlış şifre, haftalık kopya, işareti kutunun
  okuması); kart taşıma ve taşınan kartın adresi.

#### Aynı sürümde: zaman çizelgesi / Also in this release: the timeline

- **Kutu sayfasında nesiller yatay zaman çizelgesi.** En yeni sağda, ardından "bugün" işareti; geceler arasındaki
  boşluklar çizilir. Her nesilde tarih ve saat, boyut, önceki nesle göre fark (eklenen / silinen / değişen dosya,
  boyut farkı), ışığın renkleriyle hüküm (yeşil tamam, sarı uyarı, kırmızı şüphe; şüphe kutunun başında
  kaldırıldıysa kırmızı halka), kaynak tazeliği, sunucunun onayı alıp almadığı ve sabitlenip sabitlenmediği
  görünür. Seçilen neslin ayrıntısı altta açılır: denetim bulguları sözle, geri okunan dosyalar, süre, sunucunun
  kendi doğrulaması (`clean=`), saklama sınıfı ve geri yükleme tatbikatı (yukarıda "doğrulanmış iyi"). Telefon ve geniş ekran, açık ve koyu, Türkçe ve İngilizce.
- **Kutu, çizelgenin gerektirdiğini kaydeder.** Yayın anında denetim kaydının yanına özet yazılır
  (`denetim/ozet/<kimlik>`: toplam bayt ve dosya, önceki nesle göre eklenen / silinen / değişen, boyut farkı,
  sunucunun listesindeki tazelik ve doğrulama, notundaki bayat kaynaklar). Yalnız sayı ve kaynak adı; yol yok. Bu
  sürümden önce yayımlanmış nesillerin özeti sonradan, kutunun sakladığı listelerden çıkarılır (pencere başına en
  çok 8). Sunucunun aldığı onaylar SD kartta tutulur (`onaylar`). `nesiller` bunları eski üç alanından sonra
  `anahtar=değer` olarak taşır. Kutunun başında sabitleme ve şüpheyi kaldırma listeyi hemen yeniler.
- Sayfa diskteki bütün nesilleri, eskiden yeniye listeler (önceden: en yeni 14).
- Sınamalar: özet, saklanan listelerin ve ağaçların bağımsız sayımına karşı; onay alındı / bekliyor / ertesi gece
  gitti; sabitleme listeyi yeniler; sonradan çıkarılan özet gecenin özetiyle aynı; sayfanın ayrıştırıcısı eski, yeni
  ve kötü niyetli satırlarda; devralınan diskin nesilleri sonradan özetlenir.

## 1.1.1 — 2026-11-24

### English

- **The read-back resumes across nights.** A read-back set larger than one window (a big first difference over
  USB 2) ran out of time every night, started again from the beginning the next night and never finished, so the
  generation was never published. Files read back are now kept on the box (`geri-okuma`: ctime, size, hash, path);
  the next window reads only files not read yet or touched since (another ctime or size). The transfer cannot hide a
  write: any write moves the ctime and the rsync user cannot set it back. When the window ends during the read-back
  the night is `partial` with its own message, not `verify_failed`; the kept progress is cleared when the generation
  is published or the staging area is discarded.
- **Stopping the service stops its sandboxes.** Every transient sandbox unit is now `PartOf=` the service that
  started it. Before, stopping `purser.service` left the read-back unit (`run-uNNN`) running and the disk could not
  be locked (`disk_not_closed`).
- **No false alarm after an interrupted borg run.** A borg segment numbered after the previous copy's last commit
  (`index.N`) belonged to an interrupted transaction; borg rolls it back and writes the same number again. Such a
  segment no longer makes the night suspect; a changed committed segment still does. Seen on the bench box: the
  previous copy was taken while a borg run was cut, and the next night was flagged for one rewritten segment.
- **Restore drill passed.** A generation taken by the bench box was opened read-only and restored in an isolated
  container with no network: PostgreSQL (pgBackRest) restored, recovered and opened writable; the last borg archive
  opened and the extracted files matched the live system byte for byte.
- The page calls the last sound generation by its name ("Last sound generation", not "Last night").
- Tests: a read-back cut halfway and resumed the next night; a sandbox stopped together with its service; borg
  segments before and after the last commit.

### Türkçe

- **Geri okuma geceler arasında kaldığı yerden sürüyor.** Bir pencereye sığmayan geri okuma kümesi (USB 2 üzerinden
  büyük bir ilk fark) her gece süre dolunca kesiliyor, ertesi gece baştan başlıyor ve hiç bitmiyordu; nesil
  yayımlanmıyordu. Geri okunan dosyalar artık kutuda tutuluyor (`geri-okuma`: ctime, boyut, özet, yol); sonraki pencere
  yalnız henüz okunmamış ya da o zamandan beri dokunulmuş (ctime ya da boyutu değişmiş) dosyaları okuyor. Aktarım bir
  yazmayı gizleyemez: her yazma ctime'ı ileri alır, rsync kullanıcısı onu geri alamaz. Pencere geri okuma sırasında
  biterse gece `verify_failed` değil kendi iletisiyle `partial` sayılıyor; tutulan ilerleme nesil yayımlanınca ya da
  hazırlık alanı atılınca siliniyor.
- **Servis durunca sanal alanları da duruyor.** Her geçici sanal alan birimi artık onu başlatan servise `PartOf=` ile
  bağlı. Önceden `purser.service` durdurulunca geri okuma birimi (`run-uNNN`) çalışmaya devam ediyor, disk
  kilitlenemiyordu (`disk_not_closed`).
- **Yarıda kalan borg çalışmasından sonra yanlış alarm yok.** Önceki kopyanın son kaydından (`index.N`) sonra
  numaralanan borg segmenti yarıda kalmış bir işleme aitti; borg onu geri alır ve aynı numarayla yeniden yazar. Böyle
  bir segment artık geceyi şüpheli yapmıyor; kaydedilmiş bir segmentin değişmesi yine yapıyor. Tezgâhtaki kutuda
  görüldü: önceki kopya bir borg çalışması kesilmişken alınmıştı, sonraki gece yeniden yazılan tek segment yüzünden
  işaretlendi.
- **Geri yükleme tatbikatı geçti.** Tezgâhtaki kutunun aldığı bir nesil salt okunur açılıp ağsız, izole bir
  konteynerde geri yüklendi: PostgreSQL (pgBackRest) geri yüklendi, kurtarmayı tamamlayıp yazılabilir açıldı; son borg
  arşivi açıldı, çıkarılan dosyalar canlı sistemle bayt bayt aynıydı.
- Sayfa son sağlam nesli kendi adıyla gösteriyor ("Son gece" değil "Son sağlam nesil").
- Sınamalar: yarıda kesilip ertesi gece süren geri okuma; servisiyle birlikte duran sanal alan; son kayıttan önceki ve
  sonraki borg segmentleri.

## 1.1.0 — 2026-11-23

### English

- **Server side survives a reboot and pgBackRest's `latest` link.** The nightly freeze removes pgBackRest's
  `latest` symlink from the frozen copy (restore reads `backup.info`); before, a repository with the link failed the
  night with "entries that are neither file nor directory". After a server reboot the wait step reads the journal to see
  that tonight's backup jobs finished, instead of waiting out its four hours.
- **Read-back now reads the disk, and damaged copies heal.** A restore drill on the bench box (23 Nov, isolated container,
  generation mounted read-only) restored the database cleanly but found 7 borg segment files in the first generation with
  holes: size and mtime right, parts of them never on the disk. The per-file check had hashed the page cache rsync had just
  filled. Now: caches are dropped before the read-back so it reads the disk; every night files with holes are removed from
  staging so they are pulled again and read back (size and mtime alone made rsync skip them); a file with holes after the
  transfer fails the night.
- **First fill reads the disk once.** The first generation is checked file by file against the list
  while it is written; the whole-disk scrub and the full hash scan that used to follow it are
  skipped, and the monthly scrub cycle starts from that night. On the bench box this would have
  saved hours over USB 2.
- **The page lists published generations.** The core writes a `nesiller` state file
  (`<id> <gunluk|uzun> <bytes>`) after publish and retention, while the disk is open; the page reads
  it. Before, the list came from the transfer history, which skips the first generation and keeps
  ids that retention removed, so a box with a good first backup showed "no generation yet".
- **"Open the disk (30 min)" on the page.** With the maintenance switch on, the page can unlock the disk for
  inspection or a restore drill after the operation code, like every action; it locks itself again after 30 minutes.
- **Light animations are on by default** (`LIGHT_ANIM=1`): with the stick fix in place (diode, capacitor, DIN resistor)
  the stick shows no random colours (verified on the bench box, 23 Nov), so maintenance breathes purple again instead
  of a fixed tint that was hard to tell from the state. Sticks without the fix: set `LIGHT_ANIM=0`.
- **Live transfer card and live disk usage** on the page (rate, received, phase).
- **Light.** Softer light with the cause on two LEDs; a disk that is missing or not answering is
  shown at once (udev) on the light and the page; neither the hourly tick nor anything else outside
  a running job draws over its light; steady states on the light stick; warm white on RGBW sticks.
- **Why a transfer stopped** is said: disk dropped off USB, unfinished first fill, or time out.
- **"Check the disk" card** on the page (slow USB link, drops, missing) with the disk pins drawn.
- **Case r1b** (STL, STEP, CadQuery source, print and assembly notes) replaces r1: upright USB-C /
  USB-A openings measured from a CAD model of the board, relief for the micro-HDMI nose, the tray
  lip no longer prints in mid-air, the switch ring is solid with a modelled M6 × 0.75 thread.
- **Tests and image** always build on a freshly pulled, patched base and leave nothing behind.
- **Docs:** the box sits on the same network as the server, in another room or building, not next
  to it.

### Türkçe

- **Sunucu tarafı yeniden başlatmaya ve pgBackRest'in `latest` bağlantısına dayanıyor.** Gece dondurmada pgBackRest'in
  `latest` sembolik bağlantısı kopyadan çıkarılıyor (geri yükleme `backup.info`'yu okur); önceden bağlantılı depo geceyi
  "dosya ya da dizin olmayan girdiler" ile düşürüyordu. Sunucu yeniden başladıktan sonra bekleme adımı o gecenin yedek
  işlerinin bittiğini günlükten okuyor, dört saat beklemiyor.
- **Geri okuma artık diskten yapılıyor, bozuk kopyalar kendini onarıyor.** Tezgâhtaki kutuda geri yükleme tatbikatı
  (23 Kas, izole konteyner, nesil salt okuma bağlı) veritabanını sorunsuz geri yükledi ama ilk nesilde 7 borg segment
  dosyasında delik buldu: boyut ve tarih doğru, bir kısmı diske hiç yazılmamış. Dosya dosya denetim, rsync'in az önce
  doldurduğu bellek önbelleğini okumuştu. Şimdi: geri okumadan önce önbellek boşaltılıyor, okuma diskten yapılıyor; her gece
  delikli dosyalar hazırlık alanından silinip yeniden çekiliyor ve geri okunuyor (yalnız boyut ve tarih yüzünden rsync onları
  atlıyordu); aktarımdan sonra delikli dosya kalırsa gece başarısız sayılıyor.
- **İlk dolumda disk bir kez okunur.** İlk nesil yazılırken dosya dosya listeyle denetlenir; ardından
  gelen tam disk taraması (scrub) ve tam özet taraması yapılmaz, aylık tarama sayacı o geceden
  başlar. USB 2 üzerinden bu saatler kazandırır.
- **Sayfa yayımlanmış nesilleri gösterir.** Çekirdek, disk açıkken yayından ve saklama kuralından
  sonra `nesiller` durum dosyasını (`<kimlik> <gunluk|uzun> <bayt>`) yazar; sayfa onu okur. Önceden
  liste aktarım geçmişinden geliyordu; o geçmiş ilk nesli atlıyor, saklama kuralının sildiklerini
  tutuyordu. Bu yüzden ilk yedeği sağlam alınmış kutu "henüz nesil yok" diyordu.
- **Sayfada "Diski aç (30 dk)".** Bakım anahtarı açıkken sayfa, her işlem gibi işlem kodunu alıp diski inceleme ya da geri yükleme tatbikatı için açar;
  30 dakika sonra kendiliğinden kilitlenir.
- **Işık animasyonları varsayılan olarak açık** (`LIGHT_ANIM=1`): çubuk düzeltmesi takılıyken (diyot, kondansatör,
  DIN direnci) rastgele renk görülmedi (tezgâh kutusu, 23 Kas); bakım yeniden mor nefes alıyor, durumdan ayırt
  edilmesi zor sabit bir ton yerine. Düzeltmesiz çubukta `LIGHT_ANIM=0`.
- **Canlı aktarım kartı ve canlı disk doluluğu** (hız, alınan, aşama) sayfada.
- **Işık.** Daha yumuşak ışık, nedeni iki LED'de; yok olan ya da yanıt vermeyen disk hemen (udev) ışıkta
  ve sayfada; saatlik tetik ve çalışan iş dışındaki hiçbir şey onun ışığının üstüne çizmez; ışık
  çubuğunda sabit durumlar; RGBW çubuklarda sıcak beyaz.
- **Aktarımın neden durduğu** söylenir: disk USB'den düştü, ilk dolum bitmedi ya da süre doldu.
- **"Diski denetle" kartı** sayfada (yavaş USB bağlantısı, kopmalar, yokluk), disk pinleri çizimli.
- **Kasa r1b** (STL, STEP, CadQuery kaynağı, baskı ve montaj notları) r1'in yerine: kartın CAD
  modelinden ölçülmüş dik USB-C / USB-A açıklıkları, mikro HDMI çıkıntısı için boşluk, taban dudağı
  artık havada basılmıyor, anahtar halkası tam dolu ve modellenmiş M6 × 0,75 dişli.
- **Testler ve imaj** her zaman yeni çekilmiş, yamalı bir taban üzerinde derlenir ve geride bir şey
  bırakmaz.
- **Belgeler:** kutu sunucunun yanında değil; aynı ağda, başka bir odada ya da binada durur.

## 1.0.0 — 2026-11-21

### English

First release of the rewritten code base (English code, message catalog in English and Turkish).

- **Plain hardware.** The box is a board, an unmodified USB-SATA cable and a disk. The relay,
  the voltage sense, the external LEDs, the battery clock module, the GPIO service and their
  configuration keys are removed. A `purser.conf` written by the prototype still loads: keys it
  no longer knows are ignored.
- **Always-attached disk.** Outside the window the disk is locked (LUKS closed, not mounted);
  "closed" is checked as "no mapper device and no mount" and a failure is notified. A disk that is
  missing or does not answer is recovered with one software reset of its USB device
  (authorized 0/1, else unbind/bind); otherwise an urgent notification.
- **Board LED** under `/sys/class/leds` if the board has one (`BOARD_LED`), silent otherwise.
- **Clock gate.** Time from chrony only. With an unsynchronised clock, a jump against the
  monotonic clock, disagreement with network time or a clock earlier than the image build, no
  generation is taken and a notification goes out.
- **Retention counts nights.** Weekly cuts need `LONG_MIN_NIGHTS` published generations since the
  previous cut, monthly picks `MONTHLY_MIN_WEEKS` weekly cuts; forged dates cannot speed up
  deletion.
- **Self-test** reduced to: disk on USB, link speed, SMART through the bridge, network, clock.
- **Operation code** (12 digits, Damm check digit, argon2id, doubling lock 1 min → 24 h, lock and
  reset notified) for `clear`, `pin`, `first-fill`, `disk-on`, `new-code`, `shell`, `setup`. FIDO
  support is not part of this release. A card moved from the prototype has no code: the nightly job
  runs anyway and a weekly reminder asks for `setup-code`.
- **Server side** rewritten as a site-independent `purser-source` (freeze: reflink → hard links →
  copy; verification and freshness commands from the configuration; optional `ALERT_CMD`; alert
  when no acknowledgement for 30 h, also when the box never acknowledged), `purser-gate` reading
  its base directory from the configuration, `purser-admit`, and a re-runnable `install.sh` with
  `--uninstall`. The installer replaces symlinked programs and units instead of writing through
  them.
- **Image**: `image/build-image.sh` builds the SD card image from a pinned Armbian release with
  all packages preinstalled; `image/flash.sh` (Linux, macOS) and `image/purser-card-migrate`.
- **Unchanged formats**: disk layout (`nesil/gen-*`, `nesil/uzun-*`, `denetim/…`, `hazirlik`), SD
  state files, list format `# purser-list 1`, gate protocol (`latest`, `rsync`, `ack <id>
  tamam|uyari|supheli`).

### Türkçe

Yeniden yazılmış kod tabanının ilk sürümü (kod İngilizce, ileti kataloğu İngilizce ve Türkçe).

- **Sade donanım.** Kutu bir kart, kesilmemiş bir USB-SATA kablo ve bir disktir. Röle, gerilim
  ölçümü, harici LED'ler, pilli saat modülü, GPIO servisi ve yapılandırma anahtarları çıkarıldı.
  Prototipin yazdığı `purser.conf` yüklenmeye devam eder: artık bilinmeyen anahtarlar yok sayılır.
- **Hep takılı disk.** Pencere dışında disk kilitlidir (LUKS kapalı, bağlı değil); "kapalı"
  "eşleyici aygıt yok ve bağlama yok" diye denetlenir, olmazsa bildirilir. Görünmeyen ya da yanıt
  vermeyen disk, USB aygıtının bir kez yazılımla yeniden başlatılmasıyla (authorized 0/1, olmazsa
  unbind/bind) geri getirilir; olmazsa acil bildirim.
- **Kart LED'i**: kartta varsa `/sys/class/leds` altından (`BOARD_LED`), yoksa sessiz.
- **Saat kapısı.** Saat yalnız chrony'den. Eşitlenmemiş saat, tekdüze saate göre sıçrama, ağ
  saatiyle uyuşmazlık ya da imaj tarihinden önceki saatle nesil alınmaz, bildirim gider.
- **Saklama geceleri sayar.** Haftalık kesim için önceki kesimden bu yana `LONG_MIN_NIGHTS`
  yayımlanmış nesil, aylık seçim için `MONTHLY_MIN_WEEKS` haftalık kesim gerekir; sahte tarih
  silmeyi hızlandıramaz.
- **Öz sınama** şunlara indi: USB'de disk, bağlantı hızı, köprüden SMART, ağ, saat.
- **İşlem kodu** (12 rakam, Damm sağlama rakamı, argon2id, 1 dk → 24 sa katlanan kilit, kilit ve
  sıfırlama bildirimli): `clear`, `pin`, `first-fill`, `disk-on`, `new-code`, `shell`, `setup`.
  FIDO bu sürümde yok. Prototipten taşınan kartta kod yoktur: gece işi yine çalışır, haftalık
  hatırlatma `setup-code` ister.
- **Sunucu tarafı** siteden bağımsız yeniden yazıldı: `purser-source` (dondurma: reflink → sabit
  bağ → kopya; doğrulama ve tazelik komutları yapılandırmadan; isteğe bağlı `ALERT_CMD`; 30 saat
  onay yoksa uyarı, kutu hiç onay yazmadıysa da), taban dizini yapılandırmadan okuyan `purser-gate`,
  `purser-admit` ve yeniden çalıştırılabilir, `--uninstall`'lu `install.sh`. Kurulum sembolik bağlı
  programların ve birimlerin içinden yazmaz, onları değiştirir.
- **İmaj**: `image/build-image.sh` SD kart imajını sabitlenmiş Armbian sürümünden, bütün paketler
  önceden kurulu olarak üretir; `image/flash.sh` (Linux, macOS) ve `image/purser-card-migrate`.
- **Değişmeyen biçimler**: disk düzeni (`nesil/gen-*`, `nesil/uzun-*`, `denetim/…`, `hazirlik`),
  SD durum dosyaları, liste biçimi `# purser-list 1`, kapı protokolü (`latest`, `rsync`,
  `ack <kimlik> tamam|uyari|supheli`).
