#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# БАЗОВЫЙ СКРИПТ УСТАНОВКИ ARCH LINUX (UEFI + Btrfs + linux + KDE Plasma)
# ВНИМАНИЕ: Скрипт создан автором под собственные нужды и конкретное железо
# (Acer Nitro V15-51). Автор не несёт ответственности за последствия его использования.
# ==============================================================================

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m'

REPO_HOST="slemen.github.io"
REPO_PATH="Archlinux/chroot.sh"
LOG_FILE="/tmp/arch-base-setup.log"

touch "$LOG_FILE"
exec > >(tee -a "$LOG_FILE") 2>&1

echo "=== Запуск base.sh: $(date '+%Y-%m-%d %H:%M:%S') ==="

echo -e "${CYAN}======================================================================${NC}"
echo -e "${CYAN}  УСТАНОВКА ARCH LINUX (UEFI + Btrfs + Штатное ядро linux + KDE)      ${NC}"
echo -e "${CYAN}======================================================================${NC}"

if [[ ! -d /sys/firmware/efi/efivars ]]; then
    echo -e "${RED}Ошибка: Система загружена не в режиме UEFI!${NC}"
    exit 1
fi

if ! ping -c 1 -W 3 archlinux.org >/dev/null 2>&1; then
    echo -e "${RED}Ошибка: Нет подключения к интернету! Проверьте Wi-Fi (iwctl) или кабель.${NC}"
    exit 1
fi

timedatectl set-ntp true

echo -e "\n${YELLOW}Доступные диски:${NC}"
lsblk -d -p -n -l -o NAME,SIZE,MODEL | grep -vE "loop|rom|airoot"

echo ""
read -rp "Введите имя целевого диска (например, /dev/nvme0n1 или /dev/sda): " DISK

if [[ ! -b "$DISK" ]]; then
    echo -e "${RED}Ошибка: Диск $DISK не найден!${NC}"
    exit 1
fi

umount -R /mnt >/dev/null 2>&1 || true

echo -e "\n${YELLOW}Сейчас откроется cfdisk для разметки $DISK.${NC}"
echo "Создайте строго 2 раздела по порядку (для swap используется ZRAM):"
echo "  1) EFI System (512M - 1G)"
echo "  2) Linux filesystem (всё оставшееся место под Btrfs)"
echo "Не забудьте выбрать [Write] -> yes перед выходом [Quit]!"
read -rp "Нажмите Enter для запуска cfdisk..."
cfdisk "$DISK"

partprobe "$DISK" >/dev/null 2>&1 || true
sleep 1

if [[ "$DISK" == *"nvme"* || "$DISK" == *"mmcblk"* ]]; then
    P1="${DISK}p1"
    P2="${DISK}p2"
    P3="${DISK}p3"
else
    P1="${DISK}1"
    P2="${DISK}2"
    P3="${DISK}3"
fi

if [[ ! -b "$P1" || ! -b "$P2" ]]; then
    echo -e "${RED}Ошибка: Разделы $P1 и/или $P2 не найдены! Убедитесь, что сохранили таблицу разделов (Write) в cfdisk.${NC}"
    exit 1
fi

if [[ -b "$P3" ]]; then
    echo -e "${RED}Ошибка: Обнаружен третий раздел ($P3). По инструкции нужно создать строго 2 раздела!${NC}"
    exit 1
fi

EFI_PARTTYPE=$(lsblk -dn -o PARTTYPE "$P1" | tr '[:upper:]' '[:lower:]')
if [[ "$EFI_PARTTYPE" != "c12a7328-f81f-11d2-ba4b-00a0c93ec93b" ]]; then
    echo -e "${RED}Ошибка: Раздел $P1 не имеет тип 'EFI System' (текущий GUID: ${EFI_PARTTYPE:-пусто})!${NC}"
    echo "Запустите скрипт заново и выберите правильный тип [Type] -> EFI System для первого раздела."
    exit 1
