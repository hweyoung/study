# Day 1 채점 결과

- 풀이 시간: 47분 / 제한 120분
- 채점 방식: 실제 시험처럼 **결과 기준**으로 채점. 리소스가 만들어지지 않으면 해당 항목은 0점.
- 검증 방법: `kubectl apply --dry-run=server --validate=strict`로 각 파일을 서버 스키마에 대고 검사했습니다(클러스터에는 아무것도 만들지 않음).
- 전제: namespace가 빠진 리소스(01·02·03의 HPA, 09)는 `-n day01`로 적용했다고 봤습니다. 아니라면 `default`에 만들어지므로 시험에서는 0점입니다.

| 번호 | 문제 | 배점 | 점수 | 핵심 원인 |
| --- | --- | --- | --- | --- |
| 1 | HPA CPU | 10 | 0 | Pod template에 `labels`가 없어 Deployment 생성 실패 |
| 2 | HPA Memory | 10 | 0 | HPA 이름(`php-apache`)과 target 이름(`memory-hpa`)이 뒤바뀜 |
| 3 | HPA Behavior | 15 | 0 | `behavior`가 `spec` 밖(최상위)에 있어 거부됨 |
| 4 | PriorityClass | 5 | 1 | `priorityClassName` 위치 오류, 요구하지 않은 `preemptionPolicy: Never` 추가 |
| 5 | Non-preempting PC | 10 | **10** | 정답 |
| 6 | Node Affinity | 10 | 2 | 노드 label은 맞음. `affinity` 위치 오류, `metadata.label` 오타 |
| 7 | Taint & Toleration | 10 | 3 | taint는 맞음. `Exists`에 value를 넣어 거부되고, worker-02 고정도 없음 |
| 8 | Pod Anti-Affinity | 10 | 0 | 위치 오류, preferred 사용, topologyKey 없음, label 불일치 |
| 9 | PDB | 10 | **10** | 정답 (namespace만 주의) |
| 10 | Sidecar | 10 | 0 | kind가 Deployment인데 내용은 Pod 형식이고 이름이 다름. mountPath 불일치 |
| **합계** | | **100** | **26** | CKA 합격선 66점 |

---

## 공통 패턴: 필드를 넣는 위치

10문제 중 5문제(Q1, Q4, Q6, Q8, Q10)가 **Pod에 들어가야 할 필드를 Deployment `spec` 바로 아래에 넣어서** 틀렸습니다.

```
Deployment
└─ spec
   ├─ replicas / selector / strategy        ← Deployment 필드
   └─ template
      ├─ metadata.labels                    ← selector와 반드시 같아야 함
      └─ spec                               ← Pod 필드는 전부 여기
         ├─ containers / initContainers / volumes
         ├─ affinity / tolerations / nodeSelector
         └─ priorityClassName
```

이번 실수들은 `kubectl apply -f`를 한 번만 실행했어도 에러 메시지로 바로 드러났을 것입니다. 재발을 막는 습관은 다음 세 가지입니다.

1. 뼈대는 직접 쓰지 말고 생성 명령으로 만듭니다.
   `kubectl create deploy NAME --image=IMG --replicas=N --dry-run=client -o yaml > q.yaml`
2. 적용 전에 `kubectl apply -f q.yaml --dry-run=server`로 검사합니다.
3. 필드 위치가 헷갈리면 `kubectl explain deploy.spec.template.spec.affinity`로 확인합니다.

---

## 문항별 상세

### Q1. HPA CPU — 0/10

**틀린 곳**
- `template.metadata`에 `labels: app: web-app`이 없습니다. 대신 `namespace`가 들어가 있습니다.
  서버가 `selector does not match template labels`라며 생성을 거부합니다.
- HPA에 namespace가 없습니다. Deployment에는 있으므로 `-n` 없이 apply하면 둘이 서로 다른 namespace에 만들어집니다.
- "CPU Metric 수집 확인" 단계도 빠졌습니다.

**정답 예시**
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web-app
  namespace: day01
spec:
  replicas: 2
  selector:
    matchLabels:
      app: web-app
  template:
    metadata:
      labels:
        app: web-app
    spec:
      containers:
      - name: web-app
        image: nginx:alpine
        resources:
          requests:
            cpu: 100m
          limits:
            cpu: 500m
