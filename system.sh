#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# ПОСТ-УСТАНОВОЧНЫЙ СКРИПТ СИСТЕМЫ (yay, Fish, Starship, Твики, Timeshift, UFW)
# ВНИМАНИЕ: Скрипт создан автором под собственные нужды и конкретное железо
# (Acer Nitro V15-51). Автор не несёт ответственности за последствия его использования.
# ==============================================================================

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
RED='\033[0;31m'
NC='\033[0m'

# Раскладка клавиатуры KDE по умолчанию (можно переопределить при запуске)
XKB_LAYOUT_LIST="${XKB_LAYOUT_LIST:-us,ru}"
XKB_OPTIONS="${XKB_OPTIONS:-grp:alt_shift_toggle}"

SUDO_PID=""

cleanup_system() {
    local rc=$?
    if [[ -n "$SUDO_PID" ]]; then
        kill "$SUDO_PID" 2>/dev/null || true
    fi
    rm -rf /tmp/yay-bin
    sudo rm -f /etc/sudoers.d/99-yay-temp
    if [[ $rc -ne 0 ]]; then
        echo -e "\n${RED}[ОШИБКА] Настройка системы прервана.${NC}" >&2
    fi
}
trap cleanup_system EXIT

if [[ $EUID -eq 0 ]]; then
    echo -e "${RED}Не запускайте этот скрипт от root! Запустите от обычного пользователя.${NC}"
    exit 1
fi

if ! ping -c 1 -W 3 archlinux.org >/dev/null 2>&1; then
    echo -e "${RED}Ошибка: Нет подключения к интернету! Проверьте Wi-Fi или кабель.${NC}"
    exit 1
fi

echo -e "${CYAN}Для настройки системы требуются права администратора.${NC}"
sudo -v
( while sleep 50; do sudo -n true 2>/dev/null || exit 0; done ) >/dev/null 2>&1 &
SUDO_PID=$!

echo -e "\n${CYAN}======================================================================${NC}"
echo -e "${CYAN}  НАСТРОЙКА СИСТЕМЫ, ОБОЛОЧКИ FISH, ТВИКОВ И TIMESHIFT (ACER NITRO)   ${NC}"
echo -e "${CYAN}======================================================================${NC}"

echo -e "\n${YELLOW}[1/5] Установка системных утилит, Fish, Starship и Timeshift...${NC}"
sudo pacman -Sy --noconfirm --needed \
    base-devel git github-cli curl ufw bluez bluez-utils \
    power-profiles-daemon timeshift pacman-contrib earlyoom \
    fish fzf starship gvfs-mtp tig highlight nano-syntax-highlighting \
    aspell aspell-en aspell-ru hunspell hunspell-en_us hunspell-ru \
    ttf-dejavu noto-fonts noto-fonts-cjk noto-fonts-emoji android-tools usbmuxd modemmanager \

sudo chsh -s /bin/fish "$USER"

echo -e "\n${YELLOW}[2/5] Применение ядерных твиков sysctl, Wi-Fi, udev и блокировки iTCO_wdt...${NC}"
sudo tee /etc/modules-load.d/network-tuning.conf > /dev/null << 'EOF'
tcp_bbr
sch_cake
EOF

sudo tee /etc/sysctl.d/99-performance-tweaks.conf > /dev/null << 'EOF'
vm.swappiness = 180
vm.max_map_count = 2147483642
vm.dirty_bytes = 268435456
vm.dirty_background_bytes = 67108864
vm.dirty_writeback_centisecs = 1500
vm.page-cluster = 0
vm.vfs_cache_pressure = 50
vm.compaction_proactiveness = 0
fs.file-max = 2097152
kernel.nmi_watchdog = 0
kernel.split_lock_mitigate = 0
dev.i915.perf_stream_paranoid = 0
net.core.default_qdisc = cake
net.ipv4.tcp_congestion_control = bbr
net.core.rmem_max = 16777216
net.core.wmem_max = 16777216
net.core.netdev_max_backlog = 16384
EOF

