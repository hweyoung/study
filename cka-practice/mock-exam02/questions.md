# 실전 모의고사 2회차

- 제한 시간: 120분 / 배점 100점 / 목표 85점 이상
- 이전 문제와 오답 노트 참고 금지
- 원본: [archive/day7.md](../archive/day7.md)

## 시작하기

```bash
bash mock-exam02/setup.sh        # 시험 환경 구성 (5분 내외) → 끝나면 타이머 시작
bash mock-exam02/setup.sh q12    # Q12 DNS 장애 주입
bash mock-exam02/setup.sh q13    # Q13 스케줄링 장애 주입
bash mock-exam02/setup.sh q14    # Q14 Control Plane 장애 주입 (kubectl이 멈춥니다 — 마지막에)
bash mock-exam02/setup.sh q15    # Q15 업그레이드 준비 (node01을 이전 버전으로 내림, 실험적, 3~5분)
bash mock-exam02/verify.sh       # 채점
bash mock-exam02/cleanup.sh      # 정리 (장애 복구 포함)
```

원본은 Q12~Q15를 별도 클러스터(context)에서 풉니다. Killercoda는 클러스터가 하나라서 **문제를 풀 때 장애를 주입**하는 방식으로 대신합니다. Q12~Q14는 한 번에 하나씩 주입하고 푸세요.

| 문제의 이름 | 실제 노드 |
| --- | --- |
| worker-01 | `node01` |
| worker-02 | `controlplane` |

| 번호 | 대상 | 배점 |
| --- | --- | --- |
| 1 | HPA Behavior | 7 |
| 2 | PriorityClass | 5 |
| 3 | Pod Anti-Affinity | 5 |
| 4 | Sidecar | 6 |
| 5 | Local Storage | 7 |
| 6 | RBAC | 5 |
| 7 | Gateway API | 7 |
| 8 | NetworkPolicy | 8 |
| 9 | Helm | 5 |
| 10 | CRD | 5 |
| 11 | Pod 장애 | 7 |
| 12 | DNS 장애 | 7 |
| 13 | Scheduling 장애 | 9 |
| 14 | Control Plane 장애 | 10 |
| 15 | Cluster Upgrade | 7 |

---

### Q1. HPA Behavior — 7점 (Namespace `exam02`)

기존 `checkout-api` Deployment에 HPA `checkout-hpa`를 구성하시오.
- Min 2, Max 6, 평균 CPU 사용률 70%
- Scale Down Stabilization Window 120초
- Scale Down: 60초당 최대 Pod 1개 감소

### Q2. PriorityClass — 5점 (Namespace `exam02`)

PriorityClass `service-priority`를 만들고 기존 `checkout-api` Deployment에 적용하시오.
- Value 200000, Global Default false
- 기존의 낮은 우선순위 Pod **선점 허용**

### Q3. Pod Anti-Affinity — 5점 (Namespace `exam02`)

기존 `frontend` Deployment의 Replica를 2개로 하고, 두 Pod가 **반드시** 서로 다른 노드에 배치되게 하시오.

### Q4. Sidecar — 6점 (Namespace `exam02`)

기존 `logger` Deployment의 Main Container(`app`)는 `/var/log/application.log`에 로그를 기록합니다. Sidecar `log-reader`를 추가해 이 로그를 표준 출력으로 전달하시오.
- Image `busybox:1.36`
- Main Container의 기존 실행 설정(command) 유지
- 공유 Volume 사용

### Q5. Local Storage — 7점 (Namespace `exam02`)

worker-02(`controlplane`)의 `/mnt/local-db`를 사용하는 Local PV를 구성하시오.
- StorageClass `exam-local` (VolumeBindingMode WaitForFirstConsumer)
- PV `db-pv` 5Gi / PVC `db-pvc` 3Gi
- Pod `database` (`redis:7-alpine`)의 `/data`에 마운트

### Q6. RBAC — 5점 (Namespace `exam02`)

ServiceAccount `secret-reader`를 만드시오. `exam02`의 Secret을 조회(get/list)할 수 있어야 하고, 다른 Namespace의 Secret 접근과 생성·수정·삭제는 불가해야 합니다.

### Q7. Gateway API — 7점 (Namespace `exam02`)

**기존 Gateway**(이름·namespace는 직접 확인)에 HTTPRoute `release-route`를 연결하시오.
- Hostname `release.example.com`, Path `/`
- `stable-service:80` 90%, `canary-service:80` 10%
- 실제 트래픽 분배 확인 (두 Service는 각각 `stable`, `canary`로 응답)

### Q8. NetworkPolicy — 8점

`secure` Namespace의 `app=api` Pod에 정책을 적용하시오.
- Ingress: `access=trusted` Label을 가진 Namespace에서 오는 TCP 80만 허용
- Egress: Kubernetes DNS 통신만 허용
- 그 외 Ingress·Egress 차단

(확인용으로 `partner`(access=trusted)와 `guest` Namespace에 `client` Pod가 있습니다.)

### Q9. Helm — 5점 (Namespace `helm-exam`)

기존 `exam-web` Release를 수정하시오.
- Replicas 4로 upgrade, 바뀐 Revision 확인
- 직전 Revision으로 rollback, rollback 후 정상 상태 확인

### Q10. CRD — 5점 (Namespace `exam02`)

CRD
- Group `platform.example.com`, Version `v1`, Kind `Report`, Plural `reports`, Namespaced
- `spec.title`: string, `spec.interval`: integer

Custom Resource `daily-report`: title `Daily Cluster Report`, interval 24

### Q11. Pod 장애 — 7점 (Namespace `exam02`)

`inventory-api` Deployment의 Pod가 모두 Running인데 `inventory-service`로 접근할 수 없습니다. 기존 Probe 설정을 제거하지 않고 정상화하시오.

### Q12. DNS 장애 — 7점

> 먼저 `bash mock-exam02/setup.sh q12`

모든 Pod에서 Service 이름 DNS 조회가 실패합니다. 기존 Service와 애플리케이션 리소스를 바꾸지 않고 DNS를 복구하시오.

### Q13. Scheduling 장애 — 9점

> 먼저 `bash mock-exam02/setup.sh q13`

신규 Pod가 모든 Namespace에서 Pending입니다. 기존 워크로드는 정상이고 노드 리소스도 충분합니다. 자동 스케줄링을 복구하시오.

### Q14. Control Plane 장애 — 10점

> 먼저 `bash mock-exam02/setup.sh q14`

API Server에 접근할 수 없습니다. `controlplane`에서 복구하시오.
- 재설치 금지, 기존 etcd 데이터 유지
- kubectl 정상, 모든 노드 Ready

### Q15. Cluster Upgrade — 7점

> 먼저 `bash mock-exam02/setup.sh q15` (실험적: 환경에 따라 실패할 수 있음)

`node01`이 control-plane보다 한 단계 낮은 버전입니다. Control Plane은 이미 목표 버전이고, 목표 버전의 패키지 저장소는 `node01`에 설정되어 있습니다.
- 기존 워크로드를 안전하게 이동한 뒤 `node01`을 control-plane과 같은 버전으로 업그레이드
- 업그레이드 후 Ready, 신규 Pod 배치 가능
