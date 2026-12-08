# 실전 모의고사 1회차

- 제한 시간: 120분 / 배점 100점 / 목표 80점 이상
- 문제별 시간 제한 없음, 공식 문서 검색 힌트 없음, 마지막 10분은 검증
- 원본: [archive/day6.md](../archive/day6.md)

## 시작하기

```bash
bash mock-exam01/setup.sh        # 시험 환경 구성 (5분 내외) → 끝나면 타이머 시작
bash mock-exam01/setup.sh q13    # Q13 장애 주입: 다른 문제를 끝낸 뒤
bash mock-exam01/setup.sh q14    # Q14 장애 주입: 가장 마지막에 (kubectl이 멈춥니다)
bash mock-exam01/verify.sh       # 채점
bash mock-exam01/cleanup.sh      # 정리 (Q13·Q14 장애도 복구)
```

원본은 Q13·Q14를 별도 클러스터(context)에서 풉니다. Killercoda는 클러스터가 하나라서 **장애를 나중에 주입**하는 방식으로 대신합니다.

| 문제의 이름 | 실제 노드 |
| --- | --- |
| worker-01 | `node01` |
| Control Plane | `controlplane` |

| 번호 | 대상 | 배점 |
| --- | --- | --- |
| 1 | HPA | 7 |
| 2 | PriorityClass | 6 |
| 3 | Scheduling | 5 |
| 4 | RollingUpdate | 4 |
| 5 | RBAC | 6 |
| 6 | Storage | 6 |
| 7 | NetworkPolicy | 7 |
| 8 | Gateway API | 7 |
| 9 | Helm | 6 |
| 10 | Kustomize | 6 |
| 11 | Pod 장애 | 7 |
| 12 | Service 장애 | 7 |
| 13 | Node 장애 | 9 |
| 14 | Control Plane 장애 | 12 |
| 15 | Certificate | 5 |

---

### Q1. HPA — 7점 (Namespace `exam01`)

기존 `api-server` Deployment를 대상으로 HPA `api-autoscaler`를 생성하시오.
- Min 2, Max 10, 평균 CPU 사용률 50%
- `api-server` 컨테이너의 CPU Request `200m`
- Scale Down Stabilization Window 180초

### Q2. PriorityClass — 6점 (Namespace `exam01`)

PriorityClass `payment-critical`을 만들고 기존 `payment` Deployment에 적용하시오.
- Value 80000, Global Default false, 기존 Pod 선점 금지

### Q3. Scheduling — 5점 (Namespace `exam01`)

기존 `batch` Deployment의 Pod가 `workload=batch` Label을 가진 노드에만 배치되도록 수정하시오. 해당 노드에는 `dedicated=batch:NoSchedule` Taint가 있습니다.

### Q4. RollingUpdate — 4점 (Namespace `exam01`)

기존 `web` Deployment의 Image를 `nginx:1.28-alpine`으로 변경하시오.
- Replicas 3, MaxSurge 1, MaxUnavailable 0
- RollingUpdate 정상 완료

### Q5. RBAC — 6점 (Namespace `exam01`)

기존 `audit-sa` ServiceAccount가 **모든 Namespace**의 Deployment와 Pod를 조회(get/list/watch)할 수 있게 하시오. 생성·수정·삭제 권한은 주지 않습니다.

### Q6. Storage — 6점 (Namespace `exam01`)

- PV `exam-pv` 3Gi / PVC `exam-pvc` 2Gi
- ReadWriteOnce, StorageClass `manual`, ReclaimPolicy Retain, HostPath `/mnt/exam-data`
- Pod `storage-app` (`busybox:1.36`, `sleep 3600`)의 `/data`에 마운트

### Q7. NetworkPolicy — 7점 (Namespace `exam01`)

`app=frontend` Pod만 `app=backend` Pod의 TCP 8080에 접근하도록 NetworkPolicy를 만드시오. 그 외 모든 Ingress는 차단합니다.

### Q8. Gateway API — 7점 (Namespace `exam01`)

기존 `exam-gateway`에 HTTPRoute를 연결하시오.
- Name `web-route`, Hostname `exam.example.com`
- Path `/app` (PathPrefix), Backend `web-service:80`

### Q9. Helm — 6점

제공된 Chart `/opt/cka/charts/web`을 설치하시오.
- Release `exam-web`, Namespace `helm-exam`, Replicas 3
- Chart 파일 변경 금지

### Q10. Kustomize — 6점

`/opt/cka/kustomize/base`에 Deployment와 Service가 있습니다. Overlay를 `/opt/cka/kustomize/prod`에 만들고 배포하시오.
- Namespace `production`, Replicas 5, Name Prefix `prod-`
- Base 파일 변경 금지

### Q11. Pod 장애 — 7점 (Namespace `exam01`)

`order-api` Deployment가 반복적으로 재시작됩니다. 기존 Image와 Replica 수를 유지하면서 모든 Pod를 정상화하시오.

### Q12. Service 장애 — 7점 (Namespace `exam01`)

`order-service`에 대한 HTTP 요청이 실패합니다. Service 이름과 ClusterIP를 유지하면서 접근을 정상화하시오.

### Q13. Node 장애 — 9점

> 먼저 `bash mock-exam01/setup.sh q13`

`node01`이 NotReady입니다. SSH로 원인을 분석하고 재가입 없이 노드를 정상화하시오.

### Q14. Control Plane 장애 — 12점

> 먼저 `bash mock-exam01/setup.sh q14`

kubectl 명령을 실행할 수 없습니다. `controlplane`에서 클러스터를 복구하시오. 기존 데이터를 유지해야 하며 재설치는 허용되지 않습니다.

### Q15. Certificate — 5점

`controlplane`에서 kubeadm 관리 인증서의 만료 정보를 확인해 `/tmp/certificate-status.txt`에 저장하시오.
