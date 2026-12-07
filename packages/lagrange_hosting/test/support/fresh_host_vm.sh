#!/usr/bin/env bash
# sandbox/FR-1564: two fresh Ubuntu 26.04 VMs on a KVM check host, a platform
# host and a gateway joined by a private segment, each reached over ssh on a
# loopback port of the check host.
#
#   fresh_host_vm.sh up DIR PUBKEY PLATFORM_USER_DATA_B64
#     prints "platform PORT" and "gateway PORT"
#   fresh_host_vm.sh down DIR
set -euo pipefail

release=resolute
image=ubuntu-26.04-server-cloudimg-amd64.img
source_url=https://cloud-images.ubuntu.com/releases/$release/release
cache=${XDG_CACHE_HOME:-$HOME/.cache}/lagrange-fresh-host

base_image() {
	install -d -m 0700 "$cache"
	local sum
	sum=$(curl -fsSL "$source_url/SHA256SUMS" | awk -v f="*$image" '$2 == f {print $1}')
	[ -n "$sum" ] || { echo "no checksum for $image at $source_url" >&2; exit 1; }
	if ! printf '%s  %s\n' "$sum" "$cache/$image" | sha256sum -c --status >/dev/null 2>&1; then
		curl -fsSL -o "$cache/$image.part" "$source_url/$image"
		printf '%s  %s\n' "$sum" "$cache/$image.part" | sha256sum -c --status ||
			{ echo "$image does not match its published checksum" >&2; exit 1; }
		mv -- "$cache/$image.part" "$cache/$image"
	fi
}

free_port() {
	local p
	for p in $(seq "$1" "$(($1 + 99))"); do
		ss -Htln "sport = :$p" | grep -q . || { echo "$p"; return; }
	done
	echo "no free port from $1" >&2
	exit 1
}

vm() {
	local dir=$1 name=$2 index=$3 cpus=$4 mem=$5 link=$6 user_data=$7 port=$8
	qemu-img create -q -f qcow2 -F qcow2 -b "$cache/$image" "$dir/$name.qcow2" 40G
	printf '%s' "$user_data" >"$dir/$name.user-data"
	cat >"$dir/$name.network" <<EOF
version: 2
ethernets:
  uplink:
    match: {macaddress: "52:54:00:15:64:1$index"}
    dhcp4: true
  link:
    match: {macaddress: "52:54:00:15:64:2$index"}
    addresses: [10.99.0.$index/24]
EOF
	printf 'instance-id: %s\nlocal-hostname: %s\n' "$name-$(date +%s)" "$name" >"$dir/$name.meta"
	cloud-localds -N "$dir/$name.network" "$dir/$name.seed.iso" "$dir/$name.user-data" "$dir/$name.meta"
	qemu-system-x86_64 -name "$name" -enable-kvm -cpu host -smp "$cpus" -m "$mem" \
		-display none -serial "file:$dir/$name.console" -daemonize -pidfile "$dir/$name.pid" \
		-drive "file=$dir/$name.qcow2,if=virtio" \
		-drive "file=$dir/$name.seed.iso,if=virtio,format=raw" \
		-netdev "user,id=up,hostfwd=tcp:127.0.0.1:$port-:22" \
		-device "virtio-net-pci,netdev=up,mac=52:54:00:15:64:1$index" \
		-netdev "socket,id=link,$link" \
		-device "virtio-net-pci,netdev=link,mac=52:54:00:15:64:2$index"
}

user_data() {
	cat <<EOF
#cloud-config
users:
  - name: lagrange
    sudo: ALL=(ALL) NOPASSWD:ALL
    shell: /bin/bash
    ssh_authorized_keys: ["$1"]
EOF
}

up() {
	local dir=$1 pubkey=$2 platform_extra
	platform_extra=$(printf '%s' "$3" | base64 -d)
	base_image
	install -d -m 0700 "$dir"
	local link platform gateway
	link=$(free_port 22600)
	platform=$(free_port 22400)
	vm "$dir" platform 1 1 2048 "listen=127.0.0.1:$link" "$(user_data "$pubkey")
$platform_extra" "$platform"
	gateway=$(free_port $((platform + 1)))
	vm "$dir" gateway 2 4 8192 "connect=127.0.0.1:$link" "$(user_data "$pubkey")" "$gateway"
	printf 'platform %s\ngateway %s\n' "$platform" "$gateway"
}

down() {
	local dir=$1 pid
	for pid in "$dir"/*.pid; do
		[ -e "$pid" ] && kill "$(cat "$pid")" 2>/dev/null || true
	done
	rm -rf -- "$dir"
}

case "${1:-}" in
up) up "$2" "$3" "$4" ;;
down) down "$2" ;;
*) echo "usage: $0 up DIR PUBKEY PLATFORM_USER_DATA_B64 | down DIR" >&2; exit 2 ;;
esac
