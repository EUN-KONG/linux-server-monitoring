#!/usr/bin/env bash
set -e

# 공용 그룹과 운영 그룹을 만들고 각 계정에 필요한 그룹을 추가합니다.
groupadd -f agent-common
groupadd -f agent-core
for account in agent-admin agent-dev agent-test; do
    if ! id "$account" >/dev/null 2>&1; then
        useradd -m -U -s /bin/bash "$account"
    fi
    usermod -aG agent-common "$account"
done
usermod -aG agent-core agent-admin
usermod -aG agent-core agent-dev

# 공용 그룹은 관리자 홈을 통과할 수 있지만 목록은 볼 수 없습니다.
agent_home=/home/agent-admin/agent-app
setfacl -m g:agent-common:--x /home/agent-admin
install -d -m 0750 -o root -g agent-common "$agent_home"

# 새 파일이 부모 폴더의 그룹과 기본 권한을 물려받도록 설정합니다.
install -d -m 2770 -o root -g agent-common "$agent_home/upload_files"
install -d -m 2770 -o root -g agent-core "$agent_home/api_keys" /var/log/agent-app
setfacl --set u::rwx,g::rwx,o::---,d:u::rwx,d:g::rwx,d:o::--- \
    "$agent_home/upload_files" "$agent_home/api_keys" /var/log/agent-app
