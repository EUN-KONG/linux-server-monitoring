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

## 4단계 · 제공 앱 실행

제공 ZIP을 풀고 Ubuntu 실습 서버에 맞는 앱을 설치합니다. 아래는 `x86_64` 환경의 예시입니다.

```bash
sudo install -m 0750 -o root -g agent-core ./agent-app-linux-x86 /home/agent-admin/agent-app/agent-app-linux-x86
sudo -u agent-admin bash scripts/run-agent-app.sh /home/agent-admin/agent-app/agent-app-linux-x86
```

처음 실행할 때 키 입력이 나오면 과제 원문에 지정된 한 줄을 입력합니다. 입력 문자는 화면에 보이지 않으며, 키는 실습 서버의 `api_keys/t_secret.key`에 저장됩니다.

제공된 x86 실행 파일은 `AGENT_KEY_PATH`에 `api_keys` 폴더 경로를 받고 그 안에서 `secret.key`를 찾습니다. 실행 스크립트가 `secret.key`를 과제에서 요구한 `t_secret.key`에 연결합니다.

부팅 검사 5단계가 모두 `[OK]`이고 마지막에 `Agent READY`가 표시되는지 확인합니다. 앱을 켜 둔 상태에서 다른 Ubuntu 터미널을 열고 아래 명령을 실행합니다. `0.0.0.0:15034`에 `LISTEN`이 표시되어야 합니다. 앱을 종료하려면 앱을 실행한 터미널에서 Ctrl+C를 누릅니다.

```bash
sudo ss -ltnp 'sport = :15034'
```

## 5단계 · 앱과 방화벽 상태 점검

Ubuntu 실습 서버에서 스크립트를 설치합니다. 상태 조회용 설정은 `agent-admin`에게 `ufw status` 실행 권한만 부여합니다.

```bash
sudo install -d -m 0750 -o root -g agent-core /home/agent-admin/agent-app/bin
sudo install -m 0750 -o agent-dev -g agent-core monitor.sh /home/agent-admin/agent-app/bin/monitor.sh
sudo visudo -cf config/agent-monitor-ufw && sudo install -m 0440 -o root -g root config/agent-monitor-ufw /etc/sudoers.d/agent-monitor-ufw
sudo -u agent-admin /home/agent-admin/agent-app/bin/monitor.sh
```

앱이 실행 중이고 TCP `15034`가 `LISTEN` 상태이며 UFW가 활성화되어 있으면 `[OK]`가 세 줄 표시됩니다. 앱이나 포트 점검에 실패하면 종료 코드 `1`을 반환합니다. 방화벽 문제는 `[WARNING]`으로 표시합니다.

## 6단계 · 자원 사용률과 로그

5단계 설치 명령 중 `monitor.sh` 설치 명령을 다시 실행해 실습 서버의 스크립트를 갱신합니다. 앱이 켜진 상태에서 점검을 실행하고 최근 로그를 확인합니다.

```bash
sudo -u agent-admin /home/agent-admin/agent-app/bin/monitor.sh
sudo -u agent-admin tail -n 2 /var/log/agent-app/monitor.log
```

CPU는 1초 동안의 사용률을, 메모리는 전체에서 사용 가능한 메모리를 뺀 비율을, 디스크는 루트 파티션(`/`)의 사용률을 표시합니다. CPU 20%, 메모리 10%, 디스크 80%를 초과하면 경고가 나오며, 실행할 때마다 로그 끝에 한 줄이 추가됩니다.

## 7단계 · 로그 용량 관리

5단계의 `monitor.sh` 설치 명령을 다시 실행해 갱신합니다. 다음 기록을 추가하면 `monitor.log`가 10MB(10,000,000바이트)를 넘는 경우, 기존 파일은 `monitor.log.1`로 옮기고 새 파일에 기록합니다. 현재 파일과 이전 파일 `.1`부터 `.9`까지 최대 10개를 유지합니다.

```bash
sudo -u agent-admin /home/agent-admin/agent-app/bin/monitor.sh
sudo ls -lh /var/log/agent-app/monitor.log*
```

아직 10MB에 가까워진 적이 없다면 `monitor.log` 한 개만 표시됩니다.

## 8단계 · cron으로 매분 실행

Ubuntu 실습 서버에서 cron 서비스를 시작합니다. 아래 등록 명령은 `agent-admin`에게 기존 crontab이 없을 때 사용합니다. 기존 일정이 있다면 `sudo crontab -u agent-admin -e`로 열고 `config/agent-admin.crontab`의 내용을 추가합니다.

```bash
sudo systemctl enable --now cron
sudo crontab -u agent-admin config/agent-admin.crontab
sudo crontab -u agent-admin -l
sudo -u agent-admin tail -n 2 /var/log/agent-app/monitor.log
```

앱을 켜 둔 상태에서 수동 점검 없이 1~2분 뒤 마지막 명령을 다시 실행합니다. 새 시각의 로그가 추가되면 자동 실행을 확인한 것입니다.
