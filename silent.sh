#!/usr/bin/env bash
# ==============================================================================
# SilentLaptop (Linux Edition)
# Comprehensive Hardware & Process Performance/Quiet Mode Switcher
# Optimized for AMD Ryzen (Ryzen 5 4600H) + NVIDIA GeForce (GTX 1650) & All Laptops
# ==============================================================================

# Elevation check
if [ "$EUID" -ne 0 ]; then
    if command -v sudo >/dev/null 2>&1; then
        exec sudo -- "$0" "$@"
    else
        echo "ERROR: Root privileges required. Run with sudo." >&2
        exit 1
    fi
fi

# Directory & State Files
STATE_DIR="/var/lib/SilentLaptop"
[ -d "$STATE_DIR" ] || mkdir -p "$STATE_DIR" 2>/dev/null || STATE_DIR="/tmp/SilentLaptop"
[ -d "$STATE_DIR" ] || mkdir -p "$STATE_DIR" 2>/dev/null

FLAG_FILE="$STATE_DIR/active.flag"
STATE_FILE="$STATE_DIR/state.json"
MONITOR_PID_FILE="$STATE_DIR/monitor.pid"
MONITOR_SCRIPT="$STATE_DIR/mon.sh"

# ==============================================================================
# CONFIGURATION
# ==============================================================================
SILENT_CPU_GOVERNOR="powersave"
MAX_CPU_GOVERNOR="performance"
SILENT_CPU_EPP="power"
MAX_CPU_EPP="performance"
SILENT_CPU_FREQ_PERCENT=85
SILENT_BRIGHTNESS_PERCENT=20
SILENT_GPU_W=20

# Excluded processes (Never throttle, never reduce priority)
EXCLUDE_PROCS=(
    "systemd" "init" "kthreadd" "ksoftirqd" "migration" "rcu"
    "Xorg" "Xwayland" "wayland" "gnome-shell" "kwin" "kwin_x11" "kwin_wayland"
    "mutter" "sway" "hyprland" "pipewire" "pulseaudio" "wireplumber"
    "dbus-daemon" "polkitd" "udevd" "systemd-udevd"
    "bash" "zsh" "sh" "fish" "sudo" "su" "login" "sshd"
    "Antigravity" "language_server" "ZCode"
    "winws" "v2RayTun" "v2ray" "xray" "sing-box" "tun2socks"
    "java" "javaw" "loader" "SyntaxLoader" "SyntaxClient" "Prosto" "Minecraft" "PrismLauncher"
    "idea64" "ghidra" "x64dbg" "x32dbg" "code" "discord" "telegram-desktop" "steam"
)

# Priority network & core processes (Force High Priority)
PROTECTED_PROCS=(
    "Antigravity" "language_server" "ZCode"
    "winws" "v2RayTun" "v2ray" "xray" "sing-box" "tun2socks"
)

# Services to suspend in silent mode
NOISY_SERVICES=(
    "tracker-miner-fs-3"
    "tracker-miner-rss-3"
    "baloo_file"
    "updatedb.timer"
    "mlocate.timer"
    "packagekit.service"
    "cups.service"
    "cups-browsed.service"
    "apt-daily.timer"
    "apt-daily-upgrade.timer"
    "dnf-makecache.timer"
)

# ANSI Colors
CLR_RESET="\033[0m"
CLR_BOLD="\033[1m"
CLR_RED="\033[1;31m"
CLR_GREEN="\033[1;32m"
CLR_YELLOW="\033[1;33m"
CLR_BLUE="\033[1;34m"
CLR_CYAN="\033[1;36m"
CLR_GRAY="\033[0;90m"

# ==============================================================================
# HARDWARE INTERFACES: CPU
# ==============================================================================

