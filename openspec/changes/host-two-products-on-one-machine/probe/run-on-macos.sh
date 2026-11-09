#!/usr/bin/env bash
# Boots a throwaway x86_64 Ubuntu 24.04 under QEMU's TCG, using the QEMU that
# ships inside UTM.app, and runs apparmor-attachment.sh on the image's kernel and
# then on each kernel named. Nothing is added to UTM's library; the VM exists only
# as files in the work directory, and it stops when this script exits.
#
#   run-on-macos.sh WORK_DIR IMAGE [KERNEL_VERSION ...]
#
# IMAGE is ubuntu-24.04-server-cloudimg-amd64.img from
# https://cloud-images.ubuntu.com/releases/noble/release/, checked against its
# SHA256SUMS. WORK_DIR is created if absent; deleting it deletes the VM.
set -eu

work=${1:?usage: run-on-macos.sh WORK_DIR IMAGE [KERNEL_VERSION ...]}
image=${2:?usage: run-on-macos.sh WORK_DIR IMAGE [KERNEL_VERSION ...]}
shift 2

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../../.." && pwd)
template=$root/packages/lagrange_host/priv/ansible/roles/confinement/templates/product-unshare.j2
frameworks=/Applications/UTM.app/Contents/Frameworks
port=${PROBE_SSH_PORT:-2277}

mkdir -p "$work"
image=$(cd "$(dirname "$image")" && pwd)/$(basename "$image")
cd "$work"

cat > launcher.c <<'EOF'
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
static int count; static const char **args; static void *lib;
static void *qemu(void *unused) {
  void (*init)(int, const char **) = dlsym(lib, "qemu_init");
  int (*loop)(void) = dlsym(lib, "qemu_main_loop");
  void (*done)(int) = dlsym(lib, "qemu_cleanup");
  init(count, args);
  int status = loop();
  done(status);
  exit(status);
}
int main(int argc, const char **argv) {
  lib = dlopen(argv[1], RTLD_NOW | RTLD_GLOBAL);
  if (!lib) { fprintf(stderr, "%s\n", dlerror()); return 3; }
  count = argc - 1; args = argv + 1;
  int (*tool)(int, const char **) = dlsym(lib, "main");
  if (tool) return tool(count, args);
  pthread_attr_t attr; pthread_attr_init(&attr); pthread_attr_setstacksize(&attr, 8 << 20);
  pthread_t thread; pthread_create(&thread, &attr, qemu, NULL);
  CFRunLoopRun();
  return 0;
}
EOF
clang -O1 -o launcher launcher.c -framework CoreFoundation -Wl,-rpath,"$frameworks"

[ -f key ] || ssh-keygen -q -t ed25519 -N '' -f key
mkdir -p seed
printf 'instance-id: aa-probe\nlocal-hostname: aa-probe\n' > seed/meta-data
cat > seed/user-data <<EOF
#cloud-config
users:
  - name: probe
    sudo: ALL=(ALL) NOPASSWD:ALL
    shell: /bin/bash
    ssh_authorized_keys: ["$(cat key.pub)"]
package_update: false
EOF
rm -f seed.iso
hdiutil makehybrid -quiet -o seed.iso -iso -joliet -default-volume-name cidata seed

rm -f disk.qcow2
./launcher "$frameworks/qemu-img.framework/qemu-img" create -q -f qcow2 -F qcow2 -b "$image" disk.qcow2 12G

./launcher "$frameworks/qemu-x86_64-softmmu.framework/qemu-x86_64-softmmu" \
  -L /Applications/UTM.app/Contents/Resources/qemu \
  -M q35 -accel tcg,thread=multi,tb-size=256 -cpu max -smp 2 -m 3072 \
  -display none -monitor none -serial file:serial.log \
  -drive if=virtio,format=qcow2,file=disk.qcow2 \
  -drive if=virtio,format=raw,file=seed.iso,readonly=on \
  -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$port-:22" -device virtio-net-pci,netdev=net0 &
qemu_pid=$!
stop_qemu() { if [ "$qemu_pid" -gt 0 ] 2>/dev/null; then kill "$qemu_pid" 2>/dev/null || true; fi; }
trap stop_qemu EXIT

vm() {
  ssh -q -i key -p "$port" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o ConnectTimeout=10 -o BatchMode=yes probe@127.0.0.1 "$@"
}

wait_for_ssh() {
  local tries=0
  until vm true 2>/dev/null; do
    tries=$((tries + 1))
    [ "$tries" -lt 120 ] || { echo "no ssh after 20 minutes, see $work/serial.log" >&2; exit 1; }
    kill -0 "$qemu_pid" || { echo "qemu exited, see $work/serial.log" >&2; exit 1; }
    sleep 10
  done
}

probe() {
  scp -q -i key -P "$port" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    "$here/apparmor-attachment.sh" "$template" probe@127.0.0.1:
  vm sudo bash apparmor-attachment.sh product-unshare.j2 2>&1 | tee "probe-$(vm uname -r).log"
}

wait_for_ssh
vm cloud-init status --wait >/dev/null || true
probe

for kernel in "$@"; do
  vm sudo env DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=600 -qq install -y \
    "linux-image-$kernel" "linux-modules-$kernel" >/dev/null
  vm sudo sed -i "'s/^GRUB_DEFAULT=.*/GRUB_DEFAULT=\"Advanced options for Ubuntu>Ubuntu, with Linux $kernel\"/'" /etc/default/grub
  vm sudo update-grub >/dev/null 2>&1
  vm sudo reboot || true
  sleep 30
  wait_for_ssh
  [ "$(vm uname -r)" = "$kernel" ] || { echo "booted $(vm uname -r), wanted $kernel" >&2; exit 1; }
  probe
done

vm sudo poweroff || true
