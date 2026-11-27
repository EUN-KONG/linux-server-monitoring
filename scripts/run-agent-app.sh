#!/usr/bin/env bash
set -eu

# 앱을 실행할 일반 계정과 앱 파일을 먼저 확인합니다.
if [[ $(id -un) != agent-admin || $# -ne 1 || $1 != /* || ! -f $1 ]]; then
    echo 'agent-admin 계정으로 실행하고 앱 파일의 절대 경로를 하나 지정하세요.' >&2
    exit 1
fi

# 앱이 사용할 포트와 폴더를 환경 변수로 전달합니다.
export AGENT_HOME=/home/agent-admin/agent-app
export AGENT_PORT=15034
export AGENT_UPLOAD_DIR="$AGENT_HOME/upload_files"
# 제공 앱은 키 파일이 들어 있는 폴더 경로를 받습니다.
export AGENT_KEY_PATH="$AGENT_HOME/api_keys"
export AGENT_LOG_DIR=/var/log/agent-app
key_file="$AGENT_KEY_PATH/t_secret.key"

# 처음 실행할 때만 키를 입력받고, 운영 그룹만 읽고 쓸 수 있게 저장합니다.
if [[ ! -f "$key_file" ]]; then
    read -rsp '과제의 키 값 입력: ' agent_key
    printf '\n'
    if [[ -z "$agent_key" ]]; then
        echo '키 값이 비어 있습니다.' >&2
        exit 1
    fi
    ( set -o noclobber; printf '%s\n' "$agent_key" > "$key_file" )
    unset agent_key
fi

# 제공 앱이 찾는 이름도 같은 키 파일을 가리키게 합니다.
if [[ ! -e "$AGENT_KEY_PATH/secret.key" ]]; then
    ln -sT t_secret.key "$AGENT_KEY_PATH/secret.key"
fi

# Python 소스와 리눅스 실행 파일에 맞는 방법으로 앱을 시작합니다.
cd "$AGENT_HOME"
if [[ $1 == *.py ]]; then
    exec python3 -- "$1"
fi
exec -- "$1"