get_cpu_boost() {
    # AMD Ryzen / amd_pstate / acpi-cpufreq boost
    if [ -f /sys/devices/system/cpu/cpufreq/boost ]; then
        cat /sys/devices/system/cpu/cpufreq/boost 2>/dev/null
    elif [ -f /sys/devices/system/cpu/cpu0/cpufreq/boost ]; then
        cat /sys/devices/system/cpu/cpu0/cpufreq/boost 2>/dev/null
    # Intel pstate no_turbo (inverted logic: 1 = turbo disabled)
    elif [ -f /sys/devices/system/cpu/intel_pstate/no_turbo ]; then
        local nt
        nt=$(cat /sys/devices/system/cpu/intel_pstate/no_turbo 2>/dev/null)
        [ "$nt" = "0" ] && echo "1" || echo "0"
    else
        echo "unknown"
    fi
}

set_cpu_boost() {
    local enable="$1" # 0 or 1
    # AMD sysfs boost
    if [ -f /sys/devices/system/cpu/cpufreq/boost ]; then
        echo "$enable" > /sys/devices/system/cpu/cpufreq/boost 2>/dev/null
    fi
    for f in /sys/devices/system/cpu/cpu*/cpufreq/boost; do
        [ -f "$f" ] && echo "$enable" > "$f" 2>/dev/null
    done
    # Intel sysfs no_turbo
    if [ -f /sys/devices/system/cpu/intel_pstate/no_turbo ]; then
        local nt
        [ "$enable" = "1" ] && nt="0" || nt="1"
        echo "$nt" > /sys/devices/system/cpu/intel_pstate/no_turbo 2>/dev/null
    fi
}

get_cpu_governor() {
    if [ -f /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor ]; then
        cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null
    else
        echo "unknown"
    fi
}

set_cpu_governor() {
    local gov="$1"
    for f in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do
        [ -f "$f" ] && echo "$gov" > "$f" 2>/dev/null
    done
}

get_cpu_epp() {
    if [ -f /sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference ]; then
        cat /sys/devices/system/cpu/cpu0/cpufreq/energy_performance_preference 2>/dev/null
    else
        echo "unknown"
    fi
}

set_cpu_epp() {
    local epp="$1"
    for f in /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference; do
        [ -f "$f" ] && echo "$epp" > "$f" 2>/dev/null
    done
}

get_cpu_max_freq() {
    if [ -f /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq ]; then
        cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_max_freq 2>/dev/null
    else
        echo "0"
    fi
}

get_cpuinfo_max_freq() {
    if [ -f /sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq ]; then
        cat /sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq 2>/dev/null
    else
        echo "0"
    fi
}

set_cpu_max_freq() {
    local target_freq="$1"
    if [ -n "$target_freq" ] && [ "$target_freq" -gt 0 ] 2>/dev/null; then
        for f in /sys/devices/system/cpu/cpu*/cpufreq/scaling_max_freq; do
            [ -f "$f" ] && echo "$target_freq" > "$f" 2>/dev/null
        done
    fi
}

get_cpu_temp() {
    # Look for Ryzen k10temp, coretemp, or generic ACPI thermal zone
    local temp_raw=""
    for t in /sys/class/hwmon/hwmon*/temp*_input; do
        if [ -f "$t" ]; then
            local label_file="${t%_input}_label"
            local name_file="${t%/*}/name"
            local name=""
            [ -f "$name_file" ] && name=$(cat "$name_file" 2>/dev/null)
            # Tctl / Tdie / Core 0 / Package
            if [[ "$name" =~ k10temp|coretemp|zenpower|cpu ]]; then
                temp_raw=$(cat "$t" 2>/dev/null)
                if [ -n "$temp_raw" ] && [ "$temp_raw" -gt 0 ] 2>/dev/null; then
                    echo "$(( temp_raw / 1000 ))"
                    return
                fi
            fi
        fi
    done
    for z in /sys/class/thermal/thermal_zone*/temp; do
        if [ -f "$z" ]; then
            temp_raw=$(cat "$z" 2>/dev/null)
            if [ -n "$temp_raw" ] && [ "$temp_raw" -gt 0 ] 2>/dev/null; then
                echo "$(( temp_raw / 1000 ))"
                return
            fi
        fi
    done
    echo "?"
}

# ==============================================================================
# HARDWARE INTERFACES: GPU (NVIDIA & PRIME)
# ==============================================================================

has_nvidia() {
    command -v nvidia-smi >/dev/null 2>&1
}

