#!/bin/bash
# Stage Apple's open source HFS for the built-in filesystem (bsd/sweet_hfs).
#
# The XNU build tree has no stage-script hook of its own, so this runs before
# the patch series is applied (build-xnu-4k-baseline.sh calls it when
# XNU_SWEET_HFS=1). It fetches the exact hfs release paired with this XNU
# (hfs-650.140.2 for xnu-10063.141.1) from codeload, because github.com:443 is
# not reachable from this workstation while the CI runner can use either.
#
# Source layouts copied:
#   core/            the kext's BSD half (vfsops, vnops, btree, catalog, ...)
#   hfs_encodings/   the HFSEncodings kext's converters
#
# Two edits are made while staging, both because SWEET has no AppleKeyStore:
#   * core/hfs_iokit.h: the key-wrapping API and its AppleKeyStore include are
#     guarded by CONFIG_PROTECT, which sweet_hfs_compat.h leaves undefined.
#   * TargetConditionals.h: kext-config.h includes it, and kernel builds use
#     -nostdinc, so the SDK's copy has to sit beside the sources.
set -euo pipefail

XNU_WORK=${XNU_WORK:-.cache/xnu-work}
HFS_SHA=3b4193166a8e3c00de4a9caa7bc66d42d1ca1087

target="$XNU_WORK/bsd/sweet_hfs"
if [ -d "$target/core" ]; then
	echo "sweet_hfs: already staged in $target"
	exit 0
fi
[ -f "$XNU_WORK/bsd/kern/bsd_init.c" ] || {
	echo "sweet_hfs: $XNU_WORK does not look like the XNU work tree" >&2
	exit 1
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

curl -fsSL --retry 3 --retry-all-errors \
	"https://codeload.github.com/apple-oss-distributions/hfs/tar.gz/$HFS_SHA" \
	-o "$tmp/hfs.tar.gz"
tar xzf "$tmp/hfs.tar.gz" -C "$tmp"
src=$(ls -d "$tmp"/hfs-*)
[ -d "$src/core" ] && [ -d "$src/hfs_encodings" ] || {
	echo "sweet_hfs: unexpected archive layout" >&2
	exit 1
}

mkdir -p "$target"
cp -R "$src/core" "$src/hfs_encodings" "$target/"

# SWEET has no AppleKeyStore (content protection is not built, see
# sweet_hfs_compat.h); its header is only needed for the key-wrapping API.
python3 - "$target/core/hfs_iokit.h" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
include = '#include <AppleKeyStore/AppleKeyStoreFSServices.h>\n'
first = 'int hfs_unwrap_key('
end = '__END_DECLS'
if text.count(include) != 1 or text.count(first) != 1 or text.count(end) != 1:
    raise SystemExit(f'HFS source changed: {path}')
text = text.replace(include, '#if CONFIG_PROTECT\n' + include + '#endif\n')
i, j = text.index(first), text.index(end)
text = text[:i] + '#if CONFIG_PROTECT\n' + text[i:j].rstrip('\n') + '\n#endif\n\n' + text[j:]
path.write_text(text)
PY

# hfs_encodings.h hides the converter API on iOS (TARGET_OS_IPHONE), because an
# iOS kext is not supposed to register encodings. This HFS is built into the
# kernel and compiled for an iPhoneOS target, so the whole block would vanish
# and hfs_encodings.c would fail on the undeclared hfs_to_unicode_func_t.
python3 - "$target/hfs_encodings/hfs_encodings.h" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
old = '#if !TARGET_OS_IPHONE\n'
if text.count(old) != 1:
    raise SystemExit(f'HFS source changed: {path}')
path.write_text(text.replace(old, '#if 1 /* SWEET: built-in HFS, not an iOS kext */\n'))
PY

# HFS registers its sysctls from __attribute__((constructor)) functions, which is
# the kext model. Built into the kernel those constructors run in __TEXT,__init
# before StartIOKitMatching(); with them present the boot stopped inside
# PE_lockdown_iokit before bsd_init ever ran. Drop the attribute so the chain
# stays empty -- HFS then exposes no tunables, which costs nothing here.
python3 - "$target/core/hfs.h" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
old = 'static __attribute__((__constructor__)) void'
if text.count(old) != 1:
    raise SystemExit(f'HFS source changed: {path}')
path.write_text(text.replace(old, 'static __attribute__((__unused__)) void'))
PY

# XNU asks the root filesystem to authorise itself -- bsd_init calls
# VNOP_IOCTL(rootvnode, FSIOC_KERNEL_ROOTAUTH) -- and panics with "rootvp not
# authenticated after mounting" when the answer is not zero. hfs-650 has no such
# command at all ("ROOTAUTH" appears zero times in the tree), so hfs_vnop_ioctl
# falls through to ENOTTY and the boot dies a few milliseconds after VFS_ROOT.
# This kernel boots an unsigned HFS+ volume as the root, so there is no seal to
# verify: answer success, the same way the sealed-root check would.
python3 - "$target/core/hfs_readwrite.c" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
text = path.read_text()
marker = 'switch (ap->a_command) {'
if text.count(marker) != 1:
    raise SystemExit(f'HFS source changed: {path}')
i = text.index(marker)
j = text.index('\n', i) + 1
inject = ('\n\tcase FSIOC_KERNEL_ROOTAUTH:\n'
          '\t\t/* SWEET: the root is this unsigned HFS+ volume; nothing to verify. */\n'
          '\t\treturn 0;\n')
path.write_text(text[:j] + inject + text[j:])
PY

# kext-config.h includes <TargetConditionals.h>; kernel builds are -nostdinc.
sdk=$(xcrun --sdk macosx --show-sdk-path)
cp "$sdk/usr/include/TargetConditionals.h" "$target/"

echo "sweet_hfs: staged hfs-650.140.2 ($HFS_SHA) from $src"
