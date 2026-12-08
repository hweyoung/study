#!/usr/bin/env bash
# 모의고사 1회차 채점: bash verify.sh [q번호]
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
detect_nodes 2>/dev/null
CP_NODE=${CP_NODE:-$(hostname)}
NS=exam01
pod_ip() { jp "$1" pod "$2" .status.podIP; }
injected() { [ "$(state_get exam01 "$1")" = injected ]; }

begin_q Q1 7 "HPA"
check "api-autoscaler → api-server, min 2 / max 10, CPU 50%" \
  '[ "$(jp $NS hpa api-autoscaler .spec.scaleTargetRef.name)" = api-server ] && [ "$(jp $NS hpa api-autoscaler .spec.minReplicas)" = 2 ] && [ "$(jp $NS hpa api-autoscaler .spec.maxReplicas)" = 10 ] && [ "$(jp $NS hpa api-autoscaler ".spec.metrics[0].resource.target.averageUtilization")" = 50 ]'
check "scaleDown stabilization 180초" \
  '[ "$(jp $NS hpa api-autoscaler .spec.behavior.scaleDown.stabilizationWindowSeconds)" = 180 ]'
check "api-server CPU request 200m, metric 수집" \
  '[ "$(jp $NS deploy api-server ".spec.template.spec.containers[0].resources.requests.cpu")" = 200m ] && [ -n "$(jp $NS hpa api-autoscaler ".status.currentMetrics[0].resource.current.averageUtilization")" ]'

begin_q Q2 6 "PriorityClass"
check "payment-critical: 80000, Never, globalDefault false" \
  '[ "$(jp - pc payment-critical .value)" = 80000 ] && [ "$(jp - pc payment-critical .preemptionPolicy)" = Never ] && [ "$(jp - pc payment-critical .globalDefault)" != true ]'
check "payment Pod 2개 Ready, priority 80000" \
  '[ "$(jp $NS deploy payment .spec.template.spec.priorityClassName)" = payment-critical ] && [ "$(ready_pods $NS app=payment)" -ge 2 ] && [ -z "$(kubectl -n $NS get pod -l app=payment -o jsonpath="{.items[*].spec.priority}" | tr " " "\n" | grep -v "^80000$")" ]'

begin_q Q3 5 "Scheduling"
check "batch Pod 모두 $WORKER01 에서 Ready" \
  '[ "$(ready_pods $NS app=batch)" -ge 2 ] && [ -z "$(kubectl -n $NS get pod -l app=batch -o jsonpath="{.items[*].spec.nodeName}" | tr " " "\n" | grep -v "^$WORKER01$")" ]'
check "workload=batch 조건과 toleration 사용" \
  'kubectl -n $NS get deploy batch -o jsonpath="{.spec.template.spec.nodeSelector}{.spec.template.spec.affinity}" | grep -q batch && [ "$(jp $NS deploy batch ".spec.template.spec.tolerations[?(@.key==\"dedicated\")].effect")" = NoSchedule ]'

begin_q Q4 4 "RollingUpdate"
check "nginx:1.28-alpine, replicas 3, maxSurge 1 / maxUnavailable 0" \
  '[ "$(jp $NS deploy web ".spec.template.spec.containers[0].image")" = nginx:1.28-alpine ] && [ "$(jp $NS deploy web .spec.replicas)" = 3 ] && [ "$(jp $NS deploy web .spec.strategy.rollingUpdate.maxSurge)" = 1 ] && [ "$(jp $NS deploy web .spec.strategy.rollingUpdate.maxUnavailable)" = 0 ]'
check "rollout 완료" \
  '[ "$(jp $NS deploy web .status.updatedReplicas)" = 3 ] && [ "$(jp $NS deploy web .status.readyReplicas)" = 3 ]'

begin_q Q5 6 "RBAC"
check "모든 namespace의 Deployment·Pod 조회" \
  'can_i exam01 audit-sa list deployments.apps -A && can_i exam01 audit-sa get deployments.apps kube-system && can_i exam01 audit-sa list pods -A && can_i exam01 audit-sa get pods default'
check "생성·수정·삭제 불가" \
  'exists $NS sa audit-sa && ! can_i exam01 audit-sa create pods default && ! can_i exam01 audit-sa update deployments.apps default && ! can_i exam01 audit-sa delete pods -A'

begin_q Q6 6 "Storage"
check "exam-pv: 3Gi, RWO, manual, Retain, /mnt/exam-data" \
  '[ "$(jp - pv exam-pv .spec.capacity.storage)" = 3Gi ] && [ "$(jp - pv exam-pv ".spec.accessModes[0]")" = ReadWriteOnce ] && [ "$(jp - pv exam-pv .spec.storageClassName)" = manual ] && [ "$(jp - pv exam-pv .spec.persistentVolumeReclaimPolicy)" = Retain ] && [ "$(jp - pv exam-pv .spec.hostPath.path)" = /mnt/exam-data ]'
check "exam-pvc: 2Gi, exam-pv에 Bound" \
  '[ "$(jp $NS pvc exam-pvc .spec.resources.requests.storage)" = 2Gi ] && [ "$(jp $NS pvc exam-pvc .spec.volumeName)" = exam-pv ]'