get_gpu_temp() {
    if has_nvidia; then
        local t
        t=$(nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits 2>/dev/null | tr -d '\r')
        if [[ "$t" =~ ^[0-9]+ ]]; then
            echo "${BASH_REMATCH[0]}"
            return
        fi
    fi
    echo "?"
}

get_gpu_power_limit() {
    if has_nvidia; then
        local p
        p=$(nvidia-smi --query-gpu=power.limit --format=csv,noheader,nounits 2>/dev/null | tr -d '\r')
        if [[ "$p" =~ ^[0-9]+ ]]; then
            echo "${BASH_REMATCH[0]}"
            return
        fi
        p=$(nvidia-smi --query-gpu=power.default_limit --format=csv,noheader,nounits 2>/dev/null | tr -d '\r')
        if [[ "$p" =~ ^[0-9]+ ]]; then
            echo "${BASH_REMATCH[0]}"
            return
        fi
    fi
    echo "0"
}

get_gpu_max_power_limit() {
    if has_nvidia; then
        local p
        p=$(nvidia-smi --query-gpu=power.max_limit --format=csv,noheader,nounits 2>/dev/null | tr -d '\r')
        if [[ "$p" =~ ^[0-9]+ ]]; then
            echo "${BASH_REMATCH[0]}"
            return
        fi
    fi
    get_gpu_power_limit
}

get_gpu_min_power_limit() {
    if has_nvidia; then
        local p
        p=$(nvidia-smi --query-gpu=power.min_limit --format=csv,noheader,nounits 2>/dev/null | tr -d '\r')
        if [[ "$p" =~ ^[0-9]+ ]]; then
            echo "${BASH_REMATCH[0]}"
            return
        fi
    fi
    echo "$SILENT_GPU_W"
}

set_gpu_silent() {
    if has_nvidia; then
        echo -e "  [*] GPU -> NVIDIA Power Limit & Clock Lock..."
        nvidia-smi -pm 1 >/dev/null 2>&1
        local min_p
        min_p=$(get_gpu_min_power_limit)
        if [ "$min_p" -gt 0 ] 2>/dev/null; then
            nvidia-smi -pl "$min_p" >/dev/null 2>&1
        fi
        nvidia-smi -lgc 0,210 >/dev/null 2>&1
        echo -e "  ${CLR_GREEN}[+] GPU: NVIDIA locked to minimum power (${min_p}W @ 210MHz)${CLR_RESET}"
    fi
}

set_gpu_max() {
    if has_nvidia; then
        echo -e "  [*] GPU -> Discrete NVIDIA MAX..."
        local max_p
        max_p=$(get_gpu_max_power_limit)
        if [ "$max_p" -gt 0 ] 2>/dev/null; then
            nvidia-smi -pl "$max_p" >/dev/null 2>&1
        fi
        nvidia-smi -rgc >/dev/null 2>&1
        echo -e "  ${CLR_GREEN}[+] GPU: discrete NVIDIA max (${max_p}W), unlocked clocks${CLR_RESET}"
    fi
}

# ==============================================================================
# HARDWARE INTERFACES: DISPLAY (BACKLIGHT & REFRESH)
# ==============================================================================