```
```bash
kubectl -n day01 autoscale deployment web-app --name=web-hpa --min=2 --max=8 --cpu-percent=60
kubectl -n day01 get hpa web-hpa   # TARGETS가 <unknown>/60%가 아니라 cpu: 0%/60% 처럼 나와야 함
```

### Q2. HPA Memory — 0/10

**틀린 곳**
- `metadata.name: php-apache`는 공식 문서 예제의 이름이 그대로 남은 것입니다. `memory-hpa`여야 합니다.
- `scaleTargetRef.name: memory-hpa`는 `memory-app`이어야 합니다. 두 이름이 서로 바뀌어 있습니다.
- 그 결과 `memory-hpa`라는 HPA는 존재하지 않고, `php-apache`는 없는 Deployment를 가리킵니다.

Deployment 부분은 정확합니다. 문서를 복사했다면 `name:` 필드부터 확인하는 습관을 들이세요.

**정답 예시 (HPA 부분)**
```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: memory-hpa
  namespace: day01
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: memory-app
  minReplicas: 2
  maxReplicas: 5
  metrics:
  - type: Resource
    resource:
      name: memory
      target:
        type: Utilization
        averageUtilization: 70
```

### Q3. HPA Scaling Behavior — 0/15

**틀린 곳**
- `behavior:`가 들여쓰기 없이 최상위에 있습니다. `spec.behavior`여야 합니다.
  strict 검증에서는 `unknown field "behavior"`로 거부되고, 검증을 끄면 조용히 무시되어 HPA가 그대로 남습니다.

`behavior` 안의 값(정책, 윈도우)은 모두 맞습니다. 들여쓰기 두 칸 때문에 15점을 잃었습니다.

**정답 예시**
```yaml
spec:
  # ...scaleTargetRef, min/max, metrics는 Q1과 동일
  behavior:
    scaleUp:
      stabilizationWindowSeconds: 0
      policies:
      - type: Percent
        value: 100
        periodSeconds: 60
    scaleDown:
      stabilizationWindowSeconds: 300
      policies:
      - type: Pods
        value: 1
        periodSeconds: 60
```
시험에서는 `kubectl -n day01 edit hpa web-hpa`로 `spec` 아래에 바로 추가하는 편이 가장 빠릅니다.

### Q4. PriorityClass — 1/5

**틀린 곳**
- `priorityClassName`이 Deployment `spec` 아래에 있습니다. `spec.template.spec` 아래여야 하며, 지금은 Deployment 생성이 거부됩니다.
- `preemptionPolicy: Never`는 요구사항에 없습니다. Q5 내용이 섞인 것으로 보입니다. 기본값(`PreemptLowerPriority`)을 써야 합니다.
- PriorityClass는 cluster-scoped 리소스라 `metadata.namespace`가 무시됩니다. 오류는 아니지만 불필요합니다.
- 1점은 PriorityClass의 value와 description이 맞아서 준 점수입니다.

**정답 예시**
```bash
kubectl create priorityclass production-critical --value=100000 \
  --description="Priority for production workloads"
kubectl -n day01 create deploy critical-web --image=nginx:alpine --replicas=2 --dry-run=client -o yaml > q4.yaml
# q4.yaml의 spec.template.spec 아래에 priorityClassName: production-critical 추가 후 apply
kubectl -n day01 get pod -l app=critical-web -o custom-columns=NAME:.metadata.name,PRIORITY:.spec.priority
```

### Q5. Non-preempting PriorityClass — 10/10 ✅

정답입니다. `preemptionPolicy: Never`와 Pod `spec.priorityClassName` 위치가 모두 맞습니다.
- 사소한 점: 컨테이너 이름이 `nginx`인데 busybox 이미지입니다. 채점 대상은 아니지만 혼동하기 쉽습니다.
- 더 빠른 방법:
  ```bash
  kubectl create priorityclass batch-priority --value=50000 --preemption-policy=Never
  kubectl -n day01 run batch-worker --image=busybox:1.36 --dry-run=client -o yaml -- sleep 3600 > q5.yaml
  ```

### Q6. Node Affinity — 2/10

**틀린 곳**
- `affinity`가 Deployment `spec` 아래에 있습니다. `spec.template.spec.affinity`여야 합니다.
- `metadata.label`은 오타입니다. `labels`가 맞습니다.
- 두 오류 모두 strict 검증에서 거부됩니다.
- 2점은 노드 label 명령과 `requiredDuringScheduling...` + `In ssd` 선택이 맞아서 준 점수입니다.

**정답 예시**
```yaml
spec:
  replicas: 2
  selector:
    matchLabels:
      app: storage-app
  template:
    metadata:
      labels:
        app: storage-app
    spec:
      affinity:
        nodeAffinity:
          requiredDuringSchedulingIgnoredDuringExecution:
            nodeSelectorTerms:
            - matchExpressions:
              - key: disk
                operator: In
                values: ["ssd"]
      containers:
      - name: nginx
        image: nginx:alpine
