#!/bin/zsh
# Checks "Calls and games (UDP)" on the Mac, with real sockets on localhost:
# several peers on one port, refused ports, the flow cap, idle flows, a network
# change, and stopping. Runs with AddressSanitizer; --leaks also looks for leaks.
set -euo pipefail
here=${0:A:h:h}
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT

# build <name> <extra compiler flags>
build() {
  local work="$out/$1"
  rsync -a "$here/Vendor/hev-socks5-tunnel/" "$work/"
  # See HOST4 in main.c for the two renamed functions.
  local rename="-Dsendto=check_sendto -Drecvfrom=check_recvfrom"
  make -s -j8 -C "$work" PP="clang" CC="clang" \
    CFLAGS="-g $2 $rename" LFLAGS="$2" static >"$work.log" 2>&1 || { cat "$work.log"; return 1; }
  clang -g -Wall ${=2} -o "$work/udp-checks" "$here/tools/udp-checks/main.c" \
    "$work/bin/libhev-socks5-tunnel.a" "$work/third-part/lwip/bin/liblwip.a" \
    "$work/third-part/yaml/bin/libyaml.a" "$work/third-part/hev-task-system/bin/libhev-task-system.a"
}

swiftc -swift-version 6 -o "$out/settings" "$here/Tunnel/NetworkMoves.swift" "$here"/Shared/*.swift \
  "$here/tools/udp-checks/main.swift"
"$out/settings"
build asan "-fsanitize=address"
"$out/asan/udp-checks"
[[ ${1:-} == --leaks ]] || exit 0
build plain ""
leaks --quiet --atExit -- "$out/plain/udp-checks" | grep -E "^FAIL|^all checks|checks failed|leaks for"
