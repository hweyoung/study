#!/usr/bin/env bash
# Day 1 채점: bash verify.sh [q번호]
# >>> cka-lib (tools/make-bundle.sh가 standalone 파일에서 이 구간을 lib 내용으로 바꿉니다)
case "${BASH_VERSION:-}:${SHELLOPTS:-}" in :*|*posix*) exec bash "$0" "$@";; esac   # sh로 실행해도 bash로 다시 실행
CKA_LIB=""
for _c in "$(cd "$(dirname "$0")/.." && pwd)/lib/common.sh" "$(cd "$(dirname "$0")" && pwd)/common.sh" "$HOME/cka/lib/common.sh"; do
  [ -f "$_c" ] && { CKA_LIB="$_c"; break; }
done
if [ -z "$CKA_LIB" ]; then
  echo "[ERROR] lib/common.sh 를 찾을 수 없습니다."
  echo "  이 스크립트는 공통 라이브러리가 필요합니다. 다음 중 하나로 준비하세요."
  echo "  1) dist/<세트>-bundle.txt 내용 전체를 터미널에 붙여넣기 → ~/cka/lib, ~/cka/<세트> 생성"
  echo "  2) dist/standalone/<세트>/ 의 파일 사용 (lib가 포함된 단독 실행 버전)"
  exit 1
fi
source "$CKA_LIB"
# <<< cka-lib
parse_only "${1:-}"
require_cluster
detect_nodes
NS=day01

# ---------------------------------------------------------------- Q1
begin_q Q1 10 "HPA CPU"
check "Deployment web-app: replicas 2, nginx:alpine" \
  '[ "$(jp $NS deploy web-app .spec.replicas)" = 2 ] && [ "$(jp $NS deploy web-app ".spec.template.spec.containers[0].image")" = nginx:alpine ]'
check "CPU request 100m / limit 500m" \
  '[ "$(jp $NS deploy web-app ".spec.template.spec.containers[0].resources.requests.cpu")" = 100m ] && [ "$(jp $NS deploy web-app ".spec.template.spec.containers[0].resources.limits.cpu")" = 500m ]'
check "HPA web-hpa → web-app, min 2 / max 8" \
  '[ "$(jp $NS hpa web-hpa .spec.scaleTargetRef.name)" = web-app ] && [ "$(jp $NS hpa web-hpa .spec.minReplicas)" = 2 ] && [ "$(jp $NS hpa web-hpa .spec.maxReplicas)" = 8 ]'
check "CPU 목표 60%" \
  '[ "$(jp $NS hpa web-hpa ".spec.metrics[?(@.resource.name==\"cpu\")].resource.target.averageUtilization")" = 60 ]'
check "CPU metric 수집 중 (TARGETS가 unknown 아님)" \
  '[ -n "$(jp $NS hpa web-hpa ".status.currentMetrics[?(@.resource.name==\"cpu\")].resource.current.averageUtilization")" ]'

# ---------------------------------------------------------------- Q2
begin_q Q2 10 "HPA Memory"
check "Deployment memory-app: replicas 2, nginx:alpine" \
  '[ "$(jp $NS deploy memory-app .spec.replicas)" = 2 ] && [ "$(jp $NS deploy memory-app ".spec.template.spec.containers[0].image")" = nginx:alpine ]'
check "Memory request 64Mi / limit 256Mi" \
  '[ "$(jp $NS deploy memory-app ".spec.template.spec.containers[0].resources.requests.memory")" = 64Mi ] && [ "$(jp $NS deploy memory-app ".spec.template.spec.containers[0].resources.limits.memory")" = 256Mi ]'
check "HPA memory-hpa → memory-app, min 2 / max 5" \
  '[ "$(jp $NS hpa memory-hpa .spec.scaleTargetRef.name)" = memory-app ] && [ "$(jp $NS hpa memory-hpa .spec.minReplicas)" = 2 ] && [ "$(jp $NS hpa memory-hpa .spec.maxReplicas)" = 5 ]'
check "Memory 목표 70%" \
  '[ "$(jp $NS hpa memory-hpa ".spec.metrics[?(@.resource.name==\"memory\")].resource.target.averageUtilization")" = 70 ]'

# ---------------------------------------------------------------- Q3
begin_q Q3 15 "HPA Behavior"
check "scaleUp: Percent 100 / 60초" \
  '[ "$(jp $NS hpa web-hpa ".spec.behavior.scaleUp.policies[?(@.type==\"Percent\")].value")" = 100 ] && [ "$(jp $NS hpa web-hpa ".spec.behavior.scaleUp.policies[?(@.type==\"Percent\")].periodSeconds")" = 60 ]'