```

### Q7. Taint & Toleration — 3/10

**틀린 곳**
- `operator: Exists`에는 `value`를 넣을 수 없습니다. 서버가 거부합니다. `operator: Equal` + `value: database`로 바꾸거나, `Exists`를 쓰려면 value를 지워야 합니다.
- toleration은 "그 노드에 갈 수 있음"을 허용할 뿐, 그 노드로 보내지는 않습니다. "worker-02에만 배치"를 만족하려면 nodeSelector나 nodeAffinity를 함께 써야 합니다.
- 3점은 taint 명령이 맞아서 준 점수입니다.

**정답 예시**
```yaml
spec:
  nodeSelector:
    kubernetes.io/hostname: worker-02   # 값은 kubectl get node worker-02 --show-labels로 확인
  tolerations:
  - key: dedicated
    operator: Equal
    value: database
    effect: NoSchedule
  containers:
  - name: redis
    image: redis:7-alpine
```

### Q8. Pod Anti-Affinity — 0/10

**틀린 곳 (네 군데)**
1. `affinity`가 Deployment `spec` 아래에 있습니다. `template.spec` 아래여야 합니다.
2. `preferred...`는 "가능하면 분산"이라는 뜻이라 같은 노드에도 배치될 수 있습니다. "만족 못 하면 Pending" 조건에는 `required...`가 맞습니다.
3. `topologyKey`가 없습니다(필수 필드). preferred라면 `weight`도 필요합니다.
4. template label이 `app: nginx`여서 selector `app: ha-web`과 맞지 않고, anti-affinity가 자기 자신도 찾지 못합니다.
- 추가로, Q7 taint가 남아 있으면 worker-02에 갈 수 없어 두 번째 Pod가 Pending에 머뭅니다. 문제에서 taint 제거를 언급한 이유입니다.

**정답 예시**
```bash
kubectl taint nodes worker-02 dedicated=database:NoSchedule-
```
```yaml
  template:
    metadata:
      labels:
        app: ha-web
    spec:
      affinity:
        podAntiAffinity:
          requiredDuringSchedulingIgnoredDuringExecution:
          - labelSelector:
              matchLabels:
                app: ha-web
            topologyKey: kubernetes.io/hostname
      containers:
      - name: nginx
        image: nginx:alpine
```

### Q9. PodDisruptionBudget — 10/10 ✅

정답입니다. `minAvailable: 2`, selector `app: backend`로 다른 Deployment에 영향을 주지 않습니다.
- 주의: 파일에 namespace가 없습니다. `-n day01` 없이 적용했다면 `default`에 생성되어 0점입니다.
- 더 빠른 방법: `kubectl -n day01 create pdb backend-pdb --selector=app=backend --min-available=2`

### Q10. Sidecar Container — 0/10

**틀린 곳**
- `kind: Deployment`인데 `spec.containers`가 바로 있는 Pod 형식입니다. 서버가 거부합니다. 문제는 Pod입니다.
- 이름이 `myapp`입니다. `logging-app`이어야 합니다.
- 볼륨을 `/opt`에 마운트하고 로그는 `/var/log/app/app.log`에 씁니다. 디렉터리가 없어 쓰기가 실패하고, 두 컨테이너가 파일을 공유하지도 않습니다.
- 현재 시간 대신 고정 문자열 `"logging"`을 기록합니다. `date`를 써야 합니다.
- 잘한 점: `initContainers` + `restartPolicy: Always`는 1.29+의 native sidecar 문법으로 정확합니다. 다만 일반 `containers` 두 개로 만드는 편이 더 단순하고 확실합니다.

**정답 예시**
```yaml
apiVersion: v1
kind: Pod
metadata:
  name: logging-app
  namespace: day01
