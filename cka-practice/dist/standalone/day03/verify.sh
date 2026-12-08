#!/usr/bin/env bash
# Day 3 채점: bash verify.sh [q번호]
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
NS=day03
SA_DEV="system:serviceaccount:day03:developer"

# ---------------------------------------------------------------- Q1
begin_q Q1 10 "PV/PVC"
check "app-pv: 2Gi, RWO, Retain, manual, hostPath /mnt/cka/app-data" \
  '[ "$(jp - pv app-pv .spec.capacity.storage)" = 2Gi ] && [ "$(jp - pv app-pv ".spec.accessModes[0]")" = ReadWriteOnce ] && [ "$(jp - pv app-pv .spec.persistentVolumeReclaimPolicy)" = Retain ] && [ "$(jp - pv app-pv .spec.storageClassName)" = manual ] && [ "$(jp - pv app-pv .spec.hostPath.path)" = /mnt/cka/app-data ]'
check "app-pvc: 1Gi 요청, app-pv에 Bound" \
  '[ "$(jp $NS pvc app-pvc .spec.resources.requests.storage)" = 1Gi ] && [ "$(jp $NS pvc app-pvc .status.phase)" = Bound ] && [ "$(jp $NS pvc app-pvc .spec.volumeName)" = app-pv ]'
check "app-pod: $WORKER01 에서 Running, app-pvc를 /data에 마운트" \
  '[ "$(jp $NS pod app-pod .spec.nodeName)" = "$WORKER01" ] && [ "$(jp $NS pod app-pod .status.phase)" = Running ] && V=$(jp $NS pod app-pod ".spec.volumes[?(@.persistentVolumeClaim.claimName==\"app-pvc\")].name") && [ "$(jp $NS pod app-pod ".spec.containers[0].volumeMounts[?(@.name==\"$V\")].mountPath")" = /data ]'
check "/data/hello.txt = persist, Pod보다 먼저 만들어짐(재생성 확인)" \
  '[ "$(kubectl -n $NS exec app-pod -- cat /data/hello.txt | tr -d "[:space:]")" = persist ] && F=$(kubectl -n $NS exec app-pod -- stat -c %Y /data/hello.txt) && P=$(date -d "$(jp $NS pod app-pod .metadata.creationTimestamp)" +%s) && [ "$F" -lt "$P" ]'

# ---------------------------------------------------------------- Q2
begin_q Q2 15 "Local PersistentVolume"
check "local-storage: no-provisioner, WaitForFirstConsumer" \
  '[ "$(jp - sc local-storage .provisioner)" = kubernetes.io/no-provisioner ] && [ "$(jp - sc local-storage .volumeBindingMode)" = WaitForFirstConsumer ]'
check "local-pv: 5Gi, RWO, local /mnt/local-storage" \
  '[ "$(jp - pv local-pv .spec.capacity.storage)" = 5Gi ] && [ "$(jp - pv local-pv ".spec.accessModes[0]")" = ReadWriteOnce ] && [ "$(jp - pv local-pv .spec.local.path)" = /mnt/local-storage ] && [ "$(jp - pv local-pv .spec.storageClassName)" = local-storage ]'
check "local-pv nodeAffinity → $WORKER01" \
  'jp - pv local-pv ".spec.nodeAffinity.required.nodeSelectorTerms[*].matchExpressions[*].values[*]" | grep -qw "$WORKER01"'
check "local-pvc: 2Gi, local-pv에 Bound" \
  '[ "$(jp $NS pvc local-pvc .spec.resources.requests.storage)" = 2Gi ] && [ "$(jp $NS pvc local-pvc .spec.volumeName)" = local-pv ] && [ "$(jp $NS pvc local-pvc .status.phase)" = Bound ]'
check "local-app: $WORKER01 에서 Running, /data 마운트" \
  '[ "$(jp $NS pod local-app .spec.nodeName)" = "$WORKER01" ] && [ "$(jp $NS pod local-app .status.phase)" = Running ] && jp $NS pod local-app ".spec.containers[0].volumeMounts[*].mountPath" | grep -qw /data'

