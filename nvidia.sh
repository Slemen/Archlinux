#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# ПОСТ-УСТАНОВОЧНЫЙ СКРИПТ ДРАЙВЕРОВ NVIDIA ДЛЯ ARCH LINUX (Wayland / KDE Plasma)
# ВНИМАНИЕ: Скрипт создан автором под собственные нужды и конкретное железо
# (Acer Nitro V15-51). Автор не несёт ответственности за последствия его использования.
# ==============================================================================

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m'

SUDO_PID=""

on_exit() {
    local rc=$?
    if [[ -n "$SUDO_PID" ]]; then
        kill "$SUDO_PID" 2>/dev/null || true
    fi
    if [[ $rc -ne 0 ]]; then
        echo -e "\n${RED}[ОШИБКА] Настройка драйверов NVIDIA прервана.${NC}" >&2
    fi
}
trap on_exit EXIT

if [[ $EUID -eq 0 ]]; then
    echo -e "${RED}Не запускайте этот скрипт напрямую от root! Запустите от обычного пользователя.${NC}"
    exit 1
fi

if ! ping -c 1 -W 3 archlinux.org >/dev/null 2>&1; then
    echo -e "${RED}Ошибка: Нет подключения к интернету! Проверьте Wi-Fi или кабель.${NC}"
    exit 1
fi

echo -e "${CYAN}Для установки и настройки драйверов NVIDIA требуются права администратора.${NC}"
sudo -v
( while sleep 50; do sudo -n true 2>/dev/null || exit 0; done ) >/dev/null 2>&1 &
SUDO_PID=$!

echo -e "\n${CYAN}======================================================================${NC}"
echo -e "${CYAN}  УСТАНОВКА И НАСТРОЙКА ДРАЙВЕРОВ NVIDIA-OPEN (Wayland + PRIME + Boost)${NC}"
echo -e "${CYAN}======================================================================${NC}"

echo -e "\n${YELLOW}[1/4] Проверка репозитория [multilib] в /etc/pacman.conf...${NC}"
if grep -q "^#\[multilib\]" /etc/pacman.conf; then
    sudo python3 - << 'PY'
from pathlib import Path

p = Path("/etc/pacman.conf")
text = p.read_text(encoding="utf-8")
old = "#[multilib]\n#Include = /etc/pacman.d/mirrorlist"
new = "[multilib]\nInclude = /etc/pacman.d/mirrorlist"
if old in text:
    p.write_text(text.replace(old, new, 1), encoding="utf-8")
PY
    echo -e "${GREEN}✔ Репозиторий [multilib] активирован.${NC}"
else
    echo -e "${GREEN}✔ Репозиторий [multilib] уже включён.${NC}"
fi

echo -e "\n${YELLOW}[2/4] Установка пакетов nvidia-open, nvidia-prime, Vulkan и VA-API...${NC}"
sudo pacman -Sy --noconfirm --needed \
    nvidia-open nvidia-utils lib32-nvidia-utils nvidia-settings nvidia-prime \
    opencl-nvidia lib32-opencl-nvidia libva-nvidia-driver \
    vulkan-icd-loader lib32-vulkan-icd-loader vulkan-tools mesa-utils
echo -e "${GREEN}✔ Драйверы nvidia-open и утилита prime-run успешно установлены.${NC}"

echo -e "\n${YELLOW}[3/4] Добавление модулей i915 + NVIDIA в /etc/mkinitcpio.conf и Dynamic Boost...${NC}"
sudo cp -n /etc/mkinitcpio.conf /etc/mkinitcpio.conf.bak

MODULES_TO_ADD=()
for mod in i915 nvidia nvidia_modeset nvidia_uvm nvidia_drm; do
    if ! grep -Eq "^MODULES=\([^)]*\b${mod}\b[^)]*\)" /etc/mkinitcpio.conf; then
        MODULES_TO_ADD+=("$mod")
    fi
done

if [[ ${#MODULES_TO_ADD[@]} -gt 0 ]]; then
    ADD_STR="${MODULES_TO_ADD[*]}"
    sudo sed -i -E "s/^MODULES=\(([^)]*)\)/MODULES=(\1 ${ADD_STR})/" /etc/mkinitcpio.conf
    sudo sed -i -E 's/MODULES=\([[:space:]]+/MODULES=(/' /etc/mkinitcpio.conf
    echo -e "${GREEN}✔ Добавлены модули в mkinitcpio.conf: ${ADD_STR}${NC}"
else
    echo -e "${GREEN}✔ Все необходимые модули (i915 + NVIDIA) уже присутствуют в mkinitcpio.conf.${NC}"
fi

sudo systemctl enable nvidia-powerd.service 2>/dev/null || true
echo -e "${GREEN}✔ Служба Dynamic Boost (nvidia-powerd) включена.${NC}"

echo -e "\n${YELLOW}[4/4] Создание pacman-хука /etc/pacman.d/hooks/nvidia.hook и пересборка initramfs...${NC}"
sudo mkdir -p /etc/pacman.d/hooks
sudo tee /etc/pacman.d/hooks/nvidia.hook > /dev/null << 'EOF'
[Trigger]
Operation = Install
Operation = Upgrade
Operation = Remove
Type = Package
Target = nvidia-open
Target = nvidia-utils
Target = linux

[Action]
Description=Обновление модулей NVIDIA в initcpio
Depends=mkinitcpio
When=PostTransaction
NeedsTargets
Exec=/bin/sh -c 'while read -r trg; do case $trg in linux*) exit 0; esac; done; /usr/bin/mkinitcpio -P'
EOF

sudo mkinitcpio -P

echo -e "\n${GREEN}======================================================================${NC}"
echo -e "${GREEN}Установка драйверов nvidia-open завершена! Перезагрузите систему (reboot).${NC}"
echo -e "${GREEN}======================================================================${NC}"
