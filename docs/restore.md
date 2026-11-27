# Restore

[Türkçe](restore.tr.md)

A backup whose restore has never been tried is not a backup. Do a drill every three months, and
after every change to the sources.

**Status:** the manual steps below follow from the on-disk format and the tools' own documentation and were drilled
on our own box on 24 Nov 2026: PostgreSQL (pgBackRest) and borg opened. `purser restore --test` (1.2) was tested
against real PostgreSQL, pgBackRest, borg, restic and a LUKS2 + btrfs disk (`tests/run.sh --restore`), not yet on
our own box's disk.

## The drill in one command (1.2)

`purser restore` comes with the server package (`noq-purser-server-<version>.tar.gz`; unpack it on the restore
machine, nothing needs installing). On the restore machine, as root, with the disk on USB, in the unpacked
`noq-purser-server-<version>/` directory (from the repository: `source/purser`):

```sh
sudo ./purser restore --disk /dev/sdX --list                      # generations, verdicts, marks
sudo ./purser restore --disk /dev/sdX --test <id> --pg-start \
     --pg-query 'SELECT count(*) FROM <a table you know>'
```

It asks for the recovery passphrase and, per source, the tool's passphrase (pgBackRest `repo1-cipher-pass`,
borg, restic; or `--pg-cipher-pass-file` etc.). It checks the generation against the box's list, restores every
source with its own tool in scratch space under `/var/tmp` without network, starts PostgreSQL on the restored data
(socket only, needs the server's major version installed: `--pg-bin`), runs `SELECT 1` and your query, and removes
the scratch space. When every source came back it writes **verified good (drill <date>)** onto the disk
(`denetim/iyi/<id>`). The box reads it in its next window: the page shows it, the newest two drilled generations
are kept whatever the calendar does, and the three-month reminder starts again. A generation whose suspicion was
not cleared at the box is drilled but not marked. `--no-mark` leaves the disk exactly as it was (it is then never
opened read-write); `--help` lists every option. The manual steps below do the same by hand.

Large sources take time and space: the list check reads the whole generation, a pgBackRest restore needs the
size of the database, borg reads (and decrypts) every chunk of the newest archive (`--borg-extract <path>` extracts
one path instead of reading everything). The scratch space holds restored data: use a machine you trust.

### Which generation to return to after an incident

"Verified good" means: restoring from this generation worked on that day and its content was checked. It does
not mean "clean": data that was encrypted or damaged slowly also restores without error. The return point is where
three facts meet:

1. when the incident began (people and forensics know this best);
2. the box's verdict: generations before that time without an uncleared suspicion (`son-saglam` is the box's own guess);
3. the drill mark: proof that returning from that generation works.

**Rule:** return to the newest verified-good generation from before the incident began. If there is none, drill
the newest generation from before the incident without an uncleared suspicion, then return to it.

You need: the disk, a clean Linux machine that has no access to the protected server (a laptop or
a VM with the network off), the paper pack (disk recovery passphrase, the tools' passphrases and
keys) and, if the LUKS header is damaged, the header backup (`luks-baslik.img`). The box itself is
not needed.

## 1. Open the disk read-only

```sh
lsblk -o NAME,SIZE,MODEL,TRAN                     # find the USB disk, e.g. /dev/sdX
# only if the LUKS header is damaged:
cryptsetup luksHeaderRestore /dev/sdX --header-backup-file luks-baslik.img
cryptsetup open --readonly /dev/sdX purser-restore   # asks for the recovery passphrase
mkdir -p /mnt/purser && mount -o ro /dev/mapper/purser-restore /mnt/purser
```

## 2. Choose a generation

```sh
ls /mnt/purser/nesil/            # gen-<id>: daily, uzun-<id>: weekly/monthly (pruned)
ls /mnt/purser/denetim/supheli/  # suspect generations ...
ls /mnt/purser/denetim/temiz/    # ... and the ones cleared at the box
cat /mnt/purser/denetim/meta/<id>          # bytes, files, seconds, warnings, suspicion
```

Prefer the newest generation that is not suspect, or older than the first uncleared suspect.
Check it against its list before you use it:

```sh
cd /mnt/purser/nesil/gen-<id>
grep -v '^#' /mnt/purser/denetim/liste/<id>.list | sha256sum --quiet -c
# a pruned long-retention copy holds a subset of the list:
cd /mnt/purser/nesil/uzun-<id>
grep -v '^#' /mnt/purser/denetim/liste/<id>.list | sha256sum --quiet -c --ignore-missing
```

## 3. Restore with the tool

Copy the repository you need to writable scratch space first (the disk stays read-only):

```sh
cp -a /mnt/purser/nesil/gen-<id>/<source> /restore/repo
```

- **pgBackRest**: point a pgBackRest configuration at the copy (`repo1-path=/restore/repo`, the
  stanza name and `repo1-cipher-pass` from the paper pack), then
  `pgbackrest --stanza=<stanza> restore`. A weekly/monthly copy (`uzun-<id>`) has no WAL archive:
  restore it with `--type=none` (it needs `archive-copy=y`, which carries the WAL of the full
  backup inside it). pgBackRest warns that the timeline does not advance; for a drill that is
  expected. `--type=immediate` is another option to try.
- **borg**: `borg list /restore/repo`, then `borg extract /restore/repo::<archive>` (passphrase
  or key export from the paper pack).
- **restic**: `restic -r /restore/repo snapshots`, then
  `restic -r /restore/repo restore <snapshot> --target /restore/out`.
- **dir**: the files are plain copies.

Then check something you know: the content of a file, the result of a query.

## 4. Mark what worked

`purser restore --test` marks it for you. By hand, on the restore machine with the disk mounted read-write:

```sh
install -d -m 0700 /mnt/purser/denetim/iyi
printf 'yol=tatbikat\nat=%s\nkaynaklar=%s\n' "$(date +%s)" "pgbackrest:acildi,borg-yerel:okundu" \
  > /mnt/purser/denetim/iyi/<id>
```

Only for a drill that really brought every source back. The box keeps the newest two drilled generations. To keep
one for ever: `pin <id>` at the serial console (operation code), or `touch /mnt/purser/denetim/pin/<id>` here.
At the box, `good <id>` marks a generation by hand without a drill: a note, shown apart ("by hand, no drill"), that
keeps nothing and does not count as a drill; `ungood <id>` removes either mark.

## 5. Close

```sh
umount /mnt/purser && cryptsetup close purser-restore
```

Put the disk back on the box. The box finds it by its LUKS UUID; nothing else to do.

## Layout of the disk

```
nesil/gen-<id>           read-only btrfs snapshot, one per night
nesil/uzun-<id>          read-only weekly/monthly copy (pgBackRest pruned to the newest full)
denetim/liste/<id>.list  the list of the generation as verified by the box (real hashes)
denetim/meta/<id>        bayt= dosya= sure= uyari= suphe=
denetim/supheli/<id>     reason codes of a suspect generation
denetim/temiz/<id>       the suspect was cleared at the box
denetim/pin/<id>         pinned
denetim/iyi/<id>         verified good: yol=tatbikat (a drill) or yol=elle (by hand), at=, kaynaklar=
denetim/ozet/<id>        summary for the box page: sizes and counts (no paths)
hazirlik                 staging (may be half-filled; never restore from it)
```