# ---------------------------------------------------------------- Q3
begin_q Q3 10 "PVC Expansion"
check "expand-pvc: 확장 가능한 StorageClass 사용" \
  'SC=$(jp $NS pvc expand-pvc .spec.storageClassName) && [ "$(jp - sc "$SC" .allowVolumeExpansion)" = true ]'
check "expand-pvc: 요청 2Gi, 실제 용량 2Gi" \
  '[ "$(jp $NS pvc expand-pvc .spec.resources.requests.storage)" = 2Gi ] && [ "$(jp $NS pvc expand-pvc .status.capacity.storage)" = 2Gi ]'
check "expand-app 안의 /data 파일시스템이 1.5GB 이상" \
  '[ "$(kubectl -n $NS exec expand-app -- df -k /data | awk "NR==2{print \$2}")" -gt 1500000 ]'
check "/data/keep.txt 유지" \
  'kubectl -n $NS exec expand-app -- test -f /data/keep.txt'

# ---------------------------------------------------------------- Q4
begin_q Q4 10 "RBAC Role"
check "SA developer, Role pod-reader, RoleBinding developer-pod-reader" \
  'exists $NS sa developer && exists $NS role pod-reader && [ "$(jp $NS rolebinding developer-pod-reader ".subjects[0].name")" = developer ]'
check "day03 Pod get/list/watch 가능" \
  'can_i day03 developer get pods day03 && can_i day03 developer list pods day03 && can_i day03 developer watch pods day03'
check "day03 Pod 로그 get 가능" \
  'can_i day03 developer get pods/log day03'
check "Pod create/update/delete 불가" \
  'exists $NS sa developer && ! can_i day03 developer create pods day03 && ! can_i day03 developer update pods day03 && ! can_i day03 developer delete pods day03'
check "다른 namespace(default) Pod 조회 불가" \
  'exists $NS sa developer && ! can_i day03 developer list pods default'

# ---------------------------------------------------------------- Q5
begin_q Q5 10 "RBAC ClusterRole"
check "SA monitoring-sa, ClusterRole/Binding 이름" \
  'exists $NS sa monitoring-sa && exists - clusterrole monitoring-reader && [ "$(jp - clusterrolebinding monitoring-reader-binding ".subjects[0].name")" = monitoring-sa ]'
check "모든 namespace Pod get/list/watch" \
  'can_i day03 monitoring-sa list pods -A && can_i day03 monitoring-sa watch pods -A && can_i day03 monitoring-sa get pods kube-system'
check "Node get/list/watch" \
  'can_i day03 monitoring-sa list nodes -A && can_i day03 monitoring-sa get nodes -A && can_i day03 monitoring-sa watch nodes -A'
check "Deployment get/list/watch" \
  'can_i day03 monitoring-sa list deployments.apps -A && can_i day03 monitoring-sa get deployments.apps default'
check "create/delete 불가" \
  'exists $NS sa monitoring-sa && ! can_i day03 monitoring-sa create pods default && ! can_i day03 monitoring-sa delete deployments.apps default && ! can_i day03 monitoring-sa delete nodes -A'

# ---------------------------------------------------------------- Q6
begin_q Q6 10 "Helm Install"
check "repo metrics-server 등록" \
  'helm repo list 2>/dev/null | grep -q "kubernetes-sigs.github.io/metrics-server"'
check "release metrics (monitoring) deployed" \
  'helm status metrics -n monitoring 2>/dev/null | grep -q "STATUS: deployed"'
check "/tmp/metrics-values.yaml = chart 기본 values" \
  'grep -q "^replicas:" /tmp/metrics-values.yaml && grep -q "^image:" /tmp/metrics-values.yaml'
check "metrics-server Pod Ready, kubectl top nodes 동작" \
  '[ "$(ready_pods monitoring app.kubernetes.io/instance=metrics)" -ge 1 ] && kubectl top nodes'

# ---------------------------------------------------------------- Q7
begin_q Q7 10 "Helm Upgrade/Rollback"
check "revision 3개 이상, 마지막이 rollback" \
  '[ "$(helm history metrics -n monitoring 2>/dev/null | tail -n +2 | grep -c .)" -ge 3 ] && helm history metrics -n monitoring 2>/dev/null | tail -1 | grep -qi "rollback"'