check "scaleUp stabilization 0초" \
  '[ "$(jp $NS hpa web-hpa .spec.behavior.scaleUp.stabilizationWindowSeconds)" = 0 ]'
check "scaleDown: Pods 1 / 60초" \
  '[ "$(jp $NS hpa web-hpa ".spec.behavior.scaleDown.policies[?(@.type==\"Pods\")].value")" = 1 ] && [ "$(jp $NS hpa web-hpa ".spec.behavior.scaleDown.policies[?(@.type==\"Pods\")].periodSeconds")" = 60 ]'
check "scaleDown stabilization 300초" \
  '[ "$(jp $NS hpa web-hpa .spec.behavior.scaleDown.stabilizationWindowSeconds)" = 300 ]'
check "기존 min 2 / max 8 / CPU 60% 유지" \
  '[ "$(jp $NS hpa web-hpa .spec.minReplicas)" = 2 ] && [ "$(jp $NS hpa web-hpa .spec.maxReplicas)" = 8 ] && [ "$(jp $NS hpa web-hpa ".spec.metrics[0].resource.target.averageUtilization")" = 60 ]'

# ---------------------------------------------------------------- Q4
begin_q Q4 5 "PriorityClass"
check "production-critical: value 100000, globalDefault false" \
  '[ "$(jp - pc production-critical .value)" = 100000 ] && [ "$(jp - pc production-critical .globalDefault)" != true ]'
check "description 일치, 선점 정책 기본값(PreemptLowerPriority)" \
  '[ "$(jp - pc production-critical .description)" = "Priority for production workloads" ] && [ "$(jp - pc production-critical .preemptionPolicy)" != Never ]'
check "critical-web: Pod template에 priorityClassName 적용" \
  '[ "$(jp $NS deploy critical-web .spec.template.spec.priorityClassName)" = production-critical ]'
check "critical-web Pod 2개 Ready, priority 모두 100000" \
  '[ "$(ready_pods $NS app=critical-web)" -ge 2 ] && [ -z "$(kubectl -n $NS get pod -l app=critical-web -o jsonpath="{.items[*].spec.priority}" | tr " " "\n" | grep -v "^100000$")" ]'

# ---------------------------------------------------------------- Q5
begin_q Q5 10 "Non-preempting PriorityClass"
check "batch-priority: value 50000, preemptionPolicy Never" \
  '[ "$(jp - pc batch-priority .value)" = 50000 ] && [ "$(jp - pc batch-priority .preemptionPolicy)" = Never ] && [ "$(jp - pc batch-priority .globalDefault)" != true ]'
check "batch-worker: busybox:1.36, sleep 3600" \
  '[ "$(jp $NS pod batch-worker ".spec.containers[0].image")" = busybox:1.36 ] && kubectl -n $NS get pod batch-worker -o jsonpath="{.spec.containers[0].command} {.spec.containers[0].args}" | grep -q 3600'
check "batch-worker: priority 50000, Running" \
  '[ "$(jp $NS pod batch-worker .spec.priority)" = 50000 ] && [ "$(jp $NS pod batch-worker .status.phase)" = Running ]'

# ---------------------------------------------------------------- Q6
begin_q Q6 10 "Node Affinity"
check "worker-01($WORKER01) disk=ssd, worker-02($WORKER02) disk=hdd" \
  '[ "$(jp - node $WORKER01 .metadata.labels.disk)" = ssd ] && [ "$(jp - node $WORKER02 .metadata.labels.disk)" = hdd ]'
check "storage-app: required nodeAffinity disk In [ssd]" \
  'kubectl -n $NS get deploy storage-app -o jsonpath="{.spec.template.spec.affinity.nodeAffinity.requiredDuringSchedulingIgnoredDuringExecution}" | grep -q "\"disk\"" && kubectl -n $NS get deploy storage-app -o jsonpath="{.spec.template.spec.affinity.nodeAffinity.requiredDuringSchedulingIgnoredDuringExecution}" | grep -q "ssd"'
check "nodeSelector 미사용" \
  '[ -z "$(jp $NS deploy storage-app .spec.template.spec.nodeSelector)" ] && exists $NS deploy storage-app'
check "Pod 2개 Ready, 모두 $WORKER01 에 배치" \
  '[ "$(ready_pods $NS app=storage-app)" -ge 2 ] && [ -z "$(kubectl -n $NS get pod -l app=storage-app -o jsonpath="{.items[*].spec.nodeName}" | tr " " "\n" | grep -v "^$WORKER01$")" ]'