fi

echo -e "\n${YELLOW}Будут отформатированы разделы:${NC}"
echo "  EFI:   $P1"
echo "  BTRFS: $P2"
read -rp "Продолжить форматирование? Все данные на разделах будут удалены! [y/N]: " CONFIRM
if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
    echo "Отмена установки."
    exit 1
fi

echo -e "\n${YELLOW}[1/6] Очистка сигнатур и форматирование разделов...${NC}"
wipefs -af "$P1" "$P2" >/dev/null
mkfs.fat -F32 -n EFI "$P1"
mkfs.btrfs -f -L ArchLinux "$P2"

echo -e "${YELLOW}[2/6] Создание и монтирование субтомов Btrfs (@, @home, @snapshots, @var_log)...${NC}"
mount "$P2" /mnt
btrfs subvolume create /mnt/@
btrfs subvolume create /mnt/@home
btrfs subvolume create /mnt/@snapshots
btrfs subvolume create /mnt/@var_log
umount /mnt

BTRFS_OPTS="noatime,compress=zstd:1,space_cache=v2,discard=async"
mount -o "${BTRFS_OPTS},subvol=@" "$P2" /mnt
mkdir -p /mnt/{boot/efi,home,.snapshots,var/log}
mount -o "${BTRFS_OPTS},subvol=@home" "$P2" /mnt/home
mount -o "${BTRFS_OPTS},subvol=@snapshots" "$P2" /mnt/.snapshots
mount -o "${BTRFS_OPTS},subvol=@var_log" "$P2" /mnt/var/log
mount "$P1" /mnt/boot/efi

echo -e "${YELLOW}[3/6] Оптимизация зеркал и pacman в Live-среде...${NC}"
sed -i 's/^#ParallelDownloads.*/ParallelDownloads = 10/' /etc/pacman.conf
if command -v reflector >/dev/null 2>&1; then
    reflector --latest 15 --protocol https --sort rate --save /etc/pacman.d/mirrorlist || true
fi
pacman -Sy --noconfirm archlinux-keyring

echo -e "${YELLOW}[4/6] Установка базовой системы, штатного ядра linux и заголовков...${NC}"
pacstrap -K /mnt base base-devel \
    linux linux-headers \
    linux-firmware intel-ucode btrfs-progs \
    networkmanager sudo nano git curl reflector

echo -e "${YELLOW}[5/6] Генерация /etc/fstab...${NC}"
genfstab -U /mnt > /mnt/etc/fstab

echo -e "${YELLOW}[6/6] Загрузка и запуск chroot.sh...${NC}"
CHROOT_URL="https://${REPO_HOST}/${REPO_PATH}?t=$(date +%s)"
curl -fsSL "$CHROOT_URL" -o /mnt/root/chroot.sh
chmod +x /mnt/root/chroot.sh

set +e
arch-chroot /mnt /root/chroot.sh
CHROOT_EXIT_CODE=$?
set -e

cp "$LOG_FILE" /mnt/var/log/arch-base-setup.log

if [[ $CHROOT_EXIT_CODE -ne 0 ]]; then
    echo -e "\n${RED}Ошибка: chroot.sh завершился с кодом $CHROOT_EXIT_CODE!${NC}"
    echo -e "${YELLOW}Разделы оставлены смонтированными в /mnt для отладки (arch-chroot /mnt).${NC}"
    exit $CHROOT_EXIT_CODE
fi

rm -f /mnt/root/chroot.sh
umount -R /mnt

echo -e "\n${GREEN}======================================================================${NC}"
echo -e "${GREEN}Установка Arch Linux полностью завершена!${NC}"
echo -e "${GREEN}======================================================================${NC}"
read -rp "Перезагрузить компьютер сейчас? [Y/n]: " REBOOT_ANS
if [[ ! "$REBOOT_ANS" =~ ^[Nn]$ ]]; then
    reboot
fi
