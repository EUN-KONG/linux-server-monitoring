# linux-server-monitoring
리눅스 서버 보안 설정, 시스템 리소스 모니터링 및 Bash 기반 로그 관리 자동화 프로젝트

## 1단계 · SSH 설정

Ubuntu 22.04 실습 서버의 콘솔에서 저장소 폴더를 열고 실행합니다. `sshd -t`는 설정 문법을 검사하고, `sshd -T`는 실제로 적용될 설정을 보여 줍니다.

```bash
sudo apt install openssh-server
sudo install -m 644 config/00-agent-ssh.conf /etc/ssh/sshd_config.d/00-agent-ssh.conf
sudo sshd -t
sudo sshd -T -C user=root,host=localhost,addr=127.0.0.1 | awk '$1 == "port" || $1 == "permitrootlogin"'
```

`sshd -t`가 성공하면 출력이 없습니다. 마지막 명령의 결과에 `port 20022`와 `permitrootlogin no`가 나와야 합니다. `port 22`도 나오면 기존 SSH 설정에 명시된 `Port 22`를 찾아 제거하고 다시 확인합니다.

설정 확인 후 서비스를 다시 불러오고 실제로 접속을 기다리는 포트를 확인합니다.

```bash
sudo systemctl reload ssh.service
sudo ss -ltnp | awk '/sshd/'
```

`sshd` 항목에 `:20022`가 표시되어야 합니다. 다른 터미널에서 `ssh -p 20022 일반계정@서버주소`로 접속을 확인합니다.

## 2단계 · UFW 방화벽

1단계에서 SSH 포트가 `20022`인지 확인한 뒤, 기존 UFW 규칙이 없는 Ubuntu 실습 서버의 콘솔에서 실행합니다.

```bash
sudo apt install ufw
sudo bash scripts/setup-firewall.sh
sudo ufw status verbose
```

`Status: active`는 방화벽이 켜졌다는 뜻이고, `deny (incoming)`은 들어오는 연결을 기본적으로 차단한다는 뜻입니다. `ALLOW IN` 목록에는 `20022/tcp`(SSH)와 `15034/tcp`(앱)만 표시되어야 합니다. IPv6가 켜져 있으면 같은 포트가 `(v6)`로 한 번 더 나옵니다.

## 3단계 · 계정, 그룹, 폴더 권한

Ubuntu 실습 서버에서 아래 명령을 실행합니다. 앱 폴더 경로는 `/home/agent-admin/agent-app`입니다.

```bash
sudo apt install acl
sudo bash scripts/setup-permissions.sh
for account in agent-admin agent-dev agent-test; do id "$account"; done
sudo ls -ld /home/agent-admin/agent-app{,/upload_files,/api_keys} /var/log/agent-app
sudo getfacl -p /home/agent-admin/agent-app/{upload_files,api_keys} /var/log/agent-app
```

세 계정 모두 `agent-common`에 속하고 `upload_files`를 읽고 쓸 수 있습니다. `api_keys`와 `/var/log/agent-app`은 `agent-core`에 속한 `agent-admin`과 `agent-dev`가 읽고 쓸 수 있습니다. 기본 ACL은 새 파일과 하위 폴더에도 그룹 권한을 물려주기 위한 설정입니다.
