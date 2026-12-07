# archlinux-script-install

Набор автоматизированных скриптов для чистой установки и настройки **Arch Linux (UEFI + Btrfs + Штатное ядро `linux` + KDE Plasma 6 + Wayland)** под современные игровые ноутбуки (на примере **Acer Nitro V15-51**). Логика разделена так, чтобы в `chroot` ставился только минимум для загрузки и входа в KDE, а всё остальное настраивалось уже в готовой системе.

> **ВНИМАНИЕ (Дисклеймер):** Скрипты созданы автором под собственные нужды и конкретное оборудование (**Acer Nitro V15-51**). Автор не несёт ответственности за последствия их использования на других системах.

---

## Состав репозитория

| Файл | Назначение | Где запускается |
| :--- | :--- | :--- |
| **`base.sh`** | Разметка диска (`cfdisk`), проверка строго 2 разделов и GUID EFI, субтома Btrfs (`@`, `@home`, `@snapshots`, `@var_log`), установка `base`, `base-devel`, ядра **`linux`** и `linux-headers`, запись `fstab`, запуск `chroot.sh` и сохранение лога. | Live-образ Arch Linux (`root`) |
| **`chroot.sh`** | Минимальная настройка для загрузки и входа в систему: часовой пояс/локаль/хост (с переменными по умолчанию), пользователь, `[multilib]`, минимальный KDE (`plasma-desktop`, `sddm`, `konsole`, `dolphin`), `NetworkManager`, `pipewire`, `zram-generator`, лимит `journald`, шрифт `JetBrainsMono Nerd Font` и загрузчик `GRUB`. | Запускается автоматически из `base.sh` |
| **`menu.sh`** | Интерактивное меню пост-установки с выводом источника каждого скрипта (локальный файл или `https://slemen.github.io/Archlinux/...`), индикацией выполненных этапов и запуском скриптов в готовой системе. | Установленная система (пользователь) |
| **`system.sh`** | Проверка сети, настройка готовой системы: `yay-bin`, `fish` + `starship` + конфиги Konsole/Nano/Wayland (раскладка настраивается через переменные по умолчанию), твики `sysctl` (**CAKE + BBR**, `split_lock_mitigate=0`, `max_map_count`), отключение энергосбережения Wi-Fi, правило `udev` (`ntsync`), блокировка и выгрузка `iTCO_wdt` через `/etc/modprobe.d/watchdog.conf`, `timeshift` и автохуки `pacman` (`10-timeshift-autosnap.hook` с маской `Target = nvidia*`, `20-paccache-cleanup.hook`), `ufw`. | Установленная система (пользователь) |
| **`nvidia.sh`** | Проверка сети, установка открытого драйвера **`nvidia-open`**, **`nvidia-prime`** (`prime-run`), Vulkan, VA-API, модули в `mkinitcpio`, **Dynamic Boost** (`nvidia-powerd`) и `nvidia.hook` (с целями `nvidia-open`, `nvidia-utils` и `linux`). | Установленная система (пользователь) |
| **`apps.sh`** | Проверка сети, установка браузера `firefox`, архиваторов, `steam`, `gamemode`, медиа-пакетов (`vlc`, `qbittorrent`, `yt-dlp`, `ffmpeg`), исключение Steam из KDE Baloo, враппер **`nvgame`** (кэш шейдеров 10 ГБ без отключения неявных слоёв Vulkan и без `PULSE_LATENCY_MSEC`) и частота PipeWire `48000` Гц (без жёсткого `min-quantum`). | Установленная система (пользователь) |
| **`damx.sh`** | Установка драйвера `linuwu_sense` (с патчем `strscpy`) и **Div Acer Manager Max (DAMX)** из локального архива в `~/Документы` + хук автопересборки модуля (`95-linuwu-sense.hook` по целям `linux` и `linux-headers`) для всех установленных ядер. | Установленная система (пользователь) |
| **`verify_arch.sh`** | Автоматическая диагностика **15 ключевых узлов** системы после настройки и перезагрузки (проверка модулей и `prime-run nvidia-smi` с учётом RTD3). | Установленная система (пользователь) |

---

## Готовые команды для запуска в терминале

### 1. Базовая установка и минимальный KDE Plasma 6 (из Live-образа Arch Linux)
Подключитесь к интернету (через `iwctl` или кабель) и выполните:
```bash
curl -fsSL "https://slemen.github.io/Archlinux/base.sh?t=$(date +%s)" -o base.sh && chmod +x base.sh && ./base.sh
```

#### Памятка по разметке диска в `cfdisk` (строго 2 раздела по порядку):

| Номер раздела | Тип раздела (`Type`) | Рекомендуемый размер | Назначение |
| :---: | :--- | :--- | :--- |
| **1** | `EFI System` | `512M` – `1G` | Загрузочный раздел `/boot/efi` (FAT32) |
| **2** | `Linux filesystem` | Всё оставшееся место | Основной раздел **Btrfs** (сжатие `zstd:1`, для swap используется ZRAM) |

### 2. Интерактивное меню пост-установки (после перезагрузки в KDE)
Подключитесь к сети и выполните:
```bash
curl -fsSL "https://slemen.github.io/Archlinux/menu.sh?t=$(date +%s)" -o /tmp/menu.sh && bash /tmp/menu.sh
```

Рекомендуемый порядок в меню:
1. Настроить систему (`system.sh`) — затем при желании переоткройте Konsole, чтобы подхватился профиль `Fish` и `Starship`.
2. Установить драйверы `nvidia-open` (`nvidia.sh`) и перезагрузить ноутбук.
3. Установить программы (`apps.sh`) и DAMX (`damx.sh`), затем выполнить перезагрузку и запустить диагностику (`verify_arch.sh`).
4. Настроить **Timeshift** (тип **BTRFS**, корень на разделе Btrfs) до первого крупного обновления системы.

---

## Полезная шпаргалка после установки

* **Параметры запуска игр в Steam (NVIDIA + GameMode + кэш шейдеров 10 ГБ):**
  ```text
  nvgame %command%
  ```
* **Проверка работы дискретной видеокарты NVIDIA (`nvidia-prime`, команда `glxinfo` ставится вместе с `nvidia.sh` через `mesa-utils`):**
  ```fish
  prime-run glxinfo | grep "OpenGL renderer"
  ```
* **Кнопка Nitro:** В *Параметры системы KDE → Клавиатура → Комбинации клавиш* добавьте команду `/usr/bin/DAMX` и назначьте клавишу Nitro.

---

## Аварийное восстановление при чёрном экране

1. **Откат через текстовую консоль `TTY`:** нажмите **`Ctrl + Alt + F3`**, войдите под своим пользователем и выполните `sudo timeshift --restore`.
2. **Fallback initramfs в меню GRUB:** выберите *Дополнительные параметры для Arch Linux* → **`initramfs-linux-fallback.img`**, затем восстановите снимок в Timeshift.
3. **Текстовый режим из GRUB:** нажмите **`e`** на строке загрузки ядра, добавьте в конец строки `linux` параметр `systemd.unit=multi-user.target` и нажмите **`Ctrl + X`**.
4. **Live-флешка Arch Linux:** загрузитесь с образа, установите `timeshift` (`pacman -Sy timeshift`) и выполните `sudo timeshift --restore`.
