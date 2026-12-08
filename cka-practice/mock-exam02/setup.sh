#!/usr/bin/env bash
# 모의고사 2회차 환경 구성
#   bash setup.sh        Q1~Q11 환경 구성 (시험 시작 전, 5분 내외)
#   bash setup.sh q12    Q12 DNS 장애 주입
#   bash setup.sh q13    Q13 스케줄링 장애 주입
#   bash setup.sh q14    Q14 Control Plane 장애 주입 (kubectl이 멈춥니다)
#   bash setup.sh q15    Q15 업그레이드 문제 준비 (node01을 이전 버전으로 다운그레이드, 실험적)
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

require_cluster
detect_nodes
BK=/root/.cka-backup/exam02
MAN=/etc/kubernetes/manifests
Q=$(echo "${1:-}" | tr '[:upper:]' '[:lower:]')

case "$Q" in
q12)
  step "Q12 장애 주입: Cluster DNS"
  state_set exam02 dns-ip "$(jp kube-system svc kube-dns .spec.clusterIP)"
  mkdir -p $BK
  [ -f $BK/Corefile ] || kubectl -n kube-system get cm coredns -o jsonpath='{.data.Corefile}' > $BK/Corefile
  sed 's/kubernetes cluster.local /kubernetes cluster.locl /' $BK/Corefile > /tmp/.Corefile
  kubectl -n kube-system create cm coredns --from-file=Corefile=/tmp/.Corefile --dry-run=client -o yaml | kubectl apply -f - >/dev/null 2>&1
  kubectl -n kube-system rollout restart deploy coredns >/dev/null
  rm -f /tmp/.Corefile
  state_set exam02 q12 injected; ok "주입 완료"; exit 0;;
q13)
  step "Q13 장애 주입: 스케줄링"
  mkdir -p $BK && cp -n $MAN/kube-scheduler.yaml $BK/kube-scheduler.yaml
  sed -i 's#\(image: .*kube-scheduler:v[0-9.]*\)#\1-patched#' $MAN/kube-scheduler.yaml
  state_set exam02 q13 injected; ok "주입 완료"; exit 0;;
q14)
  step "Q14 장애 주입: Control Plane"
  M=$RANDOM$RANDOM; marker_set exam02 "$M"; state_set exam02 marker "$M"
  mkdir -p $BK && cp -n $MAN/etcd.yaml $BK/etcd.yaml
  sed -i 's#--cert-file=/etc/kubernetes/pki/etcd/server.crt#--cert-file=/etc/kubernetes/pki/etcd/server-cert.crt#' $MAN/etcd.yaml
  state_set exam02 q14 injected; ok "30초~1분 뒤 kubectl이 동작하지 않습니다."; exit 0;;
