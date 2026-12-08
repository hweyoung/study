#!/usr/bin/env bash
# 모의고사 2회차 채점: bash verify.sh [q번호]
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
NS=exam02
injected() { [ "$(state_get exam02 "$1")" = injected ]; }
pod_ip() { jp "$1" pod "$2" .status.podIP; }

begin_q Q1 7 "HPA Behavior"
check "checkout-hpa → checkout-api, min 2 / max 6, CPU 70%" \
  '[ "$(jp $NS hpa checkout-hpa .spec.scaleTargetRef.name)" = checkout-api ] && [ "$(jp $NS hpa checkout-hpa .spec.minReplicas)" = 2 ] && [ "$(jp $NS hpa checkout-hpa .spec.maxReplicas)" = 6 ] && [ "$(jp $NS hpa checkout-hpa ".spec.metrics[0].resource.target.averageUtilization")" = 70 ]'
check "scaleDown: stabilization 120초, Pods 1 / 60초" \
  '[ "$(jp $NS hpa checkout-hpa .spec.behavior.scaleDown.stabilizationWindowSeconds)" = 120 ] && [ "$(jp $NS hpa checkout-hpa ".spec.behavior.scaleDown.policies[?(@.type==\"Pods\")].value")" = 1 ] && [ "$(jp $NS hpa checkout-hpa ".spec.behavior.scaleDown.policies[?(@.type==\"Pods\")].periodSeconds")" = 60 ]'

begin_q Q2 5 "PriorityClass"
check "service-priority: 200000, 선점 허용, globalDefault false" \
  '[ "$(jp - pc service-priority .value)" = 200000 ] && [ "$(jp - pc service-priority .preemptionPolicy)" != Never ] && [ "$(jp - pc service-priority .globalDefault)" != true ]'
check "checkout-api Pod priority 200000" \
  '[ "$(jp $NS deploy checkout-api .spec.template.spec.priorityClassName)" = service-priority ] && [ "$(ready_pods $NS app=checkout-api)" -ge 2 ] && [ -z "$(kubectl -n $NS get pod -l app=checkout-api -o jsonpath="{.items[*].spec.priority}" | tr " " "\n" | grep -v "^200000$")" ]'

begin_q Q3 5 "Pod Anti-Affinity"
check "replicas 2, required anti-affinity (hostname)" \
  '[ "$(jp $NS deploy frontend .spec.replicas)" = 2 ] && [ "$(jp $NS deploy frontend ".spec.template.spec.affinity.podAntiAffinity.requiredDuringSchedulingIgnoredDuringExecution[0].topologyKey")" = kubernetes.io/hostname ]'
check "Pod 2개 Ready, 서로 다른 노드" \
  '[ "$(ready_pods $NS app=frontend)" -ge 2 ] && [ "$(kubectl -n $NS get pod -l app=frontend -o jsonpath="{.items[*].spec.nodeName}" | tr " " "\n" | sort -u | grep -c .)" -ge 2 ]'

begin_q Q4 6 "Sidecar"
check "Main 컨테이너 실행 설정 유지" \
  'same "$(jp $NS deploy logger ".spec.template.spec.containers[?(@.name==\"app\")].command")" "$(state_get exam02 logger-cmd)"'
check "log-reader (busybox:1.36) 추가" \
  'kubectl -n $NS get deploy logger -o jsonpath="{.spec.template.spec.containers[?(@.name==\"log-reader\")].image}{.spec.template.spec.initContainers[?(@.name==\"log-reader\")].image}" | grep -qx busybox:1.36'
check "공유 볼륨을 두 컨테이너가 마운트" \
  'V=$(kubectl -n $NS get deploy logger -o jsonpath="{.spec.template.spec.containers[?(@.name==\"app\")].volumeMounts[*].name}"); [ -n "$V" ] && kubectl -n $NS get deploy logger -o jsonpath="{.spec.template.spec.containers[?(@.name==\"log-reader\")].volumeMounts[*].name} {.spec.template.spec.initContainers[?(@.name==\"log-reader\")].volumeMounts[*].name}" | grep -qw "$V"'
check "kubectl logs -c log-reader 에 로그 출력" \
  'kubectl -n $NS logs deploy/logger -c log-reader --tail=5 | grep -q "order processed"'