get_backlight_device() {
    for d in /sys/class/backlight/*; do
        if [ -d "$d" ]; then
            echo "$d"
            return
        fi
    done
    echo ""
}

get_brightness_percent() {
    local dev
    dev=$(get_backlight_device)
    if [ -n "$dev" ] && [ -f "$dev/brightness" ] && [ -f "$dev/max_brightness" ]; then
        local cur max
        cur=$(cat "$dev/brightness" 2>/dev/null)
        max=$(cat "$dev/max_brightness" 2>/dev/null)
        if [ -n "$max" ] && [ "$max" -gt 0 ] 2>/dev/null; then
            echo "$(( (cur * 100) / max ))"
            return
        fi
    fi
    echo "100"
}

set_brightness_percent() {
    local target_pct="$1"
    local dev
    dev=$(get_backlight_device)
    if [ -n "$dev" ] && [ -f "$dev/max_brightness" ]; then
        local max
        max=$(cat "$dev/max_brightness" 2>/dev/null)
        if [ -n "$max" ] && [ "$max" -gt 0 ] 2>/dev/null; then
            local val=$(( (max * target_pct) / 100 ))
            [ "$val" -lt 1 ] && val=1
            echo "$val" > "$dev/brightness" 2>/dev/null
        fi
    fi
}

set_refresh_rate() {
    local rate="$1"
    if command -v xrandr >/dev/null 2>&1 && [ -n "$DISPLAY" ]; then
        local output
        output=$(xrandr --current 2>/dev/null | awk '/ connected/ {print $1; exit}')
        if [ -n "$output" ]; then
            xrandr --output "$output" --rate "$rate" 2>/dev/null || true
        fi
    fi
}

get_refresh_rate() {
    if command -v xrandr >/dev/null 2>&1 && [ -n "$DISPLAY" ]; then
        local hz
        hz=$(xrandr --current 2>/dev/null | awk '/\*/ {print $1; exit}' | tr -d '*+')
        if [ -n "$hz" ]; then
            echo "$hz"
            return
        fi
    fi
    echo "60"
}

# ==============================================================================
# PROCESS THROTTLING & LINUX ECOQOS EQUIVALENT
# ==============================================================================

is_excluded_proc() {
    local comm="$1"
    for ex in "${EXCLUDE_PROCS[@]}"; do
        if [ "$comm" = "$ex" ]; then
            return 0
        fi
    done
    return 1
}

is_protected_proc() {
    local comm="$1"
    for p in "${PROTECTED_PROCS[@]}"; do
        if [ "$comm" = "$p" ]; then
            return 0
        fi
    done
    return 1
}

apply_process_efficiency() {
    local mode="$1" # "silent" or "restore"
    local count=0

    # Iterate over non-kernel processes
    for pid_dir in /proc/[0-9]*; do
        local pid="${pid_dir##*/}"
        [ "$pid" = "$$" ] && continue

        if [ -r "$pid_dir/comm" ]; then
            local comm
            comm=$(cat "$pid_dir/comm" 2>/dev/null)

            # Skip kernel worker threads (no cmdline)
            local cmdline
            cmdline=$(cat "$pid_dir/cmdline" 2>/dev/null)
            [ -z "$cmdline" ] && continue

            if is_protected_proc "$comm"; then
                # Always keep protected workers and proxies high
                renice -n -5 -p "$pid" >/dev/null 2>&1
                command -v ionice >/dev/null 2>&1 && ionice -c 1 -n 2 -p "$pid" >/dev/null 2>&1
                continue
            fi

            if ! is_excluded_proc "$comm"; then
                if [ "$mode" = "silent" ]; then
                    # BelowNormal CPU priority + Idle I/O class
                    renice -n 10 -p "$pid" >/dev/null 2>&1
                    command -v ionice >/dev/null 2>&1 && ionice -c 3 -p "$pid" >/dev/null 2>&1
                    # Set SCHED_IDLE if chrt is supported
                    command -v chrt >/dev/null 2>&1 && chrt -i -p 0 "$pid" >/dev/null 2>&1
                    ((count++))
                else
                    # Restore standard Normal priorities
                    renice -n 0 -p "$pid" >/dev/null 2>&1
                    command -v ionice >/dev/null 2>&1 && ionice -c 2 -n 4 -p "$pid" >/dev/null 2>&1
                    command -v chrt >/dev/null 2>&1 && chrt -o -p 0 "$pid" >/dev/null 2>&1
                    ((count++))
                fi
            fi
        fi
    done
    echo "$count"
}

# ==============================================================================
# SERVICES CONTROL
# ==============================================================================

save_and_stop_services() {
    local stopped=()
    if command -v systemctl >/dev/null 2>&1; then
        for s in "${NOISY_SERVICES[@]}"; do
            if systemctl is-active --quiet "$s" 2>/dev/null; then
                systemctl stop "$s" >/dev/null 2>&1
                stopped+=("$s")
            fi
        done
    fi
    echo "${stopped[*]}"
}

