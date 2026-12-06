#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
valid="$root/dist/@aviorstudio_gd-redis.zip"
scratch="$(mktemp -d)"; trap 'rm -rf "$scratch"' EXIT
expect_rejected() {
  if (cd "$root" && akros package --verify-addon "$1" >/dev/null 2>&1); then
    echo "FAIL: package gate accepted $2" >&2; exit 1
  fi
  echo "PASS package gate rejected $2"
}
python3 - "$valid" "$scratch" <<'PY'
import hashlib, pathlib, stat, sys, zipfile
valid, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
with zipfile.ZipFile(valid) as source:
    entries = [(i, source.read(i)) for i in source.infolist() if not i.is_dir()]
def write(name, selected, extra=None):
    candidate = out / name / valid.name
    candidate.parent.mkdir()
    with zipfile.ZipFile(candidate, 'w') as z:
        for info, data in selected: z.writestr(info, data)
        if extra: z.writestr(*extra)
    digest = hashlib.sha256(candidate.read_bytes()).hexdigest()
    candidate.with_suffix('.zip.sha256').write_text(f"{digest}  {candidate.name}\n")
write('missing', entries[:-1])
write('unexpected', entries, ('tests/dev.gd', b'development artifact'))
write('traversal', entries, ('../escape.gd', b'unsafe'))
link = zipfile.ZipInfo('link.gd'); link.create_system = 3; link.external_attr = (stat.S_IFLNK | 0o777) << 16
write('symlink', entries, (link, b'plugin.gd'))
PY
for kind in missing unexpected traversal symlink; do expect_rejected "$scratch/$kind/@aviorstudio_gd-redis.zip" "$kind archive"; done
(cd "$root" && akros package --verify-addon "$valid")
echo "PASS package controls restored"