spec:
  containers:
  - name: app
    image: busybox:1.36
    command: ['sh', '-c', 'while true; do date >> /var/log/app/app.log; sleep 5; done']
    volumeMounts:
    - name: logs
      mountPath: /var/log/app
  - name: log-agent
    image: busybox:1.36
    command: ['sh', '-c', 'tail -F /var/log/app/app.log']
    volumeMounts:
    - name: logs
      mountPath: /var/log/app
  volumes:
  - name: logs
    emptyDir: {}
```
```bash
kubectl -n day01 logs logging-app -c log-agent
```

---

## 총평

- 개념(HPA behavior 값, PDB, non-preempting, native sidecar)은 대부분 알고 있습니다. 감점은 거의 **YAML 위치/이름 실수**와 **적용 후 확인하지 않은 것**에서 나왔습니다.
- 47분으로 빨리 끝냈으니 남는 시간이 충분했습니다. 문제마다 `apply` 후 `kubectl get`/`describe`로 확인하는 데 1~2분만 썼어도 Q1·Q3·Q4·Q6·Q10은 바로 고칠 수 있었습니다.
- 다음 회차 목표: YAML을 처음부터 쓰지 말고 `--dry-run=client -o yaml`로 뼈대 만들기, 문제마다 확인 명령 실행하기.

---

# 2차 채점 (수정본)

같은 방식(`--dry-run=server --validate=strict`)으로 다시 검사했습니다. 07.yaml은 1차 이후 수정되지 않았습니다.

| 번호 | 1차 | 2차 | 상태 |
| --- | --- | --- | --- |
| 1 | 0 | **10** | ✅ template labels 추가로 해결 |
| 2 | 0 | **10** | ✅ HPA 이름과 target 이름 정정 |
| 3 | 0 | **15** | ✅ `behavior`를 `spec` 아래로 이동 |
| 4 | 1 | 1 | ❌ `priorityClassName`이 아직 한 단계 얕음 |
| 5 | 10 | 10 | ✅ (변경 없음) |
| 6 | 2 | **10** | ✅ `affinity` 위치와 `labels` 오타 해결 |
| 7 | 3 | 3 | ❌ 수정 안 됨 |
| 8 | 0 | 0 | ❌ 오류 3개 남음 |
| 9 | 10 | 10 | ✅ namespace까지 추가해서 더 좋아짐 |
| 10 | 0 | 0 | ❌ 새 오류 생김 + 기존 오류 남음 |
| **합계** | **26** | **69** | 합격선 66 통과 |

남은 주의점: 01·02·03의 HPA에는 아직 `namespace: day01`이 없습니다. `-n day01`로 apply해야 합니다.

## 아직 틀린 문제

### Q4 — `priorityClassName` 들여쓰기
지금은 `spec.template.priorityClassName`(template의 형제 위치)입니다. 두 칸 더 들여서 `containers:`와 같은 줄에 맞춰야 합니다(`spec.template.spec.priorityClassName`).
`preemptionPolicy: Never`를 지운 것은 맞습니다.

### Q7 — 1차 지적 그대로
- `operator: "Exists"` + `value`는 같이 쓸 수 없습니다. `Equal`로 바꾸세요.
- toleration만으로는 worker-02에 "가도 된다"일 뿐입니다. worker-02로 보내려면 `nodeSelector`(예: `kubernetes.io/hostname: worker-02`)를 추가하세요.

### Q8 — 세 군데
1. template label이 `app: nginx`라서 selector `app: ha-web`과 다릅니다. 생성 자체가 거부됩니다.
2. `podAffinity`는 "같이 붙여라"라는 뜻입니다. 서로 떨어뜨리려면 `podAntiAffinity`를 써야 합니다.
3. `topologyKey: topology.kubernetes.io/zone`은 "다른 zone"이라는 뜻입니다. "다른 노드"는 `kubernetes.io/hostname`입니다.
- 그리고 worker-02 taint 제거: `kubectl taint nodes worker-02 dedicated=database:NoSchedule-`

### Q10 — 네 군데
1. `apiVersion: apps/v1` + `kind: Pod`는 존재하지 않는 조합입니다. Pod는 `apiVersion: v1`입니다.
2. 이름이 아직 `myapp`입니다. `logging-app`이어야 합니다.
3. 두 컨테이너의 `mountPath`가 `/opt`라서 `/var/log/app`에 쓰는 로그 파일과 볼륨이 연결되지 않습니다. `mountPath: /var/log/app`으로 바꾸세요.
4. `echo "logging"` 대신 현재 시간 `date`를 기록해야 합니다.

---

# 3차 채점 (Q4, Q7, Q8, Q10 수정본)

| 번호 | 2차 | 3차 | 상태 |
| --- | --- | --- | --- |
| 4 | 1 | **5** | ✅ `priorityClassName` 위치 해결 |
| 7 | 3 | 5 | △ 생성은 되지만 worker-02 고정이 없음 |
| 8 | 0 | 0 | ❌ `podAntiAffinity`로 바꾼 것만 반영됨 |
| 10 | 0 | 0 | ❌ mountPath만 반영됨 |
| **합계** | **69** | **75** | |

### Q7 — 5/10
`Equal`로 바꿔서 Pod 생성은 됩니다. 하지만 toleration은 "taint 있는 노드에 가도 된다"는 허가일 뿐이라, 스케줄러가 worker-01에 놓을 수도 있습니다.
"worker-02에만 배치" 조건이 아직 빠져 있습니다. `spec` 아래에 `nodeSelector: kubernetes.io/hostname: worker-02`를 추가하세요.

### Q8 — 0/10 (남은 것 2개)
1. **template label이 여전히 `app: nginx`입니다.** selector가 `app: ha-web`이라 Deployment 생성이 거부됩니다. 17번째 줄을 `app: ha-web`으로 바꾸세요. 이게 고쳐지지 않으면 나머지는 의미가 없습니다.
2. `topologyKey: topology.kubernetes.io/zone`은 "다른 zone에 배치"라는 뜻입니다. 단일 zone 랩 클러스터에서는 두 번째 Pod가 계속 Pending입니다. "다른 노드"는 `kubernetes.io/hostname`입니다.

### Q10 — 0/10 (남은 것 3개)
1. 1번째 줄 `apiVersion: apps/v1` → `v1`. Pod는 core API 그룹이라 `apps/`가 붙지 않습니다.
2. 4번째 줄 `name: myapp` → `logging-app`.
3. 12번째 줄 `echo "logging"` → `date`. 문제 조건이 "현재 시간을 기록"입니다.

mountPath를 `/var/log/app`으로 맞춘 것은 정확합니다. 이제 두 컨테이너가 같은 파일을 공유합니다.

---

# 4차 채점 (Q8, Q10 수정본)

07.yaml은 3차 이후 수정되지 않았습니다.

| 번호 | 3차 | 4차 | 상태 |
| --- | --- | --- | --- |
| 7 | 5 | 5 | △ 수정 안 됨 (nodeSelector 필요) |
| 8 | 0 | 0 | ❌ 생성은 되지만 요구사항과 반대로 동작 |
| 10 | 0 | 0 | ❌ `date`만 반영됨 |
| **합계** | **75** | **75** | |

### Q8 — 생성은 되지만 다른 리소스가 됨
label 불일치를 `ha-web`이 아니라 `nginx`로 맞춰서 해결했습니다. 그래서 오류는 사라졌지만 문제 조건 `Label: app=ha-web`을 만족하지 못합니다.
또 3차의 `podAntiAffinity`가 다시 `podAffinity` + `NotIn`으로 돌아갔습니다. 둘은 뜻이 다릅니다.

| 설정 | 의미 |
| --- | --- |
| `podAntiAffinity` + `In [ha-web]` | ha-web Pod가 **있는** 노드를 **피한다** → 요구사항 |
| `podAffinity` + `NotIn [ha-web]` | ha-web이 **아닌** Pod가 있는 곳에 **붙는다** → 분산과 무관 |

추가로 `metadata.namespace: day01`이 빠졌습니다.

고칠 곳(5군데):
- 5~6, 11, 15번째 줄: `app: nginx` → `app: ha-web`
- `metadata`에 `namespace: day01` 다시 추가
- 21번째 줄: `podAffinity` → `podAntiAffinity`
- 26번째 줄: `NotIn` → `In`
- 29번째 줄: `topology.kubernetes.io/zone` → `kubernetes.io/hostname`

### Q10 — 남은 것 2개
- 1번째 줄 `apiVersion: apps/v1` → `v1` (이것 때문에 아직 생성이 거부됨)
- 4번째 줄 `name: myapp` → `logging-app`

---

# 5차 채점 (Q7, Q8, Q10 수정본)

| 번호 | 4차 | 5차 | 상태 |
| --- | --- | --- | --- |
| 7 | 5 | 5 | △ nodeSelector 값이 틀림 |
| 8 | 0 | 0 | ❌ label은 해결, affinity 종류와 topologyKey가 남음 |
| 10 | 0 | **10** | ✅ 정답 |
| **합계** | **75** | **85** | |

### Q10 — 10/10 ✅
`apiVersion: v1`, 이름 `logging-app`, `date` 기록, 공유 mountPath 모두 맞습니다. native sidecar(`initContainers` + `restartPolicy: Always`)는 1.29 이상에서 동작합니다.
확인: `kubectl -n day01 logs logging-app -c log-agent`

### Q7 — 5/10
`nodeSelector`를 추가한 것은 맞지만 값이 `database`입니다. `kubernetes.io/hostname` label의 값은 **노드 이름**이라 `worker-02`여야 합니다. `database`라는 노드는 없으므로 Pod가 계속 Pending입니다.
taint의 value(`database`)와 노드 label의 값을 헷갈린 것으로 보입니다. 확인: `kubectl get node worker-02 --show-labels`

### Q8 — 0/10
label을 `ha-web`으로 맞춘 것은 맞습니다. 남은 것은 3개입니다.
1. 21번째 줄 **`podAffinity` → `podAntiAffinity`**. `podAffinity`는 두 Pod를 **같은** 노드로 모읍니다. 3차와 5차에서 계속 이 단어가 바뀌고 있으니 이것만 기억하세요: "떨어뜨려라 = Anti".
2. 29번째 줄 `topology.kubernetes.io/hostname`은 존재하지 않는 label입니다. 정확히 **`kubernetes.io/hostname`**입니다(`zone`만 `topology.` 접두사가 붙습니다).
3. `metadata`에 `namespace: day01`이 없습니다.

최종 형태:
```yaml
      affinity:
        podAntiAffinity:
          requiredDuringSchedulingIgnoredDuringExecution:
          - labelSelector:
              matchExpressions:
              - key: app
                operator: In
                values:
                - ha-web
            topologyKey: kubernetes.io/hostname