restore_services() {
    local svcs="$1"
    if command -v systemctl >/dev/null 2>&1 && [ -n "$svcs" ]; then
        for s in $svcs; do
            systemctl start "$s" >/dev/null 2>&1
        done
    fi
}

# ==============================================================================
# BACKGROUND MONITOR DAEMON
# ==============================================================================

create_monitor_script() {
    cat <<'EOF' > "$MONITOR_SCRIPT"
#!/usr/bin/env bash
FLAG="/var/lib/SilentLaptop/active.flag"
[ -f "$FLAG" ] || FLAG="/tmp/SilentLaptop/active.flag"

EXCLUDE_PROCS=(
    "systemd" "init" "kthreadd" "Xorg" "Xwayland" "wayland" "gnome-shell" "kwin"
    "bash" "zsh" "sh" "Antigravity" "language_server" "ZCode" "winws" "v2RayTun" "v2ray" "xray" "sing-box" "tun2socks"
    "java" "javaw" "SyntaxClient" "SyntaxLoader" "PrismLauncher" "code" "idea64" "ghidra" "steam" "discord" "telegram-desktop"
)

PROTECTED_PROCS=("Antigravity" "language_server" "ZCode" "winws" "v2RayTun" "v2ray" "xray" "sing-box" "tun2socks")

is_ex() {
    for x in "${EXCLUDE_PROCS[@]}"; do [ "$1" = "$x" ] && return 0; done
    return 1
}
is_prot() {
    for p in "${PROTECTED_PROCS[@]}"; do [ "$1" = "$p" ] && return 0; done
    return 1
}

while [ -f "$FLAG" ]; do
    # Maintain boost OFF
    [ -f /sys/devices/system/cpu/cpufreq/boost ] && echo 0 > /sys/devices/system/cpu/cpufreq/boost 2>/dev/null
    for b in /sys/devices/system/cpu/cpu*/cpufreq/boost; do [ -f "$b" ] && echo 0 > "$b" 2>/dev/null; done

    # Throttle new non-excluded processes
    for pid_dir in /proc/[0-9]*; do
        pid="${pid_dir##*/}"
        [ "$pid" = "$$" ] && continue
        if [ -r "$pid_dir/comm" ]; then
            comm=$(cat "$pid_dir/comm" 2>/dev/null)
            cmd=$(cat "$pid_dir/cmdline" 2>/dev/null)
            [ -z "$cmd" ] && continue

            if is_prot "$comm"; then
                renice -n -5 -p "$pid" >/dev/null 2>&1
            elif ! is_ex "$comm"; then
                renice -n 10 -p "$pid" >/dev/null 2>&1
                command -v ionice >/dev/null 2>&1 && ionice -c 3 -p "$pid" >/dev/null 2>&1
            fi
        fi
    done
    sleep 15
done
EOF
    chmod +x "$MONITOR_SCRIPT"
}

start_monitor() {
    stop_monitor
    create_monitor_script
    nohup "$MONITOR_SCRIPT" >/dev/null 2>&1 &
    echo $! > "$MONITOR_PID_FILE"
}

stop_monitor() {
    if [ -f "$MONITOR_PID_FILE" ]; then
        local pid
        pid=$(cat "$MONITOR_PID_FILE" 2>/dev/null)
        if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            kill "$pid" >/dev/null 2>&1
            sleep 0.2
            kill -9 "$pid" >/dev/null 2>&1
        fi
        rm -f "$MONITOR_PID_FILE" 2>/dev/null
    fi
    pkill -f "SilentLaptop/mon.sh" >/dev/null 2>&1 || true
    rm -f "$MONITOR_SCRIPT" 2>/dev/null
}

is_monitor_running() {
    if [ -f "$MONITOR_PID_FILE" ]; then
        local pid
        pid=$(cat "$MONITOR_PID_FILE" 2>/dev/null)
        if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            return 0
        fi
    fi
    return 1
}

is_silent_active() {
    [ -f "$FLAG_FILE" ]
}

# ==============================================================================
# MODE ACTIONS: SILENT, MAX, STATUS, TOGGLE
# ==============================================================================

