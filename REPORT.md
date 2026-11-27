# 리눅스 서버 모니터링 요구사항 수행 내역서

검증 환경은 OrbStack의 Ubuntu 22.04 실습 서버 `agent-lab`(x86_64)입니다. 검증 날짜는 2026년 11월 27일이며, 기록 시각은 한국 표준시입니다. 아래 명령은 Ubuntu의 저장소 폴더에서 실행합니다.

## 필수 증거 체크리스트

- [x] SSH TCP `20022` 리슨 및 root 원격 로그인 차단 설정
- [x] UFW 활성화 및 인바운드 TCP `20022`, `15034`만 허용
- [x] 계정 3개와 그룹 2개 및 역할별 소속 확인
- [x] 앱 디렉터리 구조, 소유권, 기본 ACL과 계정별 접근 확인
- [x] 제공 앱을 일반 계정으로 실행, 부팅 검사 5단계 `[OK]`, `Agent READY`, `0.0.0.0:15034` 리슨 확인
- [x] `monitor.sh`의 경로·소유권·권한, 앱·포트·방화벽과 자원 점검 및 경고 확인
- [x] `monitor.log`의 지정 형식과 누적 기록, 10MB·10개 제한 확인
- [x] `agent-admin` crontab 매분 실행과 새 로그 자동 추가 확인

## SSH와 방화벽

```bash
sudo apt install openssh-server ufw
sudo install -m 644 config/00-agent-ssh.conf /etc/ssh/sshd_config.d/00-agent-ssh.conf
sudo sshd -t
sudo systemctl reload ssh.service
sudo sshd -T -C user=root,host=localhost,addr=127.0.0.1 | awk '$1 == "port" || $1 == "permitrootlogin"'
sudo ss -ltnp | awk '/sshd/'
sudo bash scripts/setup-firewall.sh
sudo ufw status verbose
```

확인 출력에서 필요한 항목을 발췌했습니다.

```text
port 20022
permitrootlogin no
LISTEN ... 0.0.0.0:20022 ... users:(("sshd",...))
LISTEN ... [::]:20022 ... users:(("sshd",...))
Status: active
Default: deny (incoming), allow (outgoing), deny (routed)
20022/tcp       ALLOW IN    Anywhere
15034/tcp       ALLOW IN    Anywhere
20022/tcp (v6)  ALLOW IN    Anywhere (v6)
15034/tcp (v6)  ALLOW IN    Anywhere (v6)
```

## 계정과 폴더 권한

```bash
sudo apt install acl
sudo bash scripts/setup-permissions.sh
for account in agent-admin agent-dev agent-test; do id "$account"; done
getent group agent-common agent-core
sudo ls -ld /home/agent-admin/agent-app{,/upload_files,/api_keys} /var/log/agent-app
sudo getfacl -p /home/agent-admin/agent-app/{upload_files,api_keys} /var/log/agent-app
```

| 계정 | 역할 | 공유 그룹 | 운영 그룹 |
|---|---|---|---|
| `agent-admin` | 운영 관리와 cron 실행 | `agent-common` | `agent-core` |
| `agent-dev` | 개발과 모니터링 스크립트 관리 | `agent-common` | `agent-core` |
| `agent-test` | 테스트 | `agent-common` | |

| 경로 | 소유자와 그룹 | 권한 |
|---|---|---|
| `/home/agent-admin/agent-app` | `root:agent-common` | `750` |
| `$AGENT_HOME/upload_files` | `root:agent-common` | `2770` 및 기본 ACL |
| `$AGENT_HOME/api_keys` | `root:agent-core` | `2770` 및 기본 ACL |
| `/var/log/agent-app` | `root:agent-core` | `2770` 및 기본 ACL |

세 하위 작업 폴더의 ACL 출력은 공통으로 아래와 같습니다. 새 파일에 그룹이 이어지는 것을 확인했고, 허용 계정이 실제로 파일을 읽고 수정했습니다. `agent-test`는 `api_keys`와 로그 폴더를 읽거나 쓰거나 통과할 수 없었습니다.

```text
user::rwx
group::rwx
other::---
default:user::rwx
default:group::rwx
default:other::---
```

## 제공 앱 실행

```bash
sudo install -m 0750 -o root -g agent-core ./agent-app-linux-x86 /home/agent-admin/agent-app/agent-app-linux-x86
sudo -u agent-admin bash scripts/run-agent-app.sh /home/agent-admin/agent-app/agent-app-linux-x86
sudo ss -ltnp 'sport = :15034'
```

마지막 명령은 앱이 실행 중인 동안 다른 터미널에서 실행합니다.

| 환경 변수 | 제공 앱에 전달한 값 |
|---|---|
| `AGENT_HOME` | `/home/agent-admin/agent-app` |
| `AGENT_PORT` | `15034` |
| `AGENT_UPLOAD_DIR` | `$AGENT_HOME/upload_files` |
| `AGENT_KEY_PATH` | `$AGENT_HOME/api_keys` |
| `AGENT_LOG_DIR` | `/var/log/agent-app` |