begin_q Q5 7 "Local Storage"
check "exam-local: WaitForFirstConsumer" \
  '[ "$(jp - sc exam-local .volumeBindingMode)" = WaitForFirstConsumer ]'
check "db-pv: 5Gi, local /mnt/local-db, worker-02($WORKER02)" \
  '[ "$(jp - pv db-pv .spec.capacity.storage)" = 5Gi ] && [ "$(jp - pv db-pv .spec.local.path)" = /mnt/local-db ] && jp - pv db-pv ".spec.nodeAffinity.required.nodeSelectorTerms[*].matchExpressions[*].values[*]" | grep -qw "$WORKER02"'
check "db-pvc: 3Gi, db-pv에 Bound" \
  '[ "$(jp $NS pvc db-pvc .spec.resources.requests.storage)" = 3Gi ] && [ "$(jp $NS pvc db-pvc .spec.volumeName)" = db-pv ] && [ "$(jp $NS pvc db-pvc .status.phase)" = Bound ]'
check "database Pod: $WORKER02 에서 Running, /data 마운트" \
  '[ "$(jp $NS pod database .spec.nodeName)" = "$WORKER02" ] && [ "$(jp $NS pod database .status.phase)" = Running ] && jp $NS pod database ".spec.containers[0].volumeMounts[*].mountPath" | grep -qw /data'

begin_q Q6 5 "RBAC"
check "exam02 Secret get/list 가능" \
  'can_i exam02 secret-reader get secrets exam02 && can_i exam02 secret-reader list secrets exam02'
check "다른 namespace Secret 불가, create/update/delete 불가" \
  'exists $NS sa secret-reader && ! can_i exam02 secret-reader get secrets default && ! can_i exam02 secret-reader create secrets exam02 && ! can_i exam02 secret-reader update secrets exam02 && ! can_i exam02 secret-reader delete secrets exam02'

begin_q Q7 7 "Gateway API"
check "release-route: release-gateway(gateway-system), release.example.com, 90/10" \
  '[ "$(jp $NS httproute release-route ".spec.parentRefs[0].name")" = release-gateway ] && [ "$(jp $NS httproute release-route ".spec.parentRefs[0].namespace")" = gateway-system ] && [ "$(jp $NS httproute release-route ".spec.hostnames[0]")" = release.example.com ] && [ "$(jp $NS httproute release-route ".spec.rules[0].backendRefs[?(@.name==\"stable-service\")].weight")" = 90 ] && [ "$(jp $NS httproute release-route ".spec.rules[0].backendRefs[?(@.name==\"canary-service\")].weight")" = 10 ]'
check "Accepted, 100회 중 stable 80~98회" \
  '[ "$(jp $NS httproute release-route ".status.parents[0].conditions[?(@.type==\"Accepted\")].status")" = True ] && P=$(gw_nodeport gateway-system release-gateway) && N=$(for i in $(seq 100); do curl -s -m 3 -H "Host: release.example.com" http://$NODE_IP:$P/; echo; done | grep -c "^stable$") && [ "$N" -ge 80 ] && [ "$N" -le 98 ]'

begin_q Q8 8 "NetworkPolicy"
check "partner(access=trusted) → api:80 성공" \
  'kubectl -n partner exec client -- wget -qO- -T 3 http://$(pod_ip secure api) | grep -q "Welcome to nginx"'
check "guest → api:80 차단" \
  '[ -n "$(kubectl -n secure get netpol -o name)" ] && ! kubectl -n guest exec client -- wget -qO- -T 3 http://$(pod_ip secure api)'
check "api Pod: DNS 조회 성공" \
  'kubectl -n secure exec api -- nslookup kubernetes.default.svc.cluster.local | grep -q "Name:"'
check "api Pod: 그 외 Egress 차단" \
  '[ -n "$(kubectl -n secure get netpol -o name)" ] && ! kubectl -n secure exec api -- wget -qO- -T 3 http://example.com'

begin_q Q9 5 "Helm"
check "revision 3개 이상, revision 2에서 replicas 4" \
  '[ "$(helm history exam-web -n helm-exam 2>/dev/null | tail -n +2 | grep -c .)" -ge 3 ] && helm get values exam-web -n helm-exam --revision 2 2>/dev/null | grep -q "replicaCount: 4"'