action_silent() {
    echo ""
    echo -e "  ${CLR_GREEN}========== SILENT MODE ==========${CLR_RESET}"
    echo ""

    echo -e "  [*] Saving state..."
    local cur_gov cur_boost cur_epp cur_max_freq cur_br cur_gpu_p stopped_svcs
    cur_gov=$(get_cpu_governor)
    cur_boost=$(get_cpu_boost)
    cur_epp=$(get_cpu_epp)
    cur_max_freq=$(get_cpu_max_freq)
    cur_br=$(get_brightness_percent)
    cur_gpu_p=$(get_gpu_power_limit)
    stopped_svcs=$(save_and_stop_services)

    # Write state file
    cat <<EOF > "$STATE_FILE"
{
  "governor": "$cur_gov",
  "boost": "$cur_boost",
  "epp": "$cur_epp",
  "max_freq": "$cur_max_freq",
  "brightness": "$cur_br",
  "gpu_power": "$cur_gpu_p",
  "stopped_services": "$stopped_svcs"
}
EOF
    echo -e "  ${CLR_GREEN}[+] State saved${CLR_RESET}"
    echo ""

    echo -e "  [*] CPU -> quiet cap..."
    set_cpu_boost 0
    set_cpu_governor "$SILENT_CPU_GOVERNOR"
    set_cpu_epp "$SILENT_CPU_EPP"

    local info_max target_freq
    info_max=$(get_cpuinfo_max_freq)
    if [ "$info_max" -gt 0 ] 2>/dev/null; then
        target_freq=$(( (info_max * SILENT_CPU_FREQ_PERCENT) / 100 ))
        set_cpu_max_freq "$target_freq"
    fi
    echo -e "  ${CLR_GREEN}[+] CPU: governor ${SILENT_CPU_GOVERNOR}, boost OFF, frequency capped (${SILENT_CPU_FREQ_PERCENT}%)${CLR_RESET}"
    echo ""

    set_gpu_silent
    echo ""

    echo -e "  ${CLR_GREEN}[+] Network: unchanged (stable, no reconnects)${CLR_RESET}"
    echo ""

    echo -e "  [*] Display..."
    set_brightness_percent "$SILENT_BRIGHTNESS_PERCENT"
    set_refresh_rate 60
    echo -e "  ${CLR_GREEN}[+] Brightness: ${SILENT_BRIGHTNESS_PERCENT}%, 60Hz${CLR_RESET}"
    echo ""

    local svc_count=0
    for _ in $stopped_svcs; do ((svc_count++)); done
    echo -e "  ${CLR_GREEN}[+] Background noisy services stopped: ${svc_count}${CLR_RESET}"
    echo ""

    echo -e "  [*] Processes (EcoQoS / SCHED_IDLE / BelowNormal)..."
    local c
    c=$(apply_process_efficiency "silent")
    echo -e "  ${CLR_GREEN}[+] $c processes: Idle priority + I/O Idle${CLR_RESET}"
    echo -e "  ${CLR_GREEN}[+] Core proxies & dev tools: High priority${CLR_RESET}"
    echo ""

    echo -e "  [*] Starting monitor daemon..."
    touch "$FLAG_FILE"
    start_monitor
    echo -e "  ${CLR_GREEN}[+] Monitor daemon ON every 15 sec${CLR_RESET}"
    echo ""

    echo -e "  ${CLR_GREEN}=================================${CLR_RESET}"
    echo -e "  ${CLR_GREEN}      SILENT MODE ACTIVE         ${CLR_RESET}"
    echo -e "  ${CLR_GREEN}      CPU: ${SILENT_CPU_FREQ_PERCENT}% cap, boost OFF     ${CLR_RESET}"
    echo -e "  ${CLR_GREEN}=================================${CLR_RESET}"
    echo ""
}