과제 원문에는 `AGENT_KEY_PATH` 값으로 키 파일 경로가 지정되어 있습니다. 실제로 제공된 x86 앱은 파일 경로를 전달하면 부팅 검사에서 거부했고, `api_keys` 폴더 안의 `secret.key`를 요구했습니다. 따라서 앱에는 폴더 경로를 전달하고 `secret.key`가 과제에서 지정한 `t_secret.key`를 가리키게 했습니다. 키 파일은 지정된 한 줄을 입력받아 `agent-admin:agent-core`, 권한 `660`으로 실습 서버에 저장했습니다.

```text
[1/5] Checking User Account               [OK]
   ... Running as service user 'agent-admin' (uid=1000)
[2/5] Verifying Environment Variables     [OK]
[3/5] Checking Required Files             [OK]
[4/5] Checking Port Availability          [OK]
[5/5] Verifying Log Permission            [OK]
Agent READY
LISTEN 0 1 0.0.0.0:15034 0.0.0.0:* users:(("agent-app-linux",pid=1949,fd=4))
```

## 모니터링과 로그

제출 소스는 저장소의 [monitor.sh](monitor.sh)입니다. `agent-admin`이 비밀번호 없이 `ufw status`를 조회할 수 있도록 해당 명령에 한해 sudo 권한을 설정했습니다.

```bash
sudo install -d -m 0750 -o root -g agent-core /home/agent-admin/agent-app/bin
sudo install -m 0750 -o agent-dev -g agent-core monitor.sh /home/agent-admin/agent-app/bin/monitor.sh
sudo visudo -cf config/agent-monitor-ufw
sudo install -m 0440 -o root -g root config/agent-monitor-ufw /etc/sudoers.d/agent-monitor-ufw
sudo stat -c '%a %U %G %n' /home/agent-admin/agent-app/bin/monitor.sh
sudo -u agent-admin /home/agent-admin/agent-app/bin/monitor.sh
sudo -u agent-admin tail -n 3 /var/log/agent-app/monitor.log
```

```text
750 agent-dev agent-core /home/agent-admin/agent-app/bin/monitor.sh
[OK] 앱 프로세스 실행 중 (PID: 1949)
[OK] TCP 15034 LISTEN
[OK] UFW 활성
CPU: 3.4%
MEM: 5.5%
DISK_USED: 1%
[OK] 로그 기록 완료 (/var/log/agent-app/monitor.log)
[2026-11-27 12:18:02] PID:1949 CPU:1.7% MEM:5.5% DISK_USED:1%
[2026-11-27 12:19:02] PID:1949 CPU:2.3% MEM:5.5% DISK_USED:1%
[2026-11-27 12:19:18] PID:1949 CPU:3.4% MEM:5.5% DISK_USED:1%
```

앱 프로세스가 없는 환경과 리슨 소켓이 없는 환경에서 각각 종료 코드 `1`을 확인했습니다. 모의 UFW 비활성 응답에서는 경고가 출력되고 점검이 계속됐습니다. 별도 공간에서 사용률을 주입해 아래 경고를 모두 확인했고, 이후 로그도 정상적으로 한 줄 추가됐습니다.

```text
[WARNING] CPU: 21.0% > 20%
[WARNING] MEM: 11.0% > 10%
[WARNING] DISK_USED: 81% > 80%
```

로그는 새 기록을 더하면 10MB(10,000,000바이트)를 넘을 때 회전합니다. 별도 테스트에서 9,999,999바이트짜리 현재 로그와 이전 로그 9개를 준비한 뒤 점검 두 건을 동시에 실행했습니다. 현재 로그에 새 줄 두 개가 남았고, 가장 오래된 이전 로그가 교체되어 현재 로그를 포함해 10개가 유지됐습니다. 각 파일은 10MB 이내였습니다.

## cron 매분 실행

```bash
sudo systemctl enable --now cron
sudo crontab -u agent-admin config/agent-admin.crontab
sudo crontab -u agent-admin -l
sudo journalctl -u cron --no-pager
sudo -u agent-admin tail -n 2 /var/log/agent-app/monitor.log
```

```text
* * * * * /home/agent-admin/agent-app/bin/monitor.sh >/dev/null
Nov 27 12:18:01 agent-lab CRON[2811]: (agent-admin) CMD (/home/agent-admin/agent-app/bin/monitor.sh >/dev/null)
Nov 27 12:19:01 agent-lab CRON[2863]: (agent-admin) CMD (/home/agent-admin/agent-app/bin/monitor.sh >/dev/null)
```

등록 직후 7줄이던 로그가 수동 실행 없이 `12:18:02`에 8줄로 늘었습니다. 다음 분인 `12:19:02`에도 새 기록이 추가됐습니다.
