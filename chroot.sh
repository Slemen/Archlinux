#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# МИНИМАЛЬНАЯ НАСТРОЙКА СИСТЕМЫ В CHROOT (Загрузка, Сеть, KDE Base, ZRAM, GRUB)
# ВНИМАНИЕ: Скрипт создан автором под собственные нужды и конкретное железо
# (Acer Nitro V15-51). Автор не несёт ответственности за последствия его использования.
# ==============================================================================

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m'

# Настройки региона и локали по умолчанию (можно переопределить при необходимости)
TIMEZONE="${TIMEZONE:-Europe/Kyiv}"
LOCALE_PRIMARY="${LOCALE_PRIMARY:-ru_RU.UTF-8}"
LOCALE_SECONDARY="${LOCALE_SECONDARY:-en_US.UTF-8}"
VCONSOLE_KEYMAP="${VCONSOLE_KEYMAP:-ruwin_alt_sh-UTF-8}"
VCONSOLE_FONT="${VCONSOLE_FONT:-cyr-sun16}"

echo -e "${CYAN}======================================================================${NC}"
echo -e "${CYAN}  БАЗОВАЯ НАСТРОЙКА В CHROOT (UEFI + GRUB + KDE Plasma + ZRAM)        ${NC}"
echo -e "${CYAN}======================================================================${NC}"

echo -e "\n${YELLOW}[1/6] Настройка часового пояса (${TIMEZONE}), локали (${LOCALE_PRIMARY}) и имени хоста...${NC}"
ln -sf "/usr/share/zoneinfo/${TIMEZONE}" /etc/localtime
hwclock --systohc

if [[ -n "$LOCALE_SECONDARY" ]]; then
    sed -i "s/^#${LOCALE_SECONDARY} UTF-8/${LOCALE_SECONDARY} UTF-8/" /etc/locale.gen
fi
sed -i "s/^#${LOCALE_PRIMARY} UTF-8/${LOCALE_PRIMARY} UTF-8/" /etc/locale.gen
locale-gen

echo "LANG=${LOCALE_PRIMARY}" > /etc/locale.conf
echo "KEYMAP=${VCONSOLE_KEYMAP}" > /etc/vconsole.conf
echo "FONT=${VCONSOLE_FONT}" >> /etc/vconsole.conf

read -rp "Введите имя компьютера (hostname, по умолчанию arch-nitro): " hostname
hostname=${hostname:-arch-nitro}
echo "$hostname" > /etc/hostname

cat << EOF > /etc/hosts
127.0.0.1   localhost
::1         localhost
127.0.1.1   ${hostname}.localdomain ${hostname}
EOF

echo -e "\n${YELLOW}[2/6] Настройка пароля root и создание пользователя...${NC}"
echo "Задайте пароль для root:"
passwd

username=""
while [[ -z "$username" || ! "$username" =~ ^[a-z_][a-z0-9_-]*$ ]]; do
    read -rp "Введите имя нового пользователя (строчными буквами, например slemen): " username
done

useradd -m -G wheel,audio,video,storage -s /bin/bash "$username"
echo "Задайте пароль для пользователя $username:"
passwd "$username"

sed -i 's/^# %wheel ALL=(ALL:ALL) ALL/%wheel ALL=(ALL:ALL) ALL/' /etc/sudoers

echo -e "\n${YELLOW}[3/6] Включение [multilib] и настройка pacman...${NC}"
sed -i 's/^#Color/Color/' /etc/pacman.conf
sed -i 's/^#ParallelDownloads.*/ParallelDownloads = 10/' /etc/pacman.conf
grep -q "^ILoveCandy" /etc/pacman.conf || sed -i '/^Color/a ILoveCandy' /etc/pacman.conf

python3 - << 'PY'
from pathlib import Path

p = Path("/etc/pacman.conf")
text = p.read_text(encoding="utf-8")
old = "#[multilib]\n#Include = /etc/pacman.d/mirrorlist"
new = "[multilib]\nInclude = /etc/pacman.d/mirrorlist"
if old in text:
    p.write_text(text.replace(old, new, 1), encoding="utf-8")
PY

pacman -Syu --noconfirm

echo -e "\n${YELLOW}[4/6] Установка окружения KDE Plasma 6, утилит, сети и шрифта...${NC}"
pacman -S --noconfirm --needed \
    plasma-meta plasma-disks plasma-desktop plasma-systemmonitor plasma-browser-integration \
    kdegraphics-thumbnailers kdenetwork-filesharing kio-extras \
    sddm sddm-kcm konsole ark dolphin dolphin-plugins \
    spectacle gwenview okular kate kcalc \
    xdg-desktop-portal-kde networkmanager partitionmanager kwalletmanager kdeconnect \
    mesa vulkan-intel intel-media-driver \
    pipewire pipewire-alsa pipewire-pulse pipewire-jack wireplumber \
    zram-generator ttf-jetbrains-mono-nerd xorg-xwayland

cat << 'EOF' > /etc/systemd/zram-generator.conf
[zram0]
zram-size = ram / 2
compression-algorithm = zstd
swap-priority = 100
fs-type = swap
EOF

mkdir -p /etc/systemd/journald.conf.d
cat << 'EOF' > /etc/systemd/journald.conf.d/99-size-limit.conf
[Journal]
SystemMaxUse=150M
RuntimeMaxUse=50M
EOF

echo -e "\n${YELLOW}[5/6] Включение базовых служб (NetworkManager, SDDM)...${NC}"
systemctl enable NetworkManager.service
systemctl enable sddm.service

echo -e "\n${YELLOW}[6/6] Установка и настройка загрузчика GRUB (UEFI)...${NC}"
pacman -S --noconfirm --needed grub efibootmgr os-prober
grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=GRUB
sed -i 's/^#GRUB_DISABLE_OS_PROBER=false/GRUB_DISABLE_OS_PROBER=false/' /etc/default/grub
grub-mkconfig -o /boot/grub/grub.cfg

echo -e "\n${GREEN}Базовая настройка chroot.sh завершена! Остальные пакеты и твики ставятся в системе.${NC}"