action_max() {
    echo ""
    echo -e "  ${CLR_CYAN}=========== MAX MODE ============${CLR_RESET}"
    echo ""

    echo -e "  [*] Stopping monitor daemon..."
    rm -f "$FLAG_FILE" 2>/dev/null
    stop_monitor
    echo -e "  ${CLR_GREEN}[+] Monitor daemon stopped${CLR_RESET}"
    echo ""

    local saved_gov="$MAX_CPU_GOVERNOR"
    local saved_boost="1"
    local saved_epp="$MAX_CPU_EPP"
    local saved_br="100"
    local saved_gpu_p=""
    local saved_svcs=""

    if [ -f "$STATE_FILE" ]; then
        saved_gov=$(grep -o '"governor": *"[^"]*"' "$STATE_FILE" | cut -d'"' -f4)
        saved_boost=$(grep -o '"boost": *"[^"]*"' "$STATE_FILE" | cut -d'"' -f4)
        saved_epp=$(grep -o '"epp": *"[^"]*"' "$STATE_FILE" | cut -d'"' -f4)
        saved_br=$(grep -o '"brightness": *"[^"]*"' "$STATE_FILE" | cut -d'"' -f4)
        saved_gpu_p=$(grep -o '"gpu_power": *"[^"]*"' "$STATE_FILE" | cut -d'"' -f4)
        saved_svcs=$(grep -o '"stopped_services": *"[^"]*"' "$STATE_FILE" | cut -d'"' -f4)
    fi

    echo -e "  [*] Restoring CPU maximum performance..."
    set_cpu_boost 1
    set_cpu_governor "${saved_gov:-$MAX_CPU_GOVERNOR}"
    set_cpu_epp "${saved_epp:-$MAX_CPU_EPP}"

    local info_max
    info_max=$(get_cpuinfo_max_freq)
    if [ "$info_max" -gt 0 ] 2>/dev/null; then
        set_cpu_max_freq "$info_max"
    fi
    echo -e "  ${CLR_GREEN}[+] CPU: governor ${saved_gov:-$MAX_CPU_GOVERNOR}, boost ON, unlimited frequency${CLR_RESET}"
    echo ""

    set_gpu_max
    echo ""

    echo -e "  ${CLR_GREEN}[+] Network: unchanged (stable, no reconnects)${CLR_RESET}"
    echo ""

    echo -e "  [*] Display..."
    set_brightness_percent "${saved_br:-100}"
    echo -e "  ${CLR_GREEN}[+] Brightness: ${saved_br:-100}%${CLR_RESET}"
    echo ""

    echo -e "  [*] Services..."
    restore_services "$saved_svcs"
    echo -e "  ${CLR_GREEN}[+] Services: restored${CLR_RESET}"
    echo ""

    echo -e "  [*] Restoring process priorities..."
    local c
    c=$(apply_process_efficiency "restore")
    echo -e "  ${CLR_GREEN}[+] $c processes restored to Normal priority${CLR_RESET}"
    echo ""

    rm -f "$STATE_FILE" "$FLAG_FILE" 2>/dev/null
    echo -e "  ${CLR_GREEN}[+] State files cleared${CLR_RESET}"
    echo ""

    echo -e "  ${CLR_CYAN}=================================${CLR_RESET}"
    echo -e "  ${CLR_CYAN}         MAX MODE ACTIVE         ${CLR_RESET}"
    echo -e "  ${CLR_CYAN}    CPU: boost ON, unlimited     ${CLR_RESET}"
    echo -e "  ${CLR_CYAN}    GPU: discrete NVIDIA max     ${CLR_RESET}"
    echo -e "  ${CLR_CYAN}    NET: unchanged (stable)      ${CLR_RESET}"
    echo -e "  ${CLR_CYAN}    Priority: Normal             ${CLR_RESET}"
    echo -e "  ${CLR_CYAN}=================================${CLR_RESET}"
    echo ""
}

