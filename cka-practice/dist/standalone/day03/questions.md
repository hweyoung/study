# Day 3. Cluster Architecture & Storage

- 학습 목표: 클러스터 관리, 확장 리소스 및 Storage 구성
- Namespace: `day03`
- 제한 시간: 120분 / 배점 100점
- 원본: [archive/day3.md](../archive/day3.md)

## 시작하기

```bash
bash day03/setup.sh          # 환경 구성 (확장 가능한 StorageClass 설치 포함, 3~5분)
bash day03/verify.sh         # 전체 채점
bash day03/verify.sh q3      # 한 문제만 채점
bash day03/cleanup.sh        # 내가 만든 리소스 삭제 → 처음부터 다시
```

| 문제의 이름 | 실제 노드 |
| --- | --- |
| worker-01 | `node01` |
| Control Plane | `controlplane` (터미널이 열린 곳) |

**setup이 미리 해 두는 것**
- `node01`에 `/mnt/local-storage` 디렉터리 (Q2)
- 볼륨 확장을 지원하는 StorageClass와 지원하지 않는 StorageClass 각 1개 (Q3 — 어느 쪽인지는 직접 확인)
- 기존 metrics-server 제거 (Q6에서 Helm으로 새로 설치)

| 번호 | 문제 유형 | 권장 시간 | 배점 |
| --- | --- | --- | --- |
| 1 | PV/PVC | 10분 | 10 |
| 2 | Local PersistentVolume | 15분 | 15 |
| 3 | PVC Expansion | 10분 | 10 |
| 4 | RBAC Role | 10분 | 10 |
| 5 | RBAC ClusterRole | 10분 | 10 |
| 6 | Helm Install | 10분 | 10 |
| 7 | Helm Upgrade/Rollback | 10분 | 10 |
| 8 | Kustomize | 15분 | 10 |
| 9 | CRD | 15분 | 10 |
| 10 | Certificate Management | 5분 | 5 |

---

## Q1. PersistentVolume & PVC (10점)

PV `app-pv`
- 2Gi, ReadWriteOnce, Retain, StorageClass `manual`, hostPath `/mnt/cka/app-data`

PVC `app-pvc`
- 1Gi, ReadWriteOnce, StorageClass `manual`

Pod `app-pod`
- `busybox:1.36`, `sleep 3600`
- `app-pvc`를 `/data`에 마운트
- 항상 `node01`에서 실행

데이터 유지 확인
1. `/data/hello.txt`에 `persist`라고 기록
2. Pod를 **삭제 후 재생성**
3. 새 Pod에서 `/data/hello.txt`가 그대로 있는지 확인

## Q2. Local PersistentVolume (15점)

StorageClass `local-storage`
- Provisioner `kubernetes.io/no-provisioner`, VolumeBindingMode `WaitForFirstConsumer`

PV `local-pv`
- 5Gi, ReadWriteOnce, StorageClass `local-storage`
- local path `/mnt/local-storage`, 대상 노드 worker-01(`node01`)

PVC `local-pvc`
- 2Gi, ReadWriteOnce, StorageClass `local-storage`

Pod `local-app`
- `busybox:1.36`, `sleep 3600`, `local-pvc`를 `/data`에 마운트
- PV가 있는 노드에 배치

## Q3. PVC Expansion (10점)

클러스터에 있는 StorageClass 중 **볼륨 확장을 지원하는 것**을 찾아 사용하시오.

1. PVC `expand-pvc` 1Gi (ReadWriteOnce) 생성
2. Pod `expand-app` (`busybox:1.36`, `sleep 3600`)에 `/data`로 마운트
3. `/data/keep.txt` 파일 생성
4. PVC를 **2Gi로 확장** (삭제 후 재생성 금지)
5. PVC 용량과 Pod 안 `df -h /data` 용량이 모두 늘었는지, `keep.txt`가 남아 있는지 확인

## Q4. RBAC — Role (10점)

ServiceAccount `developer` (namespace `day03`)

| 권한 | 허용 |
| --- | --- |
| `day03`의 Pod get / list / watch | O |
| `day03`의 Pod 로그(`pods/log`) get | O |
| Pod create / update / delete | X |
| 다른 Namespace의 Pod 조회 | X |

- Role 이름 `pod-reader`, RoleBinding 이름 `developer-pod-reader`

**완료 기준**: `kubectl auth can-i list pods -n day03 --as=system:serviceaccount:day03:developer` → `yes`

## Q5. RBAC — ClusterRole (10점)

ServiceAccount `monitoring-sa` (namespace `day03`)

| 권한 | 허용 |
| --- | --- |
| 모든 Namespace의 Pod get / list / watch | O |
| Node get / list / watch | O |
| Deployment get / list / watch | O |
| 모든 리소스 create / delete | X |

- ClusterRole `monitoring-reader`, ClusterRoleBinding `monitoring-reader-binding`

## Q6. Helm Install (10점)

공식 metrics-server Helm Chart 설치

| 항목 | 값 |
| --- | --- |
| Repository | `https://kubernetes-sigs.github.io/metrics-server/` (이름 `metrics-server`) |
| Release | `metrics` |
| Namespace | `monitoring` |
| Replicas | 1 |
| 추가 인자 | `--kubelet-insecure-tls` (이 환경의 kubelet 인증서 때문에 필요) |

- Chart 기본 설정을 `/tmp/metrics-values.yaml`에 저장
- Release 상태와 Pod Ready 확인, `kubectl top nodes`가 동작해야 함

## Q7. Helm Upgrade & Rollback (10점)

Q6의 `metrics` Release
1. Replicas 2로 upgrade
2. 늘어난 Revision 확인
3. 직전 Revision으로 rollback → 최종 Replicas 1
4. Release 이력을 `/tmp/helm-history.txt`에 저장 (rollback 이후 시점)

## Q8. Kustomize (10점)

```
/opt/cka/kustomize/
├── base/
│   ├── deployment.yaml
│   ├── service.yaml
│   └── kustomization.yaml
└── overlays/
    ├── dev/kustomization.yaml
    └── prod/kustomization.yaml
```

Base
- Deployment `web`: `nginx:1.27-alpine`, replicas 1, label `app=web`
- Service `web`: port 80 → 80, selector `app=web`

| 환경 | Namespace | Replicas | Name Prefix |
| --- | --- | --- | --- |
| dev | `dev` | 1 | `dev-` |
| prod | `prod` | 3 | `prod-` |

- Base 파일을 바꾸지 않고 `kubectl apply -k`로 두 환경에 배포 (Namespace는 미리 만들어도 됨)

**완료 기준**: `kubectl -n prod get deploy prod-web` → READY `3/3`

## Q9. Custom Resource Definition (10점)

CRD
- Group `exam.example.com`, Version `v1`, Kind `Backup`, Plural `backups`, Namespaced

| 필드 | 타입 | 필수 |
| --- | --- | --- |
| spec.schedule | string | O |
| spec.retentionDays | integer | O |
| spec.enabled | boolean | X |

Custom Resource (namespace `day03`)
- Name `daily-backup`, schedule `0 2 * * *`, retentionDays 7, enabled true

**완료 기준**: `retentionDays`를 뺀 Backup을 만들면 거부되어야 함

## Q10. Certificate Management (5점)

Control Plane(`controlplane`)에서 kubeadm 관리 인증서의 만료일을 확인해 `/tmp/cert-expiration.txt`에 저장하시오. 갱신은 하지 않습니다.