sudo mkdir -p /etc/NetworkManager/conf.d
sudo tee /etc/NetworkManager/conf.d/wifi-powersave-off.conf > /dev/null << 'EOF'
[connection]
wifi.powersave = 2
EOF

sudo tee /etc/udev/rules.d/99-gaming-optimizations.rules > /dev/null << 'EOF'
KERNEL=="ntsync", MODE="0660", TAG+="uaccess"
EOF

sudo tee /etc/modprobe.d/watchdog.conf > /dev/null << 'EOF'
blacklist iTCO_vendor_support
blacklist iTCO_wdt
install iTCO_wdt /bin/true
install iTCO_vendor_support /bin/true
EOF
sudo modprobe -r iTCO_wdt iTCO_vendor_support 2>/dev/null || true

echo -e "\n${YELLOW}[3/5] Настройка Konsole (Newbl1nk, 10pt), Fish, Starship и .nanorc...${NC}"
mkdir -p "$HOME/.local/share/konsole" "$HOME/.config/fish" "$HOME/.config/environment.d"

cat << 'EOF' > "$HOME/.local/share/konsole/Newbl1nk.colorscheme"
[Background]
Color=27,35,44

[BackgroundFaint]
Color=18,18,18

[BackgroundIntense]
Color=18,18,18

[Color0]
Color=27,29,30

[Color0Faint]
Color=27,29,30

[Color0Intense]
Color=80,83,84

[Color1]
Color=249,38,114

[Color1Faint]
Color=249,38,114

[Color1Intense]
Color=255,0,0

[Color2]
Color=130,180,20

[Color2Faint]
Color=130,180,20

[Color2Intense]
Color=125,214,66

[Color3]
Color=253,151,31

[Color3Faint]
Color=253,151,31

[Color3Intense]
Color=254,237,108

[Color4]
Color=78,130,170

[Color4Faint]
Color=78,130,170

[Color4Intense]
Color=12,115,194

[Color5]
Color=140,84,254

[Color5Faint]
Color=140,84,254

[Color5Intense]
Color=158,111,254

[Color6]
Color=108,130,134

[Color6Faint]
Color=70,84,87

[Color6Intense]
Color=137,156,161

[Color7]
Color=204,204,198

[Color7Faint]
Color=204,204,198

[Color7Intense]
Color=248,248,242

[Foreground]
Color=204,204,204

[ForegroundFaint]
Color=160,160,160

[ForegroundIntense]
Color=255,255,255

[General]
Blur=false
ColorRandomization=false
Description=New bl1nk
Opacity=1
Wallpaper=
EOF

cat << 'EOF' > "$HOME/.local/share/konsole/Fish.profile"
[Appearance]
ColorScheme=Newbl1nk
Font=JetBrainsMono Nerd Font,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1

[General]
Command=/bin/fish
Name=Fish
Parent=FALLBACK/
EOF

cat << 'EOF' > "$HOME/.config/konsolerc"
[Desktop Entry]
DefaultProfile=Fish.profile
EOF

cat << 'EOF' > "$HOME/.config/starship.toml"
add_newline = false

[character]
success_symbol = "[·❯❯](bold green)"
error_symbol = "[✗](bold red)[❯](bold yellow)[❯](bold green)"

[cmd_duration]
disabled = true

[directory]
read_only = " 🔒"
read_only_style = "cyan"

[git_branch]
symbol = "[ ](bold green)"
truncation_length = 6
truncation_symbol = ""
EOF

cat << 'EOF' > "$HOME/.config/fish/config.fish"
set -g -x fish_greeting ''

alias upd='sudo pacman -Syu'
alias clean='sudo pacman -Sc --noconfirm && sudo paccache -rk2'
alias gpuinfo='nvidia-smi'
alias c='clear'

function pushall --description "Add, commit and push all changes"
    set -l msg "Update scripts"
    if test (count $argv) -gt 0
        set msg "$argv"
    end
    git add . && git commit -m "$msg" && git push
end