q15)
  step "Q15 준비: $WORKER01 을 한 단계 이전 버전으로 (실험적)"
  CPV=$(jp - node "$CP_NODE" .status.nodeInfo.kubeletVersion)
  MINOR=$(echo "$CPV" | cut -d. -f2); PREV=$((MINOR - 1))
  info "control-plane $CPV → $WORKER01 을 v1.$PREV 로 내립니다."
  kubectl drain "$WORKER01" --ignore-daemonsets --delete-emptydir-data --force --timeout=120s >/dev/null 2>&1
  if on_node "$WORKER01" "
    set -e
    L=\$(grep -l pkgs.k8s.io /etc/apt/sources.list.d/*.list | head -1)
    mkdir -p $BK && cp -n \$L $BK/k8s.list
    sed -i 's#/v1\.$MINOR/#/v1.$PREV/#' \$L
    apt-get update -qq >/dev/null
    V=\$(apt-cache madison kubelet | awk '{print \$3}' | head -1)
    apt-mark unhold kubelet kubeadm kubectl >/dev/null
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --allow-downgrades --allow-change-held-packages kubelet=\$V kubeadm=\$V kubectl=\$V >/dev/null
    apt-mark hold kubelet kubeadm kubectl >/dev/null
    systemctl daemon-reload && systemctl restart kubelet
    sed -i 's#/v1\.$PREV/#/v1.$MINOR/#' \$L
    apt-get update -qq >/dev/null"; then
    kubectl uncordon "$WORKER01" >/dev/null
    sleep 20
    state_set exam02 q15 injected
    ok "$WORKER01 버전: $(jp - node "$WORKER01" .status.nodeInfo.kubeletVersion) (목표 $CPV, 패키지 저장소는 목표 버전으로 설정됨)"
  else
    kubectl uncordon "$WORKER01" >/dev/null
    warn "다운그레이드 실패 — 이 환경에서는 Q15를 진행할 수 없습니다."
  fi
  exit 0;;
"") ;;
*) die "알 수 없는 인자: $Q";;
esac

step "초기화"
untaint_cp
helm uninstall exam-web -n helm-exam >/dev/null 2>&1 || true
delete_ns exam02 helm-exam secure partner guest gateway-system
kubectl delete pv db-pv --ignore-not-found >/dev/null
kubectl delete sc exam-local --ignore-not-found >/dev/null
kubectl delete pc service-priority --ignore-not-found >/dev/null
kubectl delete crd reports.platform.example.com --ignore-not-found >/dev/null
state_clear exam02
ensure_ns exam02
ok "exam02 재생성"

step "애드온"
ensure_helm
install_metrics_server
check_np_cni
install_gateway_api

step "Q1·Q2 checkout-api / Q3 frontend"
kubectl -n exam02 create deploy checkout-api --image=nginx:alpine --replicas=2 >/dev/null
kubectl -n exam02 set resources deploy checkout-api --requests=cpu=100m >/dev/null
kubectl -n exam02 create deploy frontend --image=nginx:alpine --replicas=1 >/dev/null
ok "생성"

step "Q4 logger"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: logger, namespace: exam02}
spec:
  replicas: 1
  selector: {matchLabels: {app: logger}}
  template:
    metadata: {labels: {app: logger}}
    spec:
      containers:
      - name: app
        image: busybox:1.36
        command: ["sh", "-c", "while true; do echo \"$(date) order processed\" >> /var/log/application.log; sleep 2; done"]
YAML
sleep 2
state_set exam02 logger-cmd "$(jp exam02 deploy logger '.spec.template.spec.containers[?(@.name=="app")].command')"
ok "생성"

step "Q5 /mnt/local-db on worker-02($WORKER02)"
on_node "$WORKER02" "mkdir -p /mnt/local-db" && ok "생성"

step "Q6 Secret"
kubectl -n exam02 create secret generic db-credentials --from-literal=password=exam >/dev/null && ok "생성"

step "Q7 기존 Gateway + stable/canary"
make_gateway gateway-system release-gateway
echo_app exam02 stable-service stable
echo_app exam02 canary-service canary
ok "stable-service, canary-service"

step "Q8 secure / partner / guest"
ensure_ns secure partner guest
kubectl label ns partner access=trusted --overwrite >/dev/null
kubectl -n secure run api --image=nginx:alpine --labels=app=api >/dev/null
kubectl -n partner run client --image=busybox:1.36 -- sleep infinity >/dev/null
kubectl -n guest run client --image=busybox:1.36 -- sleep infinity >/dev/null
ok "생성"

step "Q9 기존 Helm Release exam-web"
mkdir -p /opt/cka/charts && rm -rf /opt/cka/charts/web && (cd /opt/cka/charts && helm create web >/dev/null)
helm install exam-web /opt/cka/charts/web -n helm-exam --create-namespace --set replicaCount=2 --wait --timeout 3m >/dev/null 2>&1 \
  && ok "exam-web (revision 1, replicas 2)" || warn "exam-web 설치 실패"

step "Q11 inventory-api (장애)"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: inventory-api, namespace: exam02}
spec:
  replicas: 2
  selector: {matchLabels: {app: inventory-api}}
  template:
    metadata: {labels: {app: inventory-api}}
    spec:
      containers:
      - name: api
        image: hashicorp/http-echo:1.0
        args: ["-text=inventory"]
        readinessProbe:
          httpGet: {path: /, port: 8080}
          periodSeconds: 5
---
apiVersion: v1
kind: Service
metadata: {name: inventory-service, namespace: exam02}
spec:
  selector: {app: inventory-api}
  ports: [{port: 80, targetPort: 8080}]
YAML
ok "주입"

print_node_map
info "Q7 release-gateway NodePort: $(gw_nodeport gateway-system release-gateway)"
print_warnings
step "시험 준비 완료"
info "문제: mock-exam02/questions.md (120분)"
info "Q12~Q15는 해당 문제를 풀 때 'bash mock-exam02/setup.sh q12' 처럼 주입하세요."
