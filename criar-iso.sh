#!/bin/bash
# Gera meusistema.iso. Use em Ubuntu 24.04 (64 bits): sudo bash criar-iso.sh
[ "$(id -u)" = 0 ] || { echo "Execute com sudo"; exit 1; }
set -e
apt-get update
apt-get install -y debootstrap squashfs-tools xorriso grub-pc-bin grub-efi-amd64-bin grub-common mtools dosfstools
command -v npm >/dev/null || apt-get install -y npm
mkdir -p /root/build
set -e
cd /root/build
M=http://archive.ubuntu.com/ubuntu
debootstrap --arch=amd64 --variant=minbase noble root $M
cat > root/etc/apt/sources.list <<S
deb $M noble main universe multiverse restricted
deb $M noble-updates main universe multiverse restricted
deb http://security.ubuntu.com/ubuntu noble-security main universe multiverse restricted
S
cp /etc/resolv.conf root/etc/resolv.conf
mount -t proc proc root/proc; mount --rbind /sys root/sys; mount --make-rslave root/sys
mount --rbind /dev root/dev; mount --make-rslave root/dev
printf '#!/bin/sh\nexit 101\n' > root/usr/sbin/policy-rc.d; chmod +x root/usr/sbin/policy-rc.d
chroot root /bin/bash -ec '
export DEBIAN_FRONTEND=noninteractive
dpkg --add-architecture i386
apt-get update
apt-get install -y --no-install-recommends linux-image-generic live-boot live-boot-initramfs-tools systemd-sysv sudo locales \
 xserver-xorg xinit lightdm lightdm-gtk-greeter xfce4 xfce4-terminal thunar mousepad network-manager network-manager-gnome \
 pulseaudio pavucontrol alsa-utils epiphany-browser python3 wine wine64 wine32:i386 libgl1-mesa-dri libgl1-mesa-dri:i386 \
 fonts-dejavu-core zram-tools xdg-utils adwaita-icon-theme gvfs
