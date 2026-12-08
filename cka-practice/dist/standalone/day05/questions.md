# Day 5. Cluster Troubleshooting

- 학습 목표: SSH 기반 노드 및 Control Plane 장애 분석
- 제한 시간: 120분 / 배점 100점
- 원본: [archive/day5.md](../archive/day5.md)

## 진행 방식

각 문제의 장애는 **독립적으로 하나씩** 주입합니다.

```bash
bash day05/setup.sh q1       # Q1 장애 주입
# ... 직접 분석·복구 ...
bash day05/verify.sh q1      # Q1 채점 (만점이면 다음 문제로 넘어갈 수 있음)
bash day05/cleanup.sh        # 못 풀었을 때: 현재 장애를 자동 복구
bash day05/setup.sh status   # 지금 주입된 장애 확인
```

- 한 번에 하나만 주입됩니다. 다음 문제로 가려면 만점을 받거나 `cleanup.sh`로 되돌리세요.
- `ssh node01`로 worker 노드에 접속합니다. 터미널은 `controlplane`입니다.
- **Q3를 풀 때 kubectl이 안 되는 것이 정상입니다.** 백업은 `/etc/kubernetes/manifests` **밖**에 두세요(안에 두면 kubelet이 그 파일도 Static Pod로 띄웁니다).

| 문제의 이름 | 실제 노드 |
| --- | --- |
| worker-01, worker-02, worker-03 | `node01` (Killercoda의 유일한 worker) |
| Control Plane | `controlplane` |

**자주 쓰는 진단 명령**
```bash
systemctl status kubelet / containerd
journalctl -u kubelet -n 50 --no-pager
crictl ps -a ; crictl logs <container-id>
ls /etc/kubernetes/manifests ; cat /var/log/pods/...
```

| 번호 | 대상 | 권장 시간 | 배점 |
| --- | --- | --- | --- |
| 1 | Worker Node | 15분 | 15 |
| 2 | Container Runtime | 15분 | 10 |
| 3 | Control Plane | 20분 | 20 |
| 4 | Scheduling | 15분 | 15 |
| 5 | Controller | 15분 | 10 |
| 6 | Cluster DNS | 15분 | 15 |
| 7 | Node Maintenance | 5분 | 5 |
| 8 | Node Join | 10분 | 10 |

---

## Q1. Worker Node 장애 (15점)

**현상**
- `node01`이 NotReady
- SSH 접속은 가능, 다른 노드는 정상

**복구 조건**
- `node01` Ready, 신규 Pod가 `node01`에서 실행
- **노드를 재부팅해도 유지**되도록 복구
- 노드 재설치·재가입 금지

## Q2. Container 실행 장애 (10점)

**현상**
- `node01`에서 신규 컨테이너가 생성되지 않음
- Control Plane은 정상

**복구 조건**
- 컨테이너 실행 기능 정상화, 신규 Pod 정상 실행
- 기존 Kubernetes 설정 유지

## Q3. Control Plane 접근 장애 (20점)

**현상**
- 모든 kubectl 명령 실패
- `controlplane`의 OS는 정상

**복구 조건**
- API 접근 정상화, 기존 클러스터 데이터 유지
- `kubeadm reset`·재설치 금지
- 모든 노드 Ready, kube-system 주요 컴포넌트 정상

## Q4. Scheduling 장애 (15점)

**현상**
- 새로 만든 모든 Pod가 Pending, 기존 Pod는 정상
- 모든 노드 Ready, 리소스 충분

**복구 조건**
- 신규 Pod 자동 스케줄링 정상화
- `nodeName` 직접 지정 금지, 기존 워크로드 변경 금지

## Q5. Controller 동작 장애 (10점)

**현상**
- 새 Deployment를 만들어도 Pod가 생기지 않음
- 기존 Pod는 정상, API Server 접근 가능

**복구 조건**
- Deployment의 Replica 관리 기능 정상화 (새 Deployment replicas 3 → Pod 3개)
- Pod를 직접 만드는 우회 금지

## Q6. Cluster DNS 장애 (15점)

**현상**
- 모든 Namespace에서 Service 이름 DNS 조회 실패
- Pod IP·Service IP 접근과 외부 네트워크는 정상

**복구 조건**
- 클러스터 DNS 복구, Service 이름과 FQDN 조회 성공
- 기존 DNS Service(`kube-dns`)의 ClusterIP 유지

> 원인이 하나가 아닐 수 있습니다.

## Q7. Node Maintenance (5점)

`day05` namespace에 `maint-app` Deployment(4개)와 `node-agent` DaemonSet이 실행 중입니다. `node01`을 유지보수하시오.

- 신규 Pod 배치 방지
- 기존 Deployment Pod를 안전하게 다른 노드로 이동
- DaemonSet Pod 유지
- 유지보수 종료 후 신규 Pod 배치 허용
- `maint-app` 가용 상태 확인

## Q8. Worker Node Join (10점)

`node01`이 클러스터에서 제거되고 `kubeadm reset`된 상태입니다(문제의 `worker-03`). kubeadm 가입에 필요한 패키지와 네트워크 설정은 남아 있습니다.

- 기존 클러스터에 Worker Node로 가입
- Node Ready, 신규 Pod 배치 확인
- 기존 Control Plane 설정 유지
