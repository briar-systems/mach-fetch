#!/usr/bin/env bash
# run the client against a hedge: HEDGE_BINARY=<path> test/live/run.sh
set -eu
cd "$(dirname "$0")"

binary="${HEDGE_BINARY:?the hedge to run against}"
port="${PORT:-19443}"
work="$(mktemp -d)"
running=()
trap '[ ${#running[@]} -eq 0 ] || kill "${running[@]}" 2>/dev/null || true; rm -rf "$work"' EXIT

mach dep pull . >/dev/null
mach build . -p "${PROFILE:-debug}"

# a root and a leaf for localhost, which it signs
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 \
    -subj "/CN=mach-fetch live root" -addext "basicConstraints=critical,CA:TRUE" \
    -addext "keyUsage=critical,keyCertSign" \
    -keyout "$work/root.key" -out "$work/root.pem" 2>/dev/null
openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=localhost" \
    -keyout "$work/leaf.key" -out "$work/leaf.csr" 2>/dev/null
printf '%s\n' "basicConstraints=critical,CA:FALSE" "keyUsage=critical,digitalSignature" \
    "extendedKeyUsage=serverAuth" "subjectAltName=DNS:localhost" >"$work/leaf.ext"
openssl x509 -req -in "$work/leaf.csr" -CA "$work/root.pem" -CAkey "$work/root.key" -days 2 \
    -extfile "$work/leaf.ext" -out "$work/leaf.pem" 2>/dev/null
chmod 600 "$work"/*.key

# files whose byte at n is the n-th letter, over and over
mkdir "$work/content"
write() {
    yes abcdefghijklmnopqrstuvwxyz | tr -d '\n' | head -c "$2" >"$work/content/$1" || true
}
write 1k 1024
write 64k 65536
write 4m 4194304

cat >"$work/hedge.toml" <<EOF
[server]
name = "live"
[telemetry]
logs = false
traces = false
[[listener]]
name = "cleartext"
address = "127.0.0.1:$((port + 1))"
protocols = ["http/1.1", "h2"]
[[listener]]
name = "secure"
address = "127.0.0.1:$port"
protocols = ["http/1.1", "h2"]
tls = "live"
[[listener]]
name = "quic"
address = "127.0.0.1:$port"
transport = "quic"
protocols = ["h3"]
tls = "live"
[tls.live]
identity = [{ server_name = "localhost", certificate = "$work/leaf.pem", key = "$work/leaf.key" }]
default = "localhost"
[tls.live.resumption]
[host.secure]
listener = "secure"
server_name = "localhost"
[host.cleartext]
listener = "cleartext"
server_name = "localhost"
[host.quic]
listener = "quic"
server_name = "localhost"
[service.files]
kind = "static"
root = "$work/content"
[[route]]
name = "files"
host = "secure"
path = "/**"
service = "files"
EOF

"$binary" "$work/hedge.toml" >"$work/hedge.log" 2>&1 &
running+=($!)
for _ in $(seq 50); do
    grep -q 'hedge: ready' "$work/hedge.log" && break
    sleep 0.1
done
grep -q 'hedge: ready' "$work/hedge.log" || { cat "$work/hedge.log"; exit 1; }

# a proxy in the clear and one over TLS
python3 proxy.py "$((port + 2))" &
running+=($!)
python3 proxy.py "$((port + 3))" "$work/leaf.pem" "$work/leaf.key" &
running+=($!)
for proxy in 2 3; do
    for _ in $(seq 50); do
        (exec 3<>"/dev/tcp/127.0.0.1/$((port + proxy))") 2>/dev/null && break
        sleep 0.1
    done
done

# every leg is a client of its own, and they run at once
legs=()
leg() {
    local log="$work/leg-${#legs[@]}.log"
    echo "== $1, asking for $2, over HTTP/$3${4:+, through ${4#*@}}" >"$log"
    timeout 120 "out/linux-x86_64/${PROFILE:-debug}/bin/live" "$1" "$work/root.pem" "$2" "$3" "${@:4}" >>"$log" &
    legs+=($!)
}
leg "https://localhost:$port" any 2
leg "https://localhost:$port" 1 1
leg "https://localhost:$port" 2 2
leg "https://localhost:$port" 3 3
leg "https://localhost:$port" any 3
leg "http://localhost:$((port + 1))" any 1
leg "http://localhost:$((port + 1))" 2 2
for proxy in "http://live:run@localhost:$((port + 2))" "https://live:run@localhost:$((port + 3))"; do
    leg "https://localhost:$port" any 2 "$proxy"
    leg "https://localhost:$port" 1 1 "$proxy"
    leg "http://localhost:$((port + 1))" any 1 "$proxy"
done

failed=0
for i in "${!legs[@]}"; do
    wait "${legs[$i]}" || failed=1
    cat "$work/leg-$i.log"
done
exit $failed
