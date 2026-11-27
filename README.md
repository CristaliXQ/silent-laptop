# SilentLaptop

Автоматизированный переключатель профилей электропитания и тишины для Windows и Linux (оптимизировано под ноутбуки на базе AMD Ryzen 5 4600H + NVIDIA GeForce GTX 1650, а также любые современные ноутбуки).

Поддерживаются обе платформы:
- **Windows:** `silent.bat` (Batch + PowerShell Core)
- **Linux:** `silent.sh` (Bash + sysfs / cpufreq / nvidia-smi / systemd)

---

## Возможности и логика работы

| Подсистема | Режим SILENT (Тишина) | Режим MAX (Производительность) |
|---|---|---|
| **CPU Boost** | Отключен (`boost = 0` / `PERFBOOSTMODE 0`) — устраняет скачки вентиляторов | Агрессивный Boost включен (`boost = 1` / `PERFBOOSTMODE 2`) |
| **CPU Governor / EPP** | `powersave` / `power` (частотный лимит ~85%) | `performance` / `performance` (100% частоты) |
| **GPU (NVIDIA)** | TDP ограничен (20W или min), частоты ядра зафиксированы на 210 МГц | Дискретный режим на полную мощность (50W), лок частот снят |
| **Приоритеты процессов** | Фоновые задачи -> `EcoQoS` (Windows) / `SCHED_IDLE` + `ionice Idle` (Linux) | Все процессы возвращены в `Normal` |
| **Защита критических задач**| Прокси (`winws`, `v2ray`, `sing-box`, `xray`), IDE (`idea64`, `code`, `ghidra`), игры (`SyntaxClient`, `Minecraft`) защищены от троттлинга | Стандартный планировщик |
| **Шумные службы** | Остановка индексаторов и телеметрии с запоминанием состояния | Автоматический перезапуск остановленных служб |
| **Экран** | Яркость 20%, 60 Гц | Восстановление сохраненной яркости и частоты |
| **Сеть** | Стек сети не затрагивается во избежание обрывов VPN/прокси | Не затрагивается |

---

## Использование на Linux (`silent.sh`)

### Установка

```bash
# 1. Сделать скрипт исполняемым
chmod +x silent.sh

# 2. (Опционально) Добавить в PATH для запуска командой silent
sudo cp silent.sh /usr/local/bin/silent

# 3. (Опционально) Установка как systemd-сервиса
sudo cp silent-laptop.service /etc/systemd/system/
sudo systemctl daemon-reload
# Включение автоматического тихого режима при старте системы:
sudo systemctl enable silent-laptop.service
```

### Команды CLI

```bash
sudo ./silent.sh 1       # Включить тихий режим (SILENT)
sudo ./silent.sh 2       # Включить максимальную производительность (MAX)
sudo ./silent.sh 3       # Вывести подробный статус (STATUS)
sudo ./silent.sh 4       # Переключить режим (TOGGLE)
sudo ./silent.sh         # Интерактивное меню с подсветкой статуса
```

---

## Использование на Windows (`silent.bat`)

Запуск от имени администратора (UAC запрашивается автоматически).

```cmd
silent.bat 1       :: Включить тихий режим (SILENT)
silent.bat 2       :: Включить максимальную производительность (MAX)
silent.bat 3       :: Вывести статус и температуры (STATUS)
silent.bat 4       :: Переключить режим (TOGGLE)
silent.bat         :: Интерактивное меню
```