action_status() {
    echo ""
    echo -e "  ${CLR_YELLOW}============ STATUS =============${CLR_RESET}"
    echo ""

    if is_silent_active; then
        echo -e "  Mode:         ${CLR_GREEN}SILENT${CLR_RESET}"
    else
        echo -e "  Mode:         ${CLR_CYAN}NORMAL / MAX${CLR_RESET}"
    fi

    local gov boost epp cur_freq cpu_temp gpu_temp gpu_pl br hz mon_pid
    gov=$(get_cpu_governor)
    boost=$(get_cpu_boost)
    epp=$(get_cpu_epp)
    cur_freq=$(awk '/cpu MHz/ {print int($4); exit}' /proc/cpuinfo 2>/dev/null || echo "?")
    cpu_temp=$(get_cpu_temp)
    gpu_temp=$(get_gpu_temp)
    gpu_pl=$(get_gpu_power_limit)
    br=$(get_brightness_percent)
    hz=$(get_refresh_rate)

    echo -e "  Governor:     ${gov} (Boost: ${boost}, EPP: ${epp})"
    echo -e "  CPU freq:     ${cur_freq} MHz"
    [ "$cpu_temp" != "?" ] && echo -e "  CPU Temp:     ${cpu_temp} °C"
    [ "$gpu_temp" != "?" ] && echo -e "  GPU Temp:     ${gpu_temp} °C"
    [ "$gpu_pl" != "0" ] && echo -e "  GPU limit:    ${gpu_pl}W"
    echo -e "  Brightness:   ${br}%"
    echo -e "  Refresh:      ${hz} Hz"

    if is_monitor_running; then
        mon_pid=$(cat "$MONITOR_PID_FILE" 2>/dev/null)
        echo -e "  Monitor:      ${CLR_GREEN}ON [PID ${mon_pid}]${CLR_RESET}"
    else
        echo -e "  Monitor:      ${CLR_GRAY}OFF${CLR_RESET}"
    fi

    echo ""
    echo -e "  ${CLR_YELLOW}=================================${CLR_RESET}"
    echo ""
}

action_toggle() {
    if is_silent_active; then
        action_max
    else
        action_silent
    fi
}

show_menu() {
    while true; do
        clear
        local cur_state="MAX / NORMAL"
        if is_silent_active; then
            cur_state="SILENT (ACTIVE)"
        fi

        echo ""
        echo -e "  ${CLR_BOLD}============================================${CLR_RESET}"
        echo -e "  ${CLR_BOLD}          SilentLaptop v5.1 (Linux)         ${CLR_RESET}"
        echo -e "  ${CLR_BOLD}============================================${CLR_RESET}"
        if is_silent_active; then
            echo -e "   Current Status: [ ${CLR_GREEN}${cur_state}${CLR_RESET} ]"
        else
            echo -e "   Current Status: [ ${CLR_CYAN}${cur_state}${CLR_RESET} ]"
        fi
        echo -e "  --------------------------------------------"
        echo ""
        echo "   [1] SILENT - Maximum quiet (CPU/GPU cap, boost OFF)"
        echo "   [2] MAX    - Maximum performance (discrete GPU, boost ON)"
        echo "   [3] STATUS - Detailed diagnostic report"
        echo "   [4] TOGGLE - Switch between Silent and Max"
        echo "   [0] EXIT"
        echo ""
        echo -e "  ${CLR_BOLD}============================================${CLR_RESET}"
        echo ""
        read -r -p "  Choice [0-4]: " choice

        case "$choice" in
            1) action_silent; read -r -p "Press Enter to continue..." ;;
            2) action_max; read -r -p "Press Enter to continue..." ;;
            3) action_status; read -r -p "Press Enter to continue..." ;;
            4) action_toggle; read -r -p "Press Enter to continue..." ;;
            0) exit 0 ;;
            *) ;;
        esac
    done
}

# ==============================================================================
# CLI DISPATCH
# ==============================================================================
case "$1" in
    1|silent|s) action_silent ;;
    2|max|m)      action_max ;;
    3|status)     action_status ;;
    4|toggle|t)   action_toggle ;;
    0)            exit 0 ;;
    -h|--help|help)
        echo "Usage: $0 [1|silent] [2|max] [3|status] [4|toggle]"
        exit 0
        ;;
    "") show_menu ;;
    *)
        echo "Unknown option: $1"
        echo "Usage: $0 [1|silent] [2|max] [3|status] [4|toggle]"
        exit 1
        ;;
esac