if status is-interactive
    starship init fish | source

    functions -c fish_prompt _starship_fish_prompt
    function fish_prompt
        if set -q CMD_DURATION; and test $CMD_DURATION -gt 2000
            set -l total_s (math -s0 "$CMD_DURATION / 1000")
            set -l m (math -s0 "$total_s / 60")
            set -l s (math "$total_s % 60")
            if test $m -gt 0
                echo -n (set_color --bold yellow)"[время: "$m"м "$s"с] "(set_color normal)
            else
                set -l s_dec (math -s1 "$CMD_DURATION / 1000")
                echo -n (set_color --bold yellow)"[время: "$s_dec"с] "(set_color normal)
            end
        end
        _starship_fish_prompt
    end
end
EOF

cat << 'EOF' > "$HOME/.config/environment.d/wayland.conf"
ELECTRON_OZONE_PLATFORM_HINT=auto
MOZ_ENABLE_WAYLAND=1
EOF

cat << 'EOF' > "$HOME/.nanorc"
set historylog
set linenumbers
set titlecolor bold,lightwhite,blue
set statuscolor bold,green
set errorcolor bold,lightwhite,red
set stripecolor ,yellow
set numbercolor bold,cyan
set keycolor bold,green
bind ^S savefile main
include "/usr/share/nano-syntax-highlighting/*.nanorc"
EOF

sudo cp "$HOME/.nanorc" /root/.nanorc

cat << EOF > "$HOME/.config/kxkbrc"
[Layout]
DisplayNames=,
LayoutList=${XKB_LAYOUT_LIST}
Options=${XKB_OPTIONS}
ResetOldOptions=true
Use=true
EOF

echo -e "\n${YELLOW}[4/5] Установка AUR-помощника yay-bin...${NC}"
if ! command -v yay >/dev/null 2>&1; then
    echo "%wheel ALL=(ALL:ALL) NOPASSWD: ALL" | sudo tee /etc/sudoers.d/99-yay-temp > /dev/null
    sudo chmod 440 /etc/sudoers.d/99-yay-temp
    rm -rf /tmp/yay-bin
    git clone https://aur.archlinux.org/yay-bin.git /tmp/yay-bin
    (
        cd /tmp/yay-bin
        makepkg -si --noconfirm
    )
    sudo rm -f /etc/sudoers.d/99-yay-temp
    rm -rf /tmp/yay-bin
else
    echo -e "${GREEN}✔ yay уже установлен.${NC}"
fi

echo -e "\n${YELLOW}[5/5] Включение служб и pacman-хуков (Timeshift + paccache)...${NC}"
sudo systemctl enable ufw.service
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw --force enable
sudo systemctl enable bluetooth.service
sudo systemctl enable ModemManager.service
sudo systemctl enable power-profiles-daemon.service
sudo systemctl enable earlyoom.service
sudo systemctl enable fstrim.timer

sudo mkdir -p /etc/pacman.d/hooks
sudo tee /etc/pacman.d/hooks/10-timeshift-autosnap.hook > /dev/null << 'EOF'
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = linux
Target = nvidia*
Target = mesa
Target = plasma-desktop

[Action]
Description = Создание снимка Btrfs в Timeshift перед обновлением критических пакетов...
When = PreTransaction
Exec = /bin/sh -c 'if [ -f /etc/timeshift/timeshift.json ] && command -v timeshift >/dev/null 2>&1; then /usr/bin/timeshift --create --comments "Pacman-Auto-Snap" --tags O --scripted; fi'
EOF

sudo tee /etc/pacman.d/hooks/20-paccache-cleanup.hook > /dev/null << 'EOF'
[Trigger]
Operation = Remove
Operation = Install
Operation = Upgrade
Type = Package
Target = *

[Action]
Description = Очистка старого кэша пакетов pacman...
When = PostTransaction
Exec = /bin/sh -c '/usr/bin/paccache -rvk1 && /usr/bin/paccache -ruk0'
EOF

echo -e "\n${GREEN}Настройка системы (system.sh) успешно завершена!${NC}"
