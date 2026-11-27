# The restore drill against REAL tools: PostgreSQL + pgBackRest, borg, restic, LUKS2 + btrfs.
# Built with network (packages); the drill itself runs with --network none.
ARG BASE=debian:trixie
FROM ${BASE}
ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update -q && apt-get -y -q upgrade && apt-get install -y -q --no-install-recommends \
      bash coreutils findutils util-linux procps postgresql pgbackrest borgbackup restic \
      cryptsetup-bin btrfs-progs kmod xxd ca-certificates \
    && rm -rf /var/lib/apt/lists/*
