#!/usr/bin/env bash
# Day 5 채점: bash verify.sh q번호   (문제마다 따로 채점)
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
Q=$(echo "${1:-$(state_get day05 active)}" | tr '[:upper:]' '[:lower:]')
[ -z "$Q" ] && die "채점할 문제를 지정하세요: bash day05/verify.sh q1"
parse_only "$Q"
MAN=/etc/kubernetes/manifests
CP_NODE=$(hostname)
W=$(kubectl get nodes -l '!node-role.kubernetes.io/control-plane' -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
W=${W:-$(state_get day05 q8-node)}; W=${W:-node01}

begin_q Q1 15 "Worker Node"
check "$W Ready" 'node_ready $W'
check "kubelet active + enabled (재부팅 후에도 유지)" \
  'on_node $W "systemctl is-active kubelet && systemctl is-enabled kubelet"'
check "새 Pod가 $W 에서 Running" 'test_pod q1-check $W'

begin_q Q2 10 "Container Runtime"
check "containerd active" 'on_node $W "systemctl is-active containerd"'
check "$W Ready" 'node_ready $W'
check "새 Pod가 $W 에서 Running" 'test_pod q2-check $W'

begin_q Q3 20 "Control Plane"
check "kubectl 정상 동작" 'kubectl get --raw=/readyz'
check "apiserver의 etcd 연결 설정 정상(2379)" 'grep -q -- "--etcd-servers=https://127.0.0.1:2379" $MAN/kube-apiserver.yaml'
check "모든 노드 Ready" 'all_nodes_ready'
check "기존 클러스터 데이터 유지" 'marker_ok day05 "$(state_get day05 marker)"'
check "kube-system 주요 컴포넌트 Ready" \
  'static_ready kube-apiserver && static_ready etcd && static_ready kube-scheduler && static_ready kube-controller-manager'

begin_q Q4 15 "Scheduling"
check "kube-scheduler Ready" 'static_ready kube-scheduler'
check "nodeName 없이 만든 Pod가 자동 스케줄링됨" 'test_pod q4-check'

begin_q Q5 10 "Controller"
check "kube-controller-manager Ready" 'static_ready kube-controller-manager'
check "새 Deployment(replicas 3)의 Pod 3개 생성" \
  'ensure_ns cka-verify; kubectl -n cka-verify delete deploy q5-check --ignore-not-found >/dev/null; kubectl -n cka-verify create deploy q5-check --image=nginx:alpine --replicas=3 >/dev/null && kubectl -n cka-verify rollout status deploy/q5-check --timeout=120s; R=$?; kubectl -n cka-verify delete deploy q5-check --wait=false >/dev/null; [ $R = 0 ]'

begin_q Q6 15 "Cluster DNS"
check "kube-dns ClusterIP 유지" \
  'same "$(jp kube-system svc kube-dns .spec.clusterIP)" "$(state_get day05 dns-ip)"'
check "CoreDNS Pod Ready, kube-dns Endpoint 있음" \
  '[ "$(ready_pods kube-system k8s-app=kube-dns)" -ge 1 ] && [ -n "$(jp kube-system endpoints kube-dns ".subsets[*].addresses[*].ip")" ]'
check "Service 이름·FQDN 조회 성공" \
  'ensure_ns cka-verify; run_in_probe cka-verify "nslookup kubernetes.default && nslookup kubernetes.default.svc.cluster.local" | grep -c "^Name:" | grep -q 2'

begin_q Q7 5 "Node Maintenance"
check "$W 스케줄 가능 상태로 복귀 (uncordon)" '[ -z "$(jp - node $W .spec.unschedulable)" ] && exists - node $W'
check "maint-app 4개 Ready" '[ "$(jp day05 deploy maint-app .status.readyReplicas)" = 4 ]'
check "drain으로 Pod가 재배치됨 (새로 만들어진 Pod 존재)" \
  'S=$(state_get day05 q7-start); for t in $(kubectl -n day05 get pod -l app=maint-app -o jsonpath="{.items[*].metadata.creationTimestamp}"); do [ "$(date -d "$t" +%s)" -gt "$S" ] && exit_ok=1; done; [ "${exit_ok:-0}" = 1 ]'
check "DaemonSet node-agent 모든 노드에서 Ready" \
  '[ "$(jp day05 ds node-agent .status.numberReady)" = "$(kubectl get nodes --no-headers | grep -c .)" ]'

begin_q Q8 10 "Worker Node Join"
check "$W 클러스터 가입, Ready" 'node_ready $W'
check "새 Pod가 $W 에서 Running" 'test_pod q8-check $W'
check "Control Plane 정상" 'node_ready $CP_NODE && static_ready kube-apiserver'

finish
if [ "$CKA_SCORE" = "$CKA_MAX" ] && [ "$CKA_MAX" -gt 0 ] && [ "$(state_get day05 active)" = "$Q" ]; then
  state_set day05 active ""; info "만점이라 $Q 장애를 해결 완료로 표시했습니다. 다음 문제를 주입하세요."
fi
