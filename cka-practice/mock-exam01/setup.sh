#!/usr/bin/env bash
# 모의고사 1회차 환경 구성
#   bash setup.sh        Q1~Q12, Q15 환경 구성 (시험 시작 전, 5분 내외)
#   bash setup.sh q13    Q13 노드 장애 주입   (다른 문제를 끝낸 뒤)
#   bash setup.sh q14    Q14 Control Plane 장애 주입 (마지막에)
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
BK=/root/.cka-backup/exam01
Q=$(echo "${1:-}" | tr '[:upper:]' '[:lower:]')

if [ "$Q" = q13 ]; then
  step "Q13 장애 주입: $WORKER01"
  on_node "$WORKER01" "mkdir -p $BK && cp -n /var/lib/kubelet/config.yaml $BK/config.yaml
    sed -i 's#clientCAFile: /etc/kubernetes/pki/ca.crt#clientCAFile: /etc/kubernetes/pki/ca-bundle.crt#' /var/lib/kubelet/config.yaml
    systemctl restart kubelet"
  state_set exam01 q13 injected; ok "1분 뒤 $WORKER01 이 NotReady가 됩니다."; exit 0
fi
if [ "$Q" = q14 ]; then
  step "Q14 장애 주입: Control Plane"
  M=$RANDOM$RANDOM; marker_set exam01 "$M"; state_set exam01 marker "$M"
  mkdir -p $BK && cp -n /etc/kubernetes/manifests/kube-apiserver.yaml $BK/kube-apiserver.yaml
  sed -i 's#--client-ca-file=/etc/kubernetes/pki/ca.crt#--client-ca-file=/etc/kubernetes/pki/client-ca.crt#' /etc/kubernetes/manifests/kube-apiserver.yaml
  state_set exam01 q14 injected; ok "30초~1분 뒤 kubectl이 동작하지 않습니다."; exit 0
fi

step "초기화"
untaint_cp
helm uninstall exam-web -n helm-exam >/dev/null 2>&1 || true
delete_ns exam01 helm-exam production
kubectl delete pv exam-pv --ignore-not-found >/dev/null
kubectl delete pc payment-critical --ignore-not-found >/dev/null
rm -rf /opt/cka /tmp/certificate-status.txt
state_clear exam01
ensure_ns exam01
ok "exam01 재생성"

step "애드온"
ensure_helm
install_metrics_server
check_np_cni
install_gateway_api

step "Q1 api-server / Q2 payment"
kubectl -n exam01 create deploy api-server --image=nginx:alpine --replicas=2 >/dev/null
kubectl -n exam01 create deploy payment --image=nginx:alpine --replicas=2 >/dev/null
ok "생성"

step "Q3 batch"
kubectl label node "$WORKER01" workload=batch --overwrite >/dev/null
kubectl taint node "$WORKER01" dedicated=batch:NoSchedule --overwrite >/dev/null
kubectl -n exam01 create deploy batch --image=busybox:1.36 --replicas=2 -- sleep infinity >/dev/null
ok "$WORKER01: workload=batch, dedicated=batch:NoSchedule"

step "Q4 web / Q8 web-service"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: v1
kind: ConfigMap
metadata: {name: web-content, namespace: exam01}
data: {index.html: "exam-web"}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: web, namespace: exam01}
spec:
  replicas: 2
  selector: {matchLabels: {app: web}}
  template:
    metadata: {labels: {app: web}}
    spec:
      containers:
      - name: nginx
        image: nginx:1.27-alpine
        volumeMounts: [{name: content, mountPath: /usr/share/nginx/html/app}]
      volumes:
      - name: content
        configMap: {name: web-content}
---
apiVersion: v1
kind: Service
metadata: {name: web-service, namespace: exam01}
spec:
  selector: {app: web}
  ports: [{port: 80, targetPort: 80}]
YAML
ok "생성"

step "Q5 audit-sa"
kubectl -n exam01 create sa audit-sa >/dev/null && ok "생성"

step "Q7 frontend / backend / other-client"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: frontend, namespace: exam01, labels: {app: frontend}}
spec:
  containers: [{name: c, image: busybox:1.36, command: ["sleep", "infinity"]}]
---
apiVersion: v1
kind: Pod
metadata: {name: other-client, namespace: exam01, labels: {app: other}}
spec:
  containers: [{name: c, image: busybox:1.36, command: ["sleep", "infinity"]}]
---
apiVersion: v1
kind: Pod
metadata: {name: backend, namespace: exam01, labels: {app: backend}}
spec:
  containers:
  - {name: api, image: "hashicorp/http-echo:1.0", args: ["-listen=:8080", "-text=backend"], ports: [{containerPort: 8080}]}
YAML
ok "생성"

step "Q8 exam-gateway"
make_gateway exam01 exam-gateway

step "Q9 Helm Chart /opt/cka/charts/web"
mkdir -p /opt/cka/charts && (cd /opt/cka/charts && helm create web >/dev/null) && ok "생성"
state_set exam01 chart-sum "$(cat /opt/cka/charts/web/values.yaml /opt/cka/charts/web/Chart.yaml | md5sum | cut -d' ' -f1)"

step "Q10 Kustomize base"
mkdir -p /opt/cka/kustomize/base
cat > /opt/cka/kustomize/base/deployment.yaml <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api
spec:
  replicas: 1
  selector:
    matchLabels:
      app: api
  template:
    metadata:
      labels:
        app: api
    spec:
      containers:
      - name: api
        image: nginx:alpine
YAML
cat > /opt/cka/kustomize/base/service.yaml <<'YAML'
apiVersion: v1
kind: Service
metadata:
  name: api
spec:
  selector:
    app: api
  ports:
  - port: 80
    targetPort: 80
YAML
printf 'resources:\n- deployment.yaml\n- service.yaml\n' > /opt/cka/kustomize/base/kustomization.yaml
state_set exam01 base-sum "$(cat /opt/cka/kustomize/base/* | md5sum | cut -d' ' -f1)"
ok "생성"

step "Q11 order-api (장애)"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: order-api, namespace: exam01}
spec:
  replicas: 2
  selector: {matchLabels: {app: order-api}}
  template:
    metadata: {labels: {app: order-api}}
    spec:
      containers:
      - name: nginx
        image: nginx:alpine
        livenessProbe:
          httpGet: {path: /, port: 8080}
          initialDelaySeconds: 5
          periodSeconds: 5
          failureThreshold: 2
YAML
ok "주입"

step "Q12 order-service (장애)"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: order-app, namespace: exam01}
spec:
  replicas: 2
  selector: {matchLabels: {app: order}}
  template:
    metadata: {labels: {app: order}}
    spec:
      containers: [{name: nginx, image: nginx:alpine}]
---
apiVersion: v1
kind: Service
metadata: {name: order-service, namespace: exam01}
spec:
  selector: {app: orders}
  ports: [{port: 80, targetPort: 8080}]
YAML
sleep 2
state_set exam01 order-ip "$(jp exam01 svc order-service .spec.clusterIP)"
ok "주입"

print_node_map
info "Q8 Gateway NodePort: $(gw_nodeport exam01 exam-gateway)"
print_warnings
step "시험 준비 완료"
info "문제: mock-exam01/questions.md (120분)"
info "Q13, Q14는 다른 문제를 끝낸 뒤 'bash mock-exam01/setup.sh q13' / 'q14' 로 주입하세요."