check "마지막 revision이 rollback, deployed" \
  'helm history exam-web -n helm-exam 2>/dev/null | tail -1 | grep -qi rollback && helm status exam-web -n helm-exam | grep -q "STATUS: deployed"'
check "rollback 후 replicas 2 Ready" \
  '[ "$(kubectl -n helm-exam get deploy -l app.kubernetes.io/instance=exam-web -o jsonpath="{.items[0].status.readyReplicas}")" = 2 ]'

begin_q Q10 5 "CRD"
CRD=reports.platform.example.com
check "CRD: group/kind/plural/Namespaced, title string, interval integer" \
  'S=".spec.versions[?(@.name==\"v1\")].schema.openAPIV3Schema.properties.spec.properties"; [ "$(jp - crd $CRD .spec.names.kind)" = Report ] && [ "$(jp - crd $CRD .spec.scope)" = Namespaced ] && [ "$(jp - crd $CRD "$S.title.type")" = string ] && [ "$(jp - crd $CRD "$S.interval.type")" = integer ]'
check "daily-report: title / interval 24" \
  '[ "$(jp $NS reports.platform.example.com daily-report .spec.title)" = "Daily Cluster Report" ] && [ "$(jp $NS reports.platform.example.com daily-report .spec.interval)" = 24 ]'

begin_q Q11 7 "Pod 장애"
check "readinessProbe 유지" \
  '[ -n "$(jp $NS deploy inventory-api ".spec.template.spec.containers[0].readinessProbe")" ]'
check "Pod 2개 Ready" \
  '[ "$(ready_pods $NS app=inventory-api)" -ge 2 ]'
check "inventory-service로 HTTP 성공" \
  '[ "$(http_from $NS "" http://$(jp $NS svc inventory-service .spec.clusterIP):$(jp $NS svc inventory-service ".spec.ports[0].port"))" = inventory ]'

begin_q Q12 7 "DNS 장애"
check "장애 주입됨 (bash mock-exam02/setup.sh q12)" 'injected q12'
check "Service 이름 조회 성공" \
  'injected q12 && ensure_ns cka-verify && run_in_probe cka-verify "nslookup kubernetes.default.svc.cluster.local" | grep -q "^Name:"'
check "kube-dns Service 변경 없음" \
  'injected q12 && same "$(jp kube-system svc kube-dns .spec.clusterIP)" "$(state_get exam02 dns-ip)" && [ "$(jp kube-system svc kube-dns .spec.selector.k8s-app)" = kube-dns ]'

begin_q Q13 9 "Scheduling 장애"
check "장애 주입됨 (bash mock-exam02/setup.sh q13)" 'injected q13'
check "kube-scheduler Ready" 'injected q13 && static_ready kube-scheduler'
check "새 Pod 자동 스케줄링" 'injected q13 && test_pod q13-check'

begin_q Q14 10 "Control Plane 장애"
check "장애 주입됨 (bash mock-exam02/setup.sh q14)" 'injected q14'
check "kubectl 정상, 모든 노드 Ready" 'injected q14 && kubectl get --raw=/readyz && all_nodes_ready'
check "기존 etcd 데이터 유지" 'injected q14 && marker_ok exam02 "$(state_get exam02 marker)"'
check "etcd / apiserver Ready" 'injected q14 && static_ready etcd && static_ready kube-apiserver'

begin_q Q15 7 "Cluster Upgrade"
check "준비됨 (bash mock-exam02/setup.sh q15)" 'injected q15'
check "$WORKER01 kubelet 버전 = control-plane 버전" \
  'injected q15 && [ "$(jp - node $WORKER01 .status.nodeInfo.kubeletVersion)" = "$(jp - node $CP_NODE .status.nodeInfo.kubeletVersion)" ]'
check "$WORKER01 Ready, 스케줄 가능, 새 Pod Running" \
  'injected q15 && node_ready $WORKER01 && [ -z "$(jp - node $WORKER01 .spec.unschedulable)" ] && test_pod q15-check $WORKER01'

finish
