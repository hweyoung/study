# Day 1. Workloads & Scheduling

- 학습 목표: 생소한 리소스 및 스케줄링 조건 구성
- Namespace: `day01`
- 제한 시간: 120분 / 배점 100점
- 원본: [archive/day1.md](../archive/day1.md)

## 시작하기

```bash
bash day01/setup.sh          # 환경 구성 (metrics-server, namespace, 노드 준비)
bash day01/verify.sh         # 전체 채점
bash day01/verify.sh q3      # 한 문제만 채점
bash day01/cleanup.sh        # 내가 만든 리소스 삭제 → 처음부터 다시
```

**노드 이름** — Killercoda에는 worker가 1대뿐이라 control-plane을 두 번째 worker로 씁니다(setup이 taint를 제거해 둡니다).

| 문제의 이름 | 실제 노드 |
| --- | --- |
| worker-01 | `node01` |
| worker-02 | `controlplane` |

| 번호 | 문제 유형 | 권장 시간 | 배점 |
| --- | --- | --- | --- |
| 1 | HPA CPU | 10분 | 10 |
| 2 | HPA Memory | 10분 | 10 |
| 3 | HPA Scaling Behavior | 15분 | 15 |
| 4 | PriorityClass | 5분 | 5 |
| 5 | Non-preempting PriorityClass | 10분 | 10 |
| 6 | Node Affinity | 10분 | 10 |
| 7 | Taint & Toleration | 10분 | 10 |
| 8 | Pod Anti-Affinity | 10분 | 10 |
| 9 | PodDisruptionBudget | 10분 | 10 |
| 10 | Sidecar Container | 20분 | 10 |

---

## Q1. HPA — CPU (10점)

Deployment `web-app`
- Image `nginx:alpine`, Replicas 2, Pod label `app=web-app`
- CPU Request `100m`, CPU Limit `500m`

HPA `web-hpa`
- Target `web-app`, Min 2, Max 8, 평균 CPU 사용률 60%

**완료 기준**: `kubectl -n day01 get hpa web-hpa`의 TARGETS가 `<unknown>/60%`가 아니라 `cpu: 0%/60%`처럼 숫자로 표시됨 (생성 후 1~2분)

## Q2. HPA — Memory (10점)

Deployment `memory-app`
- Image `nginx:alpine`, Replicas 2, Pod label `app=memory-app`
- Memory Request `64Mi`, Memory Limit `256Mi`

HPA `memory-hpa` (`autoscaling/v2`)
- Target `memory-app`, Min 2, Max 5, 평균 Memory 사용률 70%

## Q3. HPA Scaling Behavior (15점)

Q1의 `web-hpa`를 수정하시오.

| 방향 | 정책 | Stabilization Window |
| --- | --- | --- |
| Scale Up | 60초당 최대 100% 증가 | 0초 |
| Scale Down | 60초당 최대 Pod 1개 감소 | 300초 |

- Min 2 / Max 8 / CPU 60%는 그대로 유지

## Q4. PriorityClass (5점)

PriorityClass `production-critical`
- Value `100000`, Global Default `false`
- Description `Priority for production workloads`

Deployment `critical-web`
- Image `nginx:alpine`, Replicas 2, Pod label `app=critical-web`
- 위 PriorityClass 적용

**완료 기준**: `kubectl -n day01 get pod -l app=critical-web -o custom-columns=NAME:.metadata.name,PRIORITY:.spec.priority` → 모두 `100000`

## Q5. Non-preempting PriorityClass (10점)

PriorityClass `batch-priority`
- Value `50000`, Global Default `false`
- 기존 Pod를 **선점하지 않아야** 함

Pod `batch-worker`
- Image `busybox:1.36`, Command `sleep 3600`
- 위 PriorityClass 적용

## Q6. Node Affinity (10점)

노드 Label
- worker-01(`node01`): `disk=ssd`
- worker-02(`controlplane`): `disk=hdd`

Deployment `storage-app`
- Image `nginx:alpine`, Replicas 2, Pod label `app=storage-app`
- `disk=ssd` 노드에만 배치, 조건에 맞는 노드가 없으면 Pending 유지
- `nodeSelector` 사용 금지

## Q7. Taint & Toleration (10점)

worker-02(`controlplane`)를 데이터베이스 전용 노드로 만드시오.
- Taint `dedicated=database:NoSchedule`

Pod `database-app`
- Image `redis:7-alpine`
- worker-02(`controlplane`)에만 배치

## Q8. Pod Anti-Affinity (10점)

Deployment `ha-web`
- Image `nginx:alpine`, Replicas 2, Label `app=ha-web`
- 두 Pod는 반드시 서로 다른 노드에 배치, 불가능하면 Pending 유지

> **원본과 다른 점**: 원본은 "Q7의 Taint를 제거"하라고 했지만, 그러면 Q7 조건이 깨집니다. 실습판에서는 **Q7의 Taint를 유지**한 채로 두 노드에 배치되게 하시오.

## Q9. PodDisruptionBudget (10점)

Deployment `backend`
- Image `nginx:alpine`, Replicas 3, Label `app=backend`

PDB `backend-pdb`
- 자발적 중단 시 최소 2개 Pod 가용
- 다른 Deployment에는 영향 없음

**완료 기준**: `kubectl -n day01 get pdb backend-pdb` → ALLOWED DISRUPTIONS `1`

## Q10. Sidecar Container (10점)

Pod `logging-app`

| 컨테이너 | Image | 역할 |
| --- | --- | --- |
| `app` | `busybox:1.36` | `/var/log/app/app.log`에 5초마다 현재 시간(`date`) 기록 |
| `log-agent` | `busybox:1.36` | 위 파일을 표준 출력으로 전달 |

- `emptyDir` 볼륨으로 두 컨테이너가 같은 파일 공유

**완료 기준**: `kubectl -n day01 logs logging-app -c log-agent`에 시간이 계속 찍힘