locale-gen pt_BR.UTF-8
echo LANG=pt_BR.UTF-8 > /etc/default/locale
printf "XKBLAYOUT=br\nXKBVARIANT=abnt2\n" > /etc/default/keyboard
useradd -m -s /bin/bash -G sudo,audio,video jogador
echo jogador:jogador | chpasswd
echo meusistema > /etc/hostname
printf "ALGO=zstd\nPERCENT=60\n" > /etc/default/zramswap
apt-get clean
'
chroot root /bin/bash -ec '
export DEBIAN_FRONTEND=noninteractive LANG=C
dpkg --configure -a
locale-gen pt_BR.UTF-8
echo LANG=pt_BR.UTF-8 > /etc/default/locale
printf "XKBMODEL=abnt2\nXKBLAYOUT=br\n" > /etc/default/keyboard
id jogador >/dev/null 2>&1 || useradd -m -s /bin/bash -G sudo,audio,video jogador
echo jogador:jogador | chpasswd
echo meusistema > /etc/hostname
printf "ALGO=zstd\nPERCENT=60\n" > /etc/default/zramswap
'
mkdir -p npm && (cd npm && npm pack @ruffle-rs/ruffle@0.8.0 >/dev/null && tar xzf *.tgz)
mkdir -p root/usr/share/ruffle && cp -r npm/package/* root/usr/share/ruffle/
cat > root/usr/share/ruffle/index.html <<'H'
<!doctype html><meta charset="utf-8"><title>Jogos Flash</title>
<style>body{margin:0;background:#222;color:#eee;font:16px sans-serif}#p{width:100vw;height:calc(100vh - 40px)}header{height:40px;line-height:40px;padding:0 8px}</style>
<header>Abrir jogo .swf: <input type="file" id="f" accept=".swf"></header><div id="p"></div>
<script src="ruffle.js"></script>
<script>
let player;
function novo(){document.getElementById('p').innerHTML='';player=window.RufflePlayer.newest().createPlayer();player.style.width=player.style.height='100%';document.getElementById('p').appendChild(player);return player.ruffle()}
document.getElementById('f').onchange=async e=>{const d=await e.target.files[0].arrayBuffer();novo().load({data:new Uint8Array(d)})};
if(location.hash==='#jogo')novo().load('jogo.swf');
</script>
H
cat > root/usr/local/bin/abrir-flash <<'P'
#!/usr/bin/python3
import http.server, os, subprocess, sys, threading
jogo = os.path.abspath(sys.argv[1]) if len(sys.argv) > 1 else None
class H(http.server.SimpleHTTPRequestHandler):
    def __init__(s, *a): super().__init__(*a, directory="/usr/share/ruffle")
    def translate_path(s, p):
        if jogo and p.split("?")[0] == "/jogo.swf": return jogo
        return super().translate_path(p)
    def log_message(s, *a): pass
srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
threading.Thread(target=srv.serve_forever, daemon=True).start()
url = "http://127.0.0.1:%d/index.html%s" % (srv.server_port, "#jogo" if jogo else "")
subprocess.run(["epiphany-browser", "--private-instance", url])
P
chmod +x root/usr/local/bin/abrir-flash
A=root/usr/share/applications
printf '[Desktop Entry]\nType=Application\nName=Jogos Flash\nExec=abrir-flash %%f\nIcon=applications-games\nMimeType=application/vnd.adobe.flash.movie;application/x-shockwave-flash;\nCategories=Game;\n' > $A/flash.desktop
printf '[Desktop Entry]\nType=Application\nName=Programa do Windows (Wine)\nExec=wine start /unix %%f\nIcon=application-x-executable\nMimeType=application/x-ms-dos-executable;application/x-msdownload;application/x-dosexec;application/x-msdos-program;application/vnd.microsoft.portable-executable;\nCategories=Utility;\n' > $A/exe.desktop
mkdir -p root/etc/xdg
printf '[Default Applications]\napplication/vnd.adobe.flash.movie=flash.desktop\napplication/x-shockwave-flash=flash.desktop\napplication/x-ms-dos-executable=exe.desktop\napplication/x-msdownload=exe.desktop\napplication/x-dosexec=exe.desktop\napplication/x-msdos-program=exe.desktop\napplication/vnd.microsoft.portable-executable=exe.desktop\n' > root/etc/xdg/mimeapps.list
mkdir -p root/etc/lightdm/lightdm.conf.d
printf '[Seat:*]\nautologin-user=jogador\nautologin-user-timeout=0\nuser-session=xfce\n' > root/etc/lightdm/lightdm.conf.d/50-auto.conf
D=root/home/jogador/Desktop; mkdir -p $D/Jogos
cp $A/flash.desktop $D/; sed -i 's/ %f//' $D/flash.desktop; chmod +x $D/flash.desktop
chroot root sh -ec 'chown -R jogador:jogador /home/jogador; update-desktop-database; update-initramfs -u; apt-get clean'
rm -rf root/usr/sbin/policy-rc.d root/var/lib/apt/lists/* root/tmp/*
: > root/etc/resolv.conf; ln -sf /run/NetworkManager/resolv.conf root/etc/resolv.conf
printf 'network:\n  version: 2\n  renderer: NetworkManager\n' > root/etc/netplan-nm.yaml
mkdir -p root/etc/netplan && mv root/etc/netplan-nm.yaml root/etc/netplan/01-nm.yaml; chmod 600 root/etc/netplan/01-nm.yaml
umount -R root/dev root/sys; umount root/proc
rm -rf iso; mkdir -p iso/live iso/boot/grub
cp root/boot/vmlinuz-* iso/live/vmlinuz; cp root/boot/initrd.img-* iso/live/initrd
mksquashfs root iso/live/filesystem.squashfs -comp xz -b 1M -noappend -no-progress
cat > iso/boot/grub/grub.cfg <<'G'
set timeout=5
menuentry "Meu Sistema" {
  linux /live/vmlinuz boot=live quiet splash
  initrd /live/initrd
}
menuentry "Meu Sistema (modo video seguro)" {
  linux /live/vmlinuz boot=live nomodeset
  initrd /live/initrd
}
G
grub-mkrescue -o meusistema.iso iso -- -volid MEUSISTEMA
echo "Pronto: /root/build/meusistema.iso"