# ---------------------------------------------------------------- Q7
begin_q Q7 10 "Taint & Toleration"
check "worker-02($WORKER02)에 dedicated=database:NoSchedule" \
  'kubectl get node $WORKER02 -o jsonpath="{range .spec.taints[*]}{.key}={.value}:{.effect}{\"\n\"}{end}" | grep -qx "dedicated=database:NoSchedule"'
check "database-app: redis:7-alpine, toleration 있음" \
  '[ "$(jp $NS pod database-app ".spec.containers[0].image")" = redis:7-alpine ] && [ "$(jp $NS pod database-app ".spec.tolerations[?(@.key==\"dedicated\")].effect")" = NoSchedule ]'
check "database-app: $WORKER02 에서 Running" \
  '[ "$(jp $NS pod database-app .spec.nodeName)" = "$WORKER02" ] && [ "$(jp $NS pod database-app .status.phase)" = Running ]'
check "worker-02 고정 수단 사용 (nodeSelector/nodeAffinity, nodeName 아님)" \
  'kubectl -n $NS get pod database-app -o jsonpath="{.spec.nodeSelector}{.spec.affinity.nodeAffinity}" | grep -q .'

# ---------------------------------------------------------------- Q8
begin_q Q8 10 "Pod Anti-Affinity"
check "ha-web: replicas 2, label app=ha-web" \
  '[ "$(jp $NS deploy ha-web .spec.replicas)" = 2 ] && [ "$(jp $NS deploy ha-web .spec.template.metadata.labels.app)" = ha-web ]'
check "required podAntiAffinity, topologyKey kubernetes.io/hostname" \
  '[ "$(jp $NS deploy ha-web ".spec.template.spec.affinity.podAntiAffinity.requiredDuringSchedulingIgnoredDuringExecution[0].topologyKey")" = kubernetes.io/hostname ]'
check "Pod 2개 Ready, 서로 다른 노드" \
  '[ "$(ready_pods $NS app=ha-web)" -ge 2 ] && [ "$(kubectl -n $NS get pod -l app=ha-web -o jsonpath="{.items[*].spec.nodeName}" | tr " " "\n" | sort -u | grep -c .)" -ge 2 ]'
check "Q7 taint 유지" \
  'kubectl get node $WORKER02 -o jsonpath="{.spec.taints[*].key}" | grep -qw dedicated'

# ---------------------------------------------------------------- Q9
begin_q Q9 10 "PodDisruptionBudget"
check "backend: replicas 3 Ready" \
  '[ "$(ready_pods $NS app=backend)" -ge 3 ]'
check "backend-pdb: minAvailable 2, selector app=backend" \
  '[ "$(jp $NS pdb backend-pdb .spec.minAvailable)" = 2 ] && [ "$(jp $NS pdb backend-pdb .spec.selector.matchLabels.app)" = backend ]'
check "PDB가 backend Pod 3개만 대상, 허용 중단 1" \
  '[ "$(jp $NS pdb backend-pdb .status.expectedPods)" = 3 ] && [ "$(jp $NS pdb backend-pdb .status.disruptionsAllowed)" = 1 ]'

# ---------------------------------------------------------------- Q10
begin_q Q10 10 "Sidecar Container"
check "logging-app: app 컨테이너 busybox:1.36 Running" \
  '[ "$(jp $NS pod logging-app ".spec.containers[?(@.name==\"app\")].image")" = busybox:1.36 ] && [ "$(jp $NS pod logging-app .status.phase)" = Running ]'
check "log-agent 컨테이너 존재 (sidecar)" \
  'kubectl -n $NS get pod logging-app -o jsonpath="{.spec.containers[*].name} {.spec.initContainers[*].name}" | grep -qw log-agent'
check "emptyDir 볼륨을 두 컨테이너가 공유" \
  'V=$(jp $NS pod logging-app ".spec.volumes[?(@.emptyDir)].name"); [ -n "$V" ] && kubectl -n $NS get pod logging-app -o jsonpath="{.spec.containers[?(@.name==\"app\")].volumeMounts[*].name}" | grep -qw "$V" && kubectl -n $NS get pod logging-app -o jsonpath="{.spec.containers[?(@.name==\"log-agent\")].volumeMounts[*].name} {.spec.initContainers[?(@.name==\"log-agent\")].volumeMounts[*].name}" | grep -qw "$V"'
check "kubectl logs -c log-agent 에 시간이 출력됨" \
  'kubectl -n $NS logs logging-app -c log-agent --tail=5 | grep -qE "[0-9]{2}:[0-9]{2}:[0-9]{2}"'

finish
