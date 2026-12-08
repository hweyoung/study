#!/usr/bin/env bash
# Day 5 장애 주입 — 문제마다 따로 주입합니다.
#   bash setup.sh q1      Q1 장애 주입
#   bash setup.sh status  현재 주입된 장애 확인
# 한 번에 하나만 주입할 수 있습니다. 다음 문제로 넘어가기 전에 직접 고치거나 cleanup.sh로 되돌리세요.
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

Q=$(echo "${1:-}" | tr '[:upper:]' '[:lower:]')
ACTIVE=$(state_get day05 active)
BK=/root/.cka-backup/day05
MAN=/etc/kubernetes/manifests

if [ -z "$Q" ] || [ "$Q" = status ]; then
  echo "사용법: bash day05/setup.sh q1 ~ q8"
  echo "현재 주입된 장애: ${ACTIVE:-없음}"
  exit 0
fi
if [ -n "$ACTIVE" ] && [ "$ACTIVE" != "$Q" ]; then
  die "$ACTIVE 장애가 아직 남아 있습니다. 먼저 'bash day05/verify.sh $ACTIVE'로 확인하거나 'bash day05/cleanup.sh'로 되돌리세요."
fi

require_cluster
detect_nodes
untaint_cp
[ "$WORKER01" = "$CP_NODE" ] && die "worker 노드가 없어 Day 5를 진행할 수 없습니다."
on_node "$CP_NODE" "mkdir -p $BK"
on_node "$WORKER01" "mkdir -p $BK"

case "$Q" in
q1)
  step "Q1 장애 주입: $WORKER01"
  on_node "$WORKER01" "
    cp -n /etc/kubernetes/kubelet.conf $BK/kubelet.conf
    sed -i 's#\(server: https://[^:]*\):6443#\1:6444#' /etc/kubernetes/kubelet.conf
    systemctl disable --now kubelet >/dev/null 2>&1"
  info "1분 정도 뒤 $WORKER01 이 NotReady가 됩니다."
  ;;
q2)
  step "Q2 장애 주입: $WORKER01 컨테이너 런타임"
  on_node "$WORKER01" "
    if [ -f /etc/containerd/config.toml ]; then cp -n /etc/containerd/config.toml $BK/config.toml; else touch $BK/config.toml.absent; fi
    printf '\n# tuning\nmax_concurrent_downloads_cka = \n' >> /etc/containerd/config.toml
    systemctl restart containerd >/dev/null 2>&1 || true"
  info "1분 정도 뒤 $WORKER01 에서 새 컨테이너가 만들어지지 않습니다."
  ;;
q3)
  step "Q3 장애 주입: Control Plane"
  M=$RANDOM$RANDOM; marker_set day05 "$M"; state_set day05 marker "$M"
  on_node "$CP_NODE" "
    cp -n $MAN/kube-apiserver.yaml $BK/kube-apiserver.yaml
    sed -i 's#--etcd-servers=https://127.0.0.1:2379#--etcd-servers=https://127.0.0.1:2380#' $MAN/kube-apiserver.yaml"
  info "30초~1분 뒤 kubectl이 동작하지 않습니다."
  ;;
q4)
  step "Q4 장애 주입: 스케줄링"
  on_node "$CP_NODE" "
    cp -n $MAN/kube-scheduler.yaml $BK/kube-scheduler.yaml
    sed -i 's#/etc/kubernetes/scheduler.conf#/etc/kubernetes/scheduler.config#g' $MAN/kube-scheduler.yaml"
  ;;
q5)
  step "Q5 장애 주입: Controller"
  on_node "$CP_NODE" "
    cp -n $MAN/kube-controller-manager.yaml $BK/kube-controller-manager.yaml
    sed -i 's#^\(\s*- \)kube-controller-manager\s*\$#\1kube-controller-managr#' $MAN/kube-controller-manager.yaml"
  ;;
q6)
  step "Q6 장애 주입: Cluster DNS"
  state_set day05 dns-ip "$(jp kube-system svc kube-dns .spec.clusterIP)"
  state_set day05 coredns-replicas "$(jp kube-system deploy coredns .spec.replicas)"
  kubectl -n kube-system patch svc kube-dns --type=merge -p '{"spec":{"selector":{"k8s-app":"kube-dns-v2"}}}' >/dev/null
  kubectl -n kube-system scale deploy coredns --replicas=0 >/dev/null
  ;;
q7)
  step "Q7 준비: 유지보수 대상 워크로드"
  ensure_ns day05
  kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: maint-app, namespace: day05}
spec:
  replicas: 4
  selector: {matchLabels: {app: maint-app}}
  template:
    metadata: {labels: {app: maint-app}}
    spec:
      topologySpreadConstraints:
      - {maxSkew: 1, topologyKey: kubernetes.io/hostname, whenUnsatisfiable: DoNotSchedule, labelSelector: {matchLabels: {app: maint-app}}}
      containers:
      - {name: nginx, image: nginx:alpine}
---
apiVersion: apps/v1
kind: DaemonSet
metadata: {name: node-agent, namespace: day05}
spec:
  selector: {matchLabels: {app: node-agent}}
  template:
    metadata: {labels: {app: node-agent}}
    spec:
      tolerations: [{operator: Exists}]
      containers:
      - {name: agent, image: busybox:1.36, command: ["sleep", "infinity"]}
YAML
  wait_deploy day05 maint-app 180s
  state_set day05 q7-start "$(date +%s)"
  ;;
q8)
  step "Q8 준비: $WORKER01 을 클러스터에서 분리 (worker-03 역할)"
  kubectl drain "$WORKER01" --ignore-daemonsets --delete-emptydir-data --force --timeout=120s >/dev/null 2>&1
  kubectl delete node "$WORKER01" >/dev/null
  on_node "$WORKER01" "kubeadm reset -f >/dev/null 2>&1"
  state_set day05 q8-node "$WORKER01"
  info "$WORKER01 은 kubeadm reset 상태입니다. 패키지와 네트워크 설정은 남아 있습니다."
  ;;
*) die "알 수 없는 문제: $Q (q1~q8)";;
esac

state_set day05 active "$Q"
ok "$Q 장애 주입 완료. 문제: day05/questions.md, 채점: bash day05/verify.sh $Q"