check "storage-app Running, /data 마운트" \
  '[ "$(jp $NS pod storage-app .status.phase)" = Running ] && jp $NS pod storage-app ".spec.containers[0].volumeMounts[*].mountPath" | grep -qw /data'

begin_q Q7 7 "NetworkPolicy"
check "frontend → backend:8080 성공" \
  'kubectl -n $NS exec frontend -- wget -qO- -T 3 http://$(pod_ip $NS backend):8080 | grep -q backend'
check "다른 Pod(other-client) → backend:8080 차단" \
  '[ -n "$(kubectl -n $NS get netpol -o name)" ] && ! kubectl -n $NS exec other-client -- wget -qO- -T 3 http://$(pod_ip $NS backend):8080'

begin_q Q8 7 "Gateway API"
check "web-route: exam-gateway, exam.example.com, PathPrefix /app, web-service:80" \
  '[ "$(jp $NS httproute web-route ".spec.parentRefs[0].name")" = exam-gateway ] && [ "$(jp $NS httproute web-route ".spec.hostnames[0]")" = exam.example.com ] && [ "$(jp $NS httproute web-route ".spec.rules[0].matches[0].path.value")" = /app ] && [ "$(jp $NS httproute web-route ".spec.rules[0].matches[0].path.type")" = PathPrefix ] && [ "$(jp $NS httproute web-route ".spec.rules[0].backendRefs[0].name")" = web-service ]'
check "Accepted, 실제 트래픽 (exam.example.com/app/)" \
  '[ "$(jp $NS httproute web-route ".status.parents[0].conditions[?(@.type==\"Accepted\")].status")" = True ] && [ "$(curl -s -m 5 -H "Host: exam.example.com" http://$NODE_IP:$(gw_nodeport $NS exam-gateway)/app/)" = exam-web ]'

begin_q Q9 6 "Helm"
check "exam-web (helm-exam) deployed, 차트 /opt/cka/charts/web" \
  'helm status exam-web -n helm-exam 2>/dev/null | grep -q "STATUS: deployed"'
check "Replicas 3 Ready" \
  '[ "$(kubectl -n helm-exam get deploy -l app.kubernetes.io/instance=exam-web -o jsonpath="{.items[0].status.readyReplicas}")" = 3 ]'
check "Chart 파일 변경 없음" \
  'same "$(cat /opt/cka/charts/web/values.yaml /opt/cka/charts/web/Chart.yaml | md5sum | cut -d" " -f1)" "$(state_get exam01 chart-sum)"'

begin_q Q10 6 "Kustomize"
check "base 변경 없음" \
  'same "$(cat /opt/cka/kustomize/base/* | md5sum | cut -d" " -f1)" "$(state_get exam01 base-sum)"'
check "prod overlay: namespace production, prefix prod-, replicas 5" \
  'O=$(kubectl kustomize /opt/cka/kustomize/prod) && echo "$O" | grep -q "namespace: production" && echo "$O" | grep -q "name: prod-api" && echo "$O" | grep -q "replicas: 5"'
check "production에 배포됨 (prod-api 5개 Ready)" \
  '[ "$(jp production deploy prod-api .status.readyReplicas)" = 5 ]'

begin_q Q11 7 "Pod 장애"
check "image nginx:alpine, replicas 2 유지, Ready 2" \
  '[ "$(jp $NS deploy order-api ".spec.template.spec.containers[0].image")" = nginx:alpine ] && [ "$(jp $NS deploy order-api .spec.replicas)" = 2 ] && [ "$(ready_pods $NS app=order-api)" -ge 2 ]'
check "20초 동안 재시작 없음" \
  'A=$(restart_count $NS app=order-api); sleep 20; [ "$A" = "$(restart_count $NS app=order-api)" ] && exists $NS deploy order-api'

begin_q Q12 7 "Service 장애"
check "order-service ClusterIP 유지" \
  'same "$(jp $NS svc order-service .spec.clusterIP)" "$(state_get exam01 order-ip)"'
check "order-service로 HTTP 성공" \
  'http_from $NS "" http://order-service | grep -q "Welcome to nginx"'

begin_q Q13 9 "Node 장애"
check "장애 주입됨 (bash mock-exam01/setup.sh q13)" 'injected q13'
check "$WORKER01 Ready, kubelet active" 'injected q13 && node_ready $WORKER01 && on_node $WORKER01 "systemctl is-active kubelet"'
check "새 Pod가 $WORKER01 에서 Running" 'injected q13 && test_pod q13-check $WORKER01'

begin_q Q14 12 "Control Plane 장애"
check "장애 주입됨 (bash mock-exam01/setup.sh q14)" 'injected q14'
check "kubectl 정상, 모든 노드 Ready" 'injected q14 && kubectl get --raw=/readyz && all_nodes_ready'
check "기존 데이터 유지" 'injected q14 && marker_ok exam01 "$(state_get exam01 marker)"'
check "apiserver/etcd/scheduler/controller-manager Ready" \
  'injected q14 && static_ready kube-apiserver && static_ready etcd && static_ready kube-scheduler && static_ready kube-controller-manager'

begin_q Q15 5 "Certificate"
check "/tmp/certificate-status.txt 에 인증서 만료 정보" \
  'on_node "$CP_NODE" "grep -q apiserver /tmp/certificate-status.txt && grep -qi \"CERTIFICATE AUTHORITY\" /tmp/certificate-status.txt"'

finish