```

---

# 6차 채점 (Q7, Q8 수정본) — 최종

| 번호 | 5차 | 6차 | 상태 |
| --- | --- | --- | --- |
| 7 | 5 | **10** | ✅ `kubernetes.io/hostname: worker-02` |
| 8 | 0 | **10** | ✅ `podAntiAffinity` + `kubernetes.io/hostname` + namespace |
| **합계** | **85** | **100** | 🎉 |

### 남은 주의점 (감점 없음)
- Q8은 파일만으로는 확인할 수 없는 단계가 있습니다. worker-02의 taint가 남아 있으면 두 번째 Pod가 Pending에 머뭅니다. 실제로 적용할 때는 `kubectl taint nodes worker-02 dedicated=database:NoSchedule-`를 먼저 실행하세요.
- 01·02·03의 HPA에는 여전히 namespace가 없습니다. `-n day01`을 붙여 apply하세요.

## 회차별 점수
| 1차 | 2차 | 3차 | 4차 | 5차 | 6차 |
| --- | --- | --- | --- | --- | --- |
| 26 | 69 | 75 | 75 | 85 | 100 |

## Day 1에서 반복된 실수 (다음 회차 체크리스트)
1. **Pod 필드 위치**: `affinity`, `tolerations`, `nodeSelector`, `priorityClassName`, `containers`는 전부 `spec.template.spec` 아래.
2. **selector ↔ template label 일치**: 맞출 때는 문제에 적힌 label 쪽으로 맞춘다.
3. **podAffinity vs podAntiAffinity**: 떨어뜨려라 = Anti.
4. **topologyKey**: 노드 단위는 `kubernetes.io/hostname`, zone 단위는 `topology.kubernetes.io/zone`.
5. **`kubernetes.io/hostname` 값은 노드 이름**이다(taint value가 아님).
6. **apiVersion**: Pod/Service/ConfigMap은 `v1`, Deployment는 `apps/v1`.
7. **문서 복사 후 이름 확인**: `php-apache` 같은 예제 이름이 남지 않게.
8. **dry-run 통과 ≠ 정답**: 오류를 없앤 뒤 문제 조건(이름·label·동작)과 한 번 더 대조.
