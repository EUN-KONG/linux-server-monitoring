#!/usr/bin/env bash

# agent-admin이 실행한 제공 앱을 찾고, 없으면 상태 코드 1로 끝냅니다.
if ! pid=$(pgrep -n -u agent-admin -f '^/home/agent-admin/agent-app/agent-app-linux-(x86|arm64)( |$)'); then
    echo '[ERROR] 앱 프로세스를 찾을 수 없습니다.' >&2
    exit 1
fi
printf '[OK] 앱 프로세스 실행 중 (PID: %s)\n' "$pid"

# TCP 15034에서 접속을 기다리는 소켓이 있어야 합니다.
if ! listener=$(ss -H -ltn 'sport = :15034') || [[ -z "$listener" ]]; then
    echo '[ERROR] TCP 15034 LISTEN 상태를 확인할 수 없습니다.' >&2
    exit 1
fi
echo '[OK] TCP 15034 LISTEN'

# 방화벽은 꺼져 있거나 확인에 실패해도 경고만 표시합니다.
if ! firewall=$(LC_ALL=C sudo -n /usr/sbin/ufw status 2>/dev/null); then
    echo '[WARNING] UFW 상태를 확인할 수 없습니다.'
elif [[ ${firewall%%$'\n'*} == 'Status: active' ]]; then
    echo '[OK] UFW 활성'
else
    echo '[WARNING] UFW가 비활성 상태입니다.'
fi

# CPU 누적 시간은 두 번 읽고, 그 사이 실제로 사용한 비율을 계산합니다.
cpu_times() {
    LC_ALL=C awk '/^cpu / { printf "%.0f %.0f\n", $2+$3+$4+$5+$6+$7+$8+$9, $5+$6; exit }' /proc/stat
}
read -r total_before idle_before < <(cpu_times) || exit 1
sleep 1
read -r total_after idle_after < <(cpu_times) || exit 1
total_delta=$((total_after - total_before))
idle_delta=$((idle_after - idle_before))
cpu=$(LC_ALL=C awk -v total="$total_delta" -v idle="$idle_delta" '
    BEGIN { if (total <= 0) exit 1; printf "%.1f", 100 * (total - idle) / total }
') || exit 1

# 바로 쓸 수 있는 메모리를 전체에서 빼고, 디스크는 루트(/)만 확인합니다.
mem=$(LC_ALL=C awk '
    /^MemTotal:/ { total = $2 }
    /^MemAvailable:/ { available = $2; found = 1 }
    END { if (!total || !found) exit 1; printf "%.1f", 100 * (total - available) / total }
' /proc/meminfo) || exit 1
disk=$(LC_ALL=C df -P / | awk 'NR == 2 { sub(/%$/, "", $5); print $5 }')
[[ $disk =~ ^[0-9]+$ ]] || exit 1
printf 'CPU: %s%%\nMEM: %s%%\nDISK_USED: %s%%\n' "$cpu" "$mem" "$disk"

# 기준보다 높으면 경고를 보여주고 로그 기록을 계속합니다.
LC_ALL=C awk -v cpu="$cpu" -v mem="$mem" -v disk="$disk" '
    BEGIN {
        if (cpu > 20) printf "[WARNING] CPU: %s%% > 20%%\n", cpu
        if (mem > 10) printf "[WARNING] MEM: %s%% > 10%%\n", mem
        if (disk > 80) printf "[WARNING] DISK_USED: %s%% > 80%%\n", disk
    }
'

# 새 줄을 더했을 때의 파일 크기를 계산할 수 있게 먼저 줄을 만듭니다.
log_file=/var/log/agent-app/monitor.log
printf -v log_line '[%(%Y-%m-%d %H:%M:%S)T] PID:%s CPU:%s%% MEM:%s%% DISK_USED:%s%%' \
    -1 "$pid" "$cpu" "$mem" "$disk"

(
    # 수동 실행과 자동 실행이 겹쳐도 한 번에 하나만 로그를 바꿉니다.
    flock -x 9 || exit 1
    if [[ -f "$log_file" ]]; then
        log_size=$(stat -c %s -- "$log_file") || exit 1
        if (( log_size + ${#log_line} + 1 > 10000000 )); then
            # 오래된 쪽부터 번호를 하나씩 올리고, .9는 새 기록으로 교체합니다.
            for (( index = 8; index >= 1; index-- )); do
                if [[ -f "$log_file.$index" ]]; then
                    mv -fT -- "$log_file.$index" "$log_file.$((index + 1))" || exit 1
                fi
            done
            mv -fT -- "$log_file" "$log_file.1" || exit 1
        fi
    fi
    printf '%s\n' "$log_line" >> "$log_file"
) 9< "${log_file%/*}" || exit 1
printf '[OK] 로그 기록 완료 (%s)\n' "$log_file"
