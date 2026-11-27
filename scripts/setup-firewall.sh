#!/usr/bin/env bash
set -e

# 외부에서 들어오는 연결은 기본적으로 차단합니다.
ufw default deny incoming

# 방화벽을 켜기 전에 SSH와 앱에 필요한 TCP 포트를 허용합니다.
ufw allow 20022/tcp
ufw allow 15034/tcp
ufw --force enable