check "최종 replicas 1" \
  '[ "$(kubectl -n monitoring get deploy -l app.kubernetes.io/instance=metrics -o jsonpath="{.items[0].spec.replicas}")" = 1 ]'
check "/tmp/helm-history.txt 에 rollback 이력" \
  'grep -q REVISION /tmp/helm-history.txt && grep -qi "rollback" /tmp/helm-history.txt'

# ---------------------------------------------------------------- Q8
begin_q Q8 10 "Kustomize"
K=/opt/cka/kustomize
check "디렉터리 구조" \
  'ls $K/base/deployment.yaml $K/base/service.yaml $K/base/kustomization.yaml $K/overlays/dev/kustomization.yaml $K/overlays/prod/kustomization.yaml'
check "base 그대로 (replicas 1, nginx:1.27-alpine, namespace/prefix 없음)" \
  'grep -q "replicas: 1" $K/base/deployment.yaml && grep -q "nginx:1.27-alpine" $K/base/deployment.yaml && ! grep -qE "namespace:|namePrefix" $K/base/*.yaml'
check "dev: dev-web replicas 1 Ready, Service dev-web" \
  '[ "$(jp dev deploy dev-web .status.readyReplicas)" = 1 ] && [ "$(jp dev deploy dev-web ".spec.template.spec.containers[0].image")" = nginx:1.27-alpine ] && exists dev svc dev-web'
check "prod: prod-web replicas 3 Ready, Service prod-web" \
  '[ "$(jp prod deploy prod-web .status.readyReplicas)" = 3 ] && exists prod svc prod-web'

# ---------------------------------------------------------------- Q9
begin_q Q9 10 "CRD"
CRD=backups.exam.example.com
check "CRD: group/kind/plural/Namespaced" \
  '[ "$(jp - crd $CRD .spec.group)" = exam.example.com ] && [ "$(jp - crd $CRD .spec.names.kind)" = Backup ] && [ "$(jp - crd $CRD .spec.names.plural)" = backups ] && [ "$(jp - crd $CRD .spec.scope)" = Namespaced ]'
check "스키마 타입: schedule string / retentionDays integer / enabled boolean" \
  'S=".spec.versions[?(@.name==\"v1\")].schema.openAPIV3Schema.properties.spec.properties"; [ "$(jp - crd $CRD "$S.schedule.type")" = string ] && [ "$(jp - crd $CRD "$S.retentionDays.type")" = integer ] && [ "$(jp - crd $CRD "$S.enabled.type")" = boolean ]'
check "필수 필드: schedule, retentionDays (enabled 제외)" \
  'R=$(jp - crd $CRD ".spec.versions[?(@.name==\"v1\")].schema.openAPIV3Schema.properties.spec.required[*]"); echo "$R" | grep -qw schedule && echo "$R" | grep -qw retentionDays && ! echo "$R" | grep -qw enabled'
check "daily-backup 값 일치" \
  '[ "$(jp $NS backups.exam.example.com daily-backup .spec.schedule)" = "0 2 * * *" ] && [ "$(jp $NS backups.exam.example.com daily-backup .spec.retentionDays)" = 7 ] && [ "$(jp $NS backups.exam.example.com daily-backup .spec.enabled)" = true ]'
check "retentionDays 없는 Backup은 거부됨" \
  'exists - crd $CRD && ! printf "apiVersion: exam.example.com/v1\nkind: Backup\nmetadata:\n  name: cka-invalid\n  namespace: day03\nspec:\n  schedule: \"* * * * *\"\n" | kubectl apply --dry-run=server -f -'

# ---------------------------------------------------------------- Q10
begin_q Q10 5 "Certificate"
check "/tmp/cert-expiration.txt (controlplane)에 인증서 만료 정보" \
  'on_node "$CP_NODE" "grep -q apiserver /tmp/cert-expiration.txt && grep -qi \"CERTIFICATE AUTHORITY\" /tmp/cert-expiration.txt"'

finish
