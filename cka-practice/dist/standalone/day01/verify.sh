#!/usr/bin/env bash
# Day 1 채점: bash verify.sh [q번호]
case "${BASH_VERSION:-}:${SHELLOPTS:-}" in :*|*posix*) exec bash "$0" "$@";; esac   # sh로 실행해도 bash로 다시 실행
# ---------------- lib/common.sh (내장) ----------------
# =====================================================================
# cka-practice 공통 라이브러리
#   모든 dayNN/setup.sh, verify.sh, cleanup.sh 가 source 합니다.
#   대상 환경: Killercoda Kubernetes playground (controlplane + node01, root)
# =====================================================================

CKA_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CKA_ROOT="$(dirname "$CKA_LIB_DIR")"
CKA_STATE_DIR="${HOME}/.cka-state"
mkdir -p "$CKA_STATE_DIR"

GATEWAY_API_VERSION="${GATEWAY_API_VERSION:-v1.5.1}"
PROBE_IMAGE="busybox:1.36"

# ---------------------------------------------------------------------
# 출력
# ---------------------------------------------------------------------
step() { printf '\n\033[1;34m=== %s ===\033[0m\n' "$*"; }
info() { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m[OK]\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m[WARN]\033[0m %s\n' "$*"; CKA_WARNINGS+=("$*"); }
die()  { printf '  \033[31m[ERROR]\033[0m %s\n' "$*"; exit 1; }
CKA_WARNINGS=()

print_warnings() {
  if [ ${#CKA_WARNINGS[@]} -gt 0 ]; then
    step "경고 목록"
    for w in "${CKA_WARNINGS[@]}"; do info "- $w"; done
  fi
}

# ---------------------------------------------------------------------
# 클러스터 / 노드
# ---------------------------------------------------------------------
require_cluster() {
  kubectl get nodes >/dev/null 2>&1 || die "kubectl로 클러스터에 접근할 수 없습니다. playground가 준비된 뒤 다시 실행하세요."
}

# CP_NODE, WORKER01, WORKER02, NODE_IP 를 설정합니다.
# Killercoda처럼 worker가 1대면 worker-02 역할은 control-plane이 맡습니다.
detect_nodes() {
  CP_NODE=$(kubectl get nodes -l node-role.kubernetes.io/control-plane -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
  local workers
  workers=$(kubectl get nodes -l '!node-role.kubernetes.io/control-plane' -o jsonpath='{range .items[*]}{.metadata.name}{" "}{end}' 2>/dev/null)
  # shellcheck disable=SC2206
  local arr=($workers)
  WORKER01="${arr[0]:-$CP_NODE}"
  WORKER02="${arr[1]:-$CP_NODE}"
  NODE_IP=$(kubectl get node "$CP_NODE" -o jsonpath='{.status.addresses[?(@.type=="InternalIP")].address}' 2>/dev/null)
  export CP_NODE WORKER01 WORKER02 NODE_IP
}

# control-plane에도 일반 Pod가 배치되도록 taint 제거 (노드 2대를 worker처럼 사용)
untaint_cp() {
  kubectl taint nodes "$CP_NODE" node-role.kubernetes.io/control-plane:NoSchedule- >/dev/null 2>&1 || true
}

print_node_map() {
  step "노드 매핑 (문제의 이름 → 이 환경의 노드)"
  info "worker-01 → ${WORKER01}"
  info "worker-02 → ${WORKER02}"
  info "control-plane → ${CP_NODE}  (노드 IP: ${NODE_IP})"
}

# 노드에서 명령 실행: 현재 호스트면 로컬, 아니면 ssh
on_node() {
  local node="$1"; shift
  if [ "$node" = "$(hostname)" ]; then
    bash -c "$*"
  else
    ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 -o LogLevel=ERROR "$node" "$*"
  fi
}

# ---------------------------------------------------------------------
# 상태 저장 (setup 시점의 값을 verify에서 비교할 때 사용)
# ---------------------------------------------------------------------
state_set() { mkdir -p "$CKA_STATE_DIR/$1"; printf '%s' "$3" > "$CKA_STATE_DIR/$1/$2"; }
state_get() { cat "$CKA_STATE_DIR/$1/$2" 2>/dev/null; }
state_clear() { rm -rf "${CKA_STATE_DIR:?}/$1"; }

# ---------------------------------------------------------------------
# 리소스 헬퍼
# ---------------------------------------------------------------------
ensure_ns() { for ns in "$@"; do kubectl create namespace "$ns" --dry-run=client -o yaml | kubectl apply -f - >/dev/null; done; }

delete_ns() { kubectl delete namespace "$@" --ignore-not-found --wait=true >/dev/null 2>&1 || true; }

wait_deploy() { # ns name [timeout]
  kubectl -n "$1" rollout status deploy/"$2" --timeout="${3:-120s}" >/dev/null 2>&1
}

# jp <ns|-> <kind> <name> <jsonpath-without-braces>
jp() {
  local ns="$1" kind="$2" name="$3" path="$4"
  if [ "$ns" = "-" ]; then
    kubectl get "$kind" "$name" -o jsonpath="{$path}" 2>/dev/null
  else
    kubectl -n "$ns" get "$kind" "$name" -o jsonpath="{$path}" 2>/dev/null
  fi
}

# 두 값이 비어 있지 않고 같을 때만 성공 (리소스가 없을 때 "유지" 항목이 통과하지 않도록)
same() { [ -n "$1" ] && [ "$1" = "$2" ]; }

exists() { # ns|- kind name
  if [ "$1" = "-" ]; then kubectl get "$2" "$3" >/dev/null 2>&1; else kubectl -n "$1" get "$2" "$3" >/dev/null 2>&1; fi
}

ready_pods() { # ns selector → Ready인 Pod 수
  kubectl -n "$1" get pods -l "$2" -o jsonpath='{range .items[*]}{.status.conditions[?(@.type=="Ready")].status}{"\n"}{end}' 2>/dev/null | grep -c True
}

# 일회용 busybox Pod에서 wget 실행 후 본문 출력
#   http_from <ns> <labels(k=v,k=v 또는 "")> <url>
http_from() {
  local ns="$1" labels="$2" url="$3" name="cka-probe-$RANDOM"
  local lflag=()
  [ -n "$labels" ] && lflag=(--labels="$labels")
  timeout 60 kubectl -n "$ns" run "$name" --image="$PROBE_IMAGE" --restart=Never --rm -i --quiet "${lflag[@]}" \
    --command -- wget -qO- -T 3 "$url" 2>/dev/null
}

# 일회용 busybox Pod에서 임의 명령 실행
run_in_probe() { # ns cmd...
  local ns="$1"; shift
  timeout 60 kubectl -n "$ns" run "cka-probe-$RANDOM" --image="$PROBE_IMAGE" --restart=Never --rm -i --quiet \
    --command -- sh -c "$*" 2>/dev/null
}

can_i() { # <sa-ns> <sa> <verb> <resource> <target: ns 이름 또는 -A>
  local sa_ns="$1" sa="$2" verb="$3" res="$4" target="$5"
  if [ "$target" = "-A" ]; then
    kubectl auth can-i "$verb" "$res" -A --as="system:serviceaccount:${sa_ns}:${sa}" 2>/dev/null | grep -qx yes
  else
    kubectl auth can-i "$verb" "$res" -n "$target" --as="system:serviceaccount:${sa_ns}:${sa}" 2>/dev/null | grep -qx yes
  fi
}

restart_count() { # ns selector → 모든 컨테이너 재시작 횟수 합
  kubectl -n "$1" get pods -l "$2" -o jsonpath='{range .items[*]}{range .status.containerStatuses[*]}{.restartCount}{"\n"}{end}{end}' 2>/dev/null \
    | awk '{s+=$1} END {print s+0}'
}

# Gateway(NGINX Gateway Fabric)의 NodePort
gw_nodeport() { # ns gateway-name
  local svc
  svc=$(kubectl -n "$1" get svc -o name 2>/dev/null | grep "$2" | head -1)
  [ -n "$svc" ] && kubectl -n "$1" get "$svc" -o jsonpath='{.spec.ports[0].nodePort}' 2>/dev/null
}

# ---------------------------------------------------------------------
# 노드 / Control Plane 상태 확인 (장애 문제용)
# ---------------------------------------------------------------------
node_ready() { [ "$(kubectl get node "$1" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" = True ]; }

all_nodes_ready() { kubectl get nodes >/dev/null 2>&1 && [ -z "$(kubectl get nodes --no-headers 2>/dev/null | awk '$2!="Ready"')" ]; }

static_ready() { # component 이름 (kube-apiserver, etcd, kube-scheduler, kube-controller-manager)
  [ "$(kubectl -n kube-system get pod -l component="$1" -o jsonpath='{.items[0].status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)" = True ]
}

# 테스트 Pod를 띄워 Ready까지 기다린 뒤 삭제: test_pod <이름> [노드]
test_pod() {
  ensure_ns cka-verify
  kubectl -n cka-verify delete pod "$1" --ignore-not-found --wait=true >/dev/null 2>&1
  local ov=()
  [ -n "${2:-}" ] && ov=(--overrides="{\"spec\":{\"nodeSelector\":{\"kubernetes.io/hostname\":\"$2\"}}}")
  kubectl -n cka-verify run "$1" --image="$PROBE_IMAGE" --restart=Never "${ov[@]}" -- sleep 300 >/dev/null 2>&1
  kubectl -n cka-verify wait pod "$1" --for=condition=Ready --timeout=90s >/dev/null 2>&1
  local rc=$?
  kubectl -n cka-verify delete pod "$1" --wait=false >/dev/null 2>&1
  return $rc
}

# 클러스터 데이터 보존 확인용 표식 (etcd 장애 문제에서 사용)
marker_set() { kubectl -n default create configmap "cka-marker-$1" --from-literal=value="$2" --dry-run=client -o yaml | kubectl apply -f - >/dev/null; }
marker_ok() { [ "$(kubectl -n default get configmap "cka-marker-$1" -o jsonpath='{.data.value}' 2>/dev/null)" = "$2" ]; }

# ---------------------------------------------------------------------
# 애드온 설치
# ---------------------------------------------------------------------
ensure_helm() {
  if ! command -v helm >/dev/null 2>&1; then
    curl -fsSL https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash >/dev/null 2>&1
  fi
  command -v helm >/dev/null 2>&1 && ok "helm $(helm version --short 2>/dev/null)" || warn "helm 설치 실패"
}

install_metrics_server() {
  if kubectl -n kube-system get deploy metrics-server >/dev/null 2>&1; then
    ok "metrics-server 이미 설치됨"; return
  fi
  if kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml >/dev/null; then
    kubectl -n kube-system patch deploy metrics-server --type=json \
      -p '[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]' >/dev/null
    ok "metrics-server 설치 (kubectl top 은 1~2분 뒤부터 동작)"
  else
    warn "metrics-server 설치 실패"
  fi
}

remove_metrics_server() {
  kubectl delete -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml --ignore-not-found >/dev/null 2>&1 || true
}

check_np_cni() {
  local cni
  cni=$(kubectl get pods -A -o name 2>/dev/null | grep -oE 'calico|cilium|canal|weave|antrea|kube-router' | sort -u | tr '\n' ' ')
  if [ -n "$cni" ]; then ok "NetworkPolicy 지원 CNI: $cni"
  else warn "NetworkPolicy를 적용하는 CNI를 찾지 못했습니다. 차단 검증이 정확하지 않을 수 있습니다."; fi
}

install_gateway_api() {
  if kubectl apply --server-side --force-conflicts \
       -f "https://github.com/kubernetes-sigs/gateway-api/releases/download/${GATEWAY_API_VERSION}/standard-install.yaml" >/dev/null 2>&1; then
    ok "Gateway API CRD ${GATEWAY_API_VERSION}"
  else
    warn "Gateway API CRD 설치 실패"
  fi
  if helm status ngf -n nginx-gateway >/dev/null 2>&1; then ok "NGINX Gateway Fabric 이미 설치됨"; return; fi
  if helm upgrade --install ngf oci://ghcr.io/nginx/charts/nginx-gateway-fabric -n nginx-gateway --create-namespace \
       --set nginx.service.type=NodePort --wait --timeout 5m >/dev/null 2>&1; then
    ok "NGINX Gateway Fabric (GatewayClass 제공)"
  else
    warn "NGINX Gateway Fabric 설치 실패"
  fi
}

install_ingress_controller() {
  if helm status traefik -n traefik >/dev/null 2>&1; then ok "Traefik 이미 설치됨"; return; fi
  helm repo add traefik https://traefik.github.io/charts >/dev/null 2>&1
  helm repo update traefik >/dev/null 2>&1
  if helm upgrade --install traefik traefik/traefik -n traefik --create-namespace \
       --set service.type=NodePort --set providers.kubernetesGateway.enabled=false \
       --wait --timeout 5m >/dev/null 2>&1; then
    ok "Traefik (IngressClass 제공)"
  else
    warn "Traefik 설치 실패"
  fi
}

# 미리 존재하는 Gateway 생성: make_gateway <ns> <name>
make_gateway() {
  local ns="$1" name="$2" gwc
  gwc=$(kubectl get gatewayclass -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
  [ -z "$gwc" ] && { warn "GatewayClass가 없어 Gateway $ns/$name 을 만들지 못했습니다"; return; }
  ensure_ns "$ns"
  cat <<EOF | kubectl apply -f - >/dev/null
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: ${name}
  namespace: ${ns}
spec:
  gatewayClassName: ${gwc}
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces:
        from: All
EOF
  if kubectl -n "$ns" wait gateway/"$name" --for=condition=Programmed --timeout=180s >/dev/null 2>&1; then
    ok "Gateway $ns/$name (NodePort $(gw_nodeport "$ns" "$name"))"
  else
    warn "Gateway $ns/$name 이 Programmed 상태가 되지 않았습니다"
  fi
}

# http-echo Deployment + Service: echo_app <ns> <name> <text> [svc-port]
echo_app() {
  local ns="$1" name="$2" text="$3" port="${4:-80}"
  cat <<EOF | kubectl apply -f - >/dev/null
apiVersion: apps/v1
kind: Deployment
metadata:
  name: ${name}
  namespace: ${ns}
spec:
  replicas: 1
  selector:
    matchLabels:
      app: ${name}
  template:
    metadata:
      labels:
        app: ${name}
    spec:
      containers:
      - name: echo
        image: hashicorp/http-echo:1.0
        args: ["-text=${text}"]
        ports:
        - containerPort: 5678
---
apiVersion: v1
kind: Service
metadata:
  name: ${name}
  namespace: ${ns}
spec:
  selector:
    app: ${name}
  ports:
  - port: ${port}
    targetPort: 5678
EOF
}

# ---------------------------------------------------------------------
# 채점 프레임워크
#   begin_q <id> <배점> <제목>
#   check "<설명>" '<셸 조건식>'
#   finish   (마지막에 한 번)
#   점수 = 배점 × 통과한 항목 / 전체 항목 (내림)
# ---------------------------------------------------------------------
CKA_ONLY="${CKA_ONLY:-}"
_Q_ID="" _Q_PTS=0 _Q_TITLE="" _Q_PASS=0 _Q_TOTAL=0 _Q_SKIP=0
CKA_SCORE=0 CKA_MAX=0
CKA_ROWS=()

_close_q() {
  [ -z "$_Q_ID" ] && return
  if [ "$_Q_SKIP" = 1 ]; then _Q_ID=""; return; fi
  local got=0
  [ "$_Q_TOTAL" -gt 0 ] && got=$(( _Q_PTS * _Q_PASS / _Q_TOTAL ))
  CKA_SCORE=$(( CKA_SCORE + got )); CKA_MAX=$(( CKA_MAX + _Q_PTS ))
  CKA_ROWS+=("$(printf '%-5s %-28s %3s / %-3s (%s/%s)' "$_Q_ID" "$_Q_TITLE" "$got" "$_Q_PTS" "$_Q_PASS" "$_Q_TOTAL")")
  _Q_ID=""
}

begin_q() {
  _close_q
  _Q_ID="$1" _Q_PTS="$2" _Q_TITLE="$3" _Q_PASS=0 _Q_TOTAL=0 _Q_SKIP=0
  local lid; lid=$(echo "$1" | tr '[:upper:]' '[:lower:]')
  if [ -n "$CKA_ONLY" ] && [ "$CKA_ONLY" != "$lid" ]; then _Q_SKIP=1; return; fi
  printf '\n\033[1m[%s] %s (%s점)\033[0m\n' "$1" "$3" "$2"
}

check() {
  [ "$_Q_SKIP" = 1 ] && return
  local desc="$1" expr="$2"
  _Q_TOTAL=$(( _Q_TOTAL + 1 ))
  if eval "$expr" >/dev/null 2>&1; then
    _Q_PASS=$(( _Q_PASS + 1 )); printf '  \033[32mPASS\033[0m %s\n' "$desc"
  else
    printf '  \033[31mFAIL\033[0m %s\n' "$desc"
  fi
}

# 채점 대상이 아닌 수동 확인 안내
manual() { [ "$_Q_SKIP" = 1 ] && return; printf '  \033[36mINFO\033[0m %s\n' "$1"; }

skipping() { [ "$_Q_SKIP" = 1 ]; }

finish() {
  _close_q
  step "채점 결과"
  for r in "${CKA_ROWS[@]}"; do info "$r"; done
  info "----------------------------------------------"
  info "$(printf '합계 %s / %s' "$CKA_SCORE" "$CKA_MAX")"
}

# verify.sh 인자 처리: `bash verify.sh q3` → Q3만 채점
parse_only() { CKA_ONLY=$(echo "${1:-}" | tr '[:upper:]' '[:lower:]'); }
# ---------------- lib/common.sh 끝 ----------------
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
