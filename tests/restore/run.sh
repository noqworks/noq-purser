#!/bin/bash
# purser restore --test against real tools, in a disposable container without network. The LUKS
# disk is a loop device: the host-wide loop lock is taken (shared with tests/run.sh and the image build).
set -euo pipefail
REPO=$(cd "$(dirname "$0")/../.." && pwd)
BASE=${PURSER_TEST_BASE:-debian:trixie}
IMAGE=purser-restore-test:${BASE#debian:}
docker build --pull -q --build-arg BASE="$BASE" -t "$IMAGE" "$REPO/tests/restore" >/dev/null
exec 8>"${PURSER_LOOP_LOCK:-/tmp/noq-purser-loop.lock}"; flock 8
rc=0
docker run --rm --network none --privileged -v "$REPO:/src:ro" --tmpfs /t:rw,exec,size=2g "$IMAGE" bash /src/tests/restore/drill.sh || rc=$?
[ "${PURSER_KEEP_IMAGE:-0}" = 1 ] || docker rmi -f "$IMAGE" >/dev/null 2>&1 || true
exit $rc
