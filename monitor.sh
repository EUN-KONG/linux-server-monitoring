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
