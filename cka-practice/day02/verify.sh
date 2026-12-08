#!/usr/bin/env bash
# Day 2 채점: bash verify.sh [q번호]   (실제 통신을 확인하므로 2~4분 걸립니다)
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
NS=day02
INGRESS_PORT=$(kubectl -n traefik get svc traefik -o jsonpath='{.spec.ports[?(@.name=="web")].nodePort}' 2>/dev/null)
LAB_GW_PORT=$(gw_nodeport infra lab-gateway)
pod_ip() { jp "$1" pod "$2" .status.podIP; }
route_ok() { [ "$(jp $NS httproute "$1" ".status.parents[0].conditions[?(@.type==\"Accepted\")].status")" = True ] && [ "$(jp $NS httproute "$1" ".status.parents[0].conditions[?(@.type==\"ResolvedRefs\")].status")" = True ]; }

# ---------------------------------------------------------------- Q1
begin_q Q1 5 "NodePort Service"
check "Deployment web: nginx:alpine, Ready 3" \
  '[ "$(jp $NS deploy web ".spec.template.spec.containers[0].image")" = nginx:alpine ] && [ "$(jp $NS deploy web .status.readyReplicas)" = 3 ]'
check "web-nodeport: NodePort 80→80, nodePort 30080" \
  '[ "$(jp $NS svc web-nodeport .spec.type)" = NodePort ] && [ "$(jp $NS svc web-nodeport ".spec.ports[0].nodePort")" = 30080 ] && [ "$(jp $NS svc web-nodeport ".spec.ports[0].port")" = 80 ]'
check "Endpoint 3개" \
  '[ "$(jp $NS endpoints web-nodeport ".subsets[*].addresses[*].ip" | wc -w)" -ge 3 ]'
check "curl http://$NODE_IP:30080 응답" \
  'curl -s -m 5 http://$NODE_IP:30080 | grep -q "Welcome to nginx"'

# ---------------------------------------------------------------- Q2
begin_q Q2 5 "Multi-port Service"
check "multi-app: 컨테이너 2개 Ready, 재시작 없음" \
  '[ "$(jp $NS pod multi-app ".status.containerStatuses[*].ready")" = "true true" ] && [ "$(restart_count $NS app=multi-app)" = 0 ]'
check "multi-service: ClusterIP, http 80→80 / admin 8080→8080" \
  '[ "$(jp $NS svc multi-service .spec.type)" = ClusterIP ] && [ "$(jp $NS svc multi-service ".spec.ports[?(@.name==\"http\")].targetPort")" = 80 ] && [ "$(jp $NS svc multi-service ".spec.ports[?(@.name==\"admin\")].port")" = 8080 ] && [ "$(jp $NS svc multi-service ".spec.ports[?(@.name==\"admin\")].targetPort")" = 8080 ]'
check "multi-service:80 → nginx 응답" \
  'http_from $NS "" http://multi-service:80 | grep -q "Welcome to nginx"'
check "multi-service:8080 → admin 응답" \
  'http_from $NS "" http://multi-service:8080 | grep -q admin'

# ---------------------------------------------------------------- Q3
begin_q Q3 10 "Headless Service"
check "database-headless: clusterIP None, port 6379" \
  '[ "$(jp $NS svc database-headless .spec.clusterIP)" = None ] && [ "$(jp $NS svc database-headless ".spec.ports[0].port")" = 6379 ]'
check "StatefulSet database: redis:7-alpine, Ready 2" \
  '[ "$(jp $NS sts database ".spec.template.spec.containers[0].image")" = redis:7-alpine ] && [ "$(jp $NS sts database .status.readyReplicas)" = 2 ]'
check "serviceName = database-headless" \
  '[ "$(jp $NS sts database .spec.serviceName)" = database-headless ]'
check "database-0 / database-1 Pod별 DNS 조회" \
  'run_in_probe $NS "nslookup database-0.database-headless.day02.svc.cluster.local && nslookup database-1.database-headless.day02.svc.cluster.local" | grep -c "^Name:" | grep -q 2'

# ---------------------------------------------------------------- Q4
begin_q Q4 10 "NetworkPolicy Ingress"
check "frontend / backend / test-client Running, label 일치" \
  '[ "$(jp $NS pod frontend .metadata.labels.app)" = frontend ] && [ "$(jp $NS pod backend .metadata.labels.app)" = backend ] && [ "$(jp $NS pod test-client .metadata.labels.app)" = test ] && [ "$(kubectl -n $NS get pod frontend backend test-client -o jsonpath="{.items[*].status.phase}")" = "Running Running Running" ]'
check "allow-frontend: backend 대상, from app=frontend, TCP 80" \
  '[ "$(jp $NS netpol allow-frontend .spec.podSelector.matchLabels.app)" = backend ] && [ "$(jp $NS netpol allow-frontend ".spec.ingress[0].from[0].podSelector.matchLabels.app")" = frontend ] && [ "$(jp $NS netpol allow-frontend ".spec.ingress[0].ports[0].port")" = 80 ]'
check "frontend → backend:80 성공" \
  'kubectl -n $NS exec frontend -- wget -qO- -T 3 http://$(pod_ip $NS backend) | grep -q "Welcome to nginx"'
check "test-client → backend:80 차단" \
  'exists $NS pod test-client && exists $NS pod backend && ! kubectl -n $NS exec test-client -- wget -qO- -T 3 http://$(pod_ip $NS backend)'

# ---------------------------------------------------------------- Q5
begin_q Q5 10 "NetworkPolicy Namespace"
check "trusted(access=allowed) / untrusted / application 존재" \
  '[ "$(jp - ns trusted .metadata.labels.access)" = allowed ] && exists - ns untrusted && exists - ns application'
check "api Pod Running (application)" \
  '[ "$(jp application pod api .status.phase)" = Running ]'
check "allow-trusted: namespaceSelector access=allowed, TCP 80" \
  '[ "$(jp application netpol allow-trusted ".spec.ingress[0].from[0].namespaceSelector.matchLabels.access")" = allowed ] && [ "$(jp application netpol allow-trusted ".spec.ingress[0].ports[0].port")" = 80 ]'
check "trusted → api:80 성공" \
  'http_from trusted "" http://$(pod_ip application api) | grep -q "Welcome to nginx"'
check "untrusted → api:80 차단" \
  '[ -n "$(pod_ip application api)" ] && exists - ns untrusted && [ -z "$(http_from untrusted "" http://$(pod_ip application api))" ]'

# ---------------------------------------------------------------- Q6
begin_q Q6 15 "NetworkPolicy Egress"
check "restricted-client Running, label app=restricted-client" \
  '[ "$(jp $NS pod restricted-client .metadata.labels.app)" = restricted-client ] && [ "$(jp $NS pod restricted-client .status.phase)" = Running ]'
check "restricted-egress: Egress 정책, restricted-client 대상" \
  '[ "$(jp $NS netpol restricted-egress .spec.podSelector.matchLabels.app)" = restricted-client ] && jp $NS netpol restricted-egress .spec.policyTypes | grep -q Egress'
check "DNS 조회 성공" \
  'kubectl -n $NS exec restricted-client -- nslookup kubernetes.default.svc.cluster.local | grep -q "^Name:"'
check "backend:80 성공" \
  'kubectl -n $NS exec restricted-client -- wget -qO- -T 3 http://$(pod_ip $NS backend) | grep -q "Welcome to nginx"'
check "외부(example.com) 차단" \
  'exists $NS netpol restricted-egress && exists $NS pod restricted-client && ! kubectl -n $NS exec restricted-client -- wget -qO- -T 3 http://example.com'
check "Q4 유지 (allow-frontend 그대로, test-client 차단)" \
  '[ "$(jp $NS netpol allow-frontend ".spec.ingress[0].from[0].podSelector.matchLabels.app")" = frontend ] && exists $NS pod test-client && ! kubectl -n $NS exec test-client -- wget -qO- -T 3 http://$(pod_ip $NS backend)'

# ---------------------------------------------------------------- Q7
begin_q Q7 10 "Ingress"
check "frontend-service / backend-service: 80→5678, Endpoint 있음" \
  '[ "$(jp $NS svc frontend-service ".spec.ports[0].targetPort")" = 5678 ] && [ "$(jp $NS svc backend-service ".spec.ports[0].targetPort")" = 5678 ] && [ -n "$(jp $NS endpoints frontend-service ".subsets[*].addresses[*].ip")" ] && [ -n "$(jp $NS endpoints backend-service ".subsets[*].addresses[*].ip")" ]'
check "application-ingress: 기존 IngressClass 사용, Prefix" \
  'C=$(jp $NS ingress application-ingress .spec.ingressClassName); { [ -z "$C" ] || kubectl get ingressclass "$C"; } && [ "$(jp $NS ingress application-ingress ".spec.rules[0].http.paths[*].pathType")" = "Prefix Prefix" ]'
check "app.example.com/frontend → frontend" \
  '[ "$(curl -s -m 5 -H "Host: app.example.com" http://$NODE_IP:$INGRESS_PORT/frontend)" = frontend ]'
check "app.example.com/backend → backend" \
  '[ "$(curl -s -m 5 -H "Host: app.example.com" http://$NODE_IP:$INGRESS_PORT/backend)" = backend ]'

# ---------------------------------------------------------------- Q8
begin_q Q8 15 "Gateway & HTTPRoute"
check "application-gateway: 기존 GatewayClass, listener http/HTTP/80" \
  'kubectl get gatewayclass "$(jp $NS gateway application-gateway .spec.gatewayClassName)" && [ "$(jp $NS gateway application-gateway ".spec.listeners[?(@.name==\"http\")].port")" = 80 ] && [ "$(jp $NS gateway application-gateway ".spec.listeners[?(@.name==\"http\")].protocol")" = HTTP ]'
check "Gateway Programmed" \
  '[ "$(jp $NS gateway application-gateway ".status.conditions[?(@.type==\"Programmed\")].status")" = True ]'
check "application-route: api.example.com, PathPrefix /api, backend-service:80" \
  '[ "$(jp $NS httproute application-route ".spec.hostnames[0]")" = api.example.com ] && [ "$(jp $NS httproute application-route ".spec.rules[0].matches[0].path.value")" = /api ] && [ "$(jp $NS httproute application-route ".spec.rules[0].matches[0].path.type")" = PathPrefix ] && [ "$(jp $NS httproute application-route ".spec.rules[0].backendRefs[0].name")" = backend-service ]'
check "HTTPRoute Accepted / ResolvedRefs" \
  'route_ok application-route'
check "api.example.com/api → backend" \
  '[ "$(curl -s -m 5 -H "Host: api.example.com" http://$NODE_IP:$(gw_nodeport $NS application-gateway)/api)" = backend ]'

# ---------------------------------------------------------------- Q9
begin_q Q9 10 "Traffic Splitting"
check "app-v1 / app-v2 Service 응답 구분" \
  '[ "$(http_from $NS "" http://app-v1)" = v1 ] && [ "$(http_from $NS "" http://app-v2)" = v2 ]'
check "canary-route: parent infra/lab-gateway" \
  '[ "$(jp $NS httproute canary-route ".spec.parentRefs[0].name")" = lab-gateway ] && [ "$(jp $NS httproute canary-route ".spec.parentRefs[0].namespace")" = infra ]'
check "가중치 app-v1 80 / app-v2 20, Accepted" \
  '[ "$(jp $NS httproute canary-route ".spec.rules[0].backendRefs[?(@.name==\"app-v1\")].weight")" = 80 ] && [ "$(jp $NS httproute canary-route ".spec.rules[0].backendRefs[?(@.name==\"app-v2\")].weight")" = 20 ] && route_ok canary-route'
check "실제 분배 (60회 중 v1 38~56회)" \
  'N=$(for i in $(seq 60); do curl -s -m 3 -H "Host: canary.example.com" http://$NODE_IP:$LAB_GW_PORT/; echo; done | grep -c "^v1$"); [ "$N" -ge 38 ] && [ "$N" -le 56 ]'

# ---------------------------------------------------------------- Q10
begin_q Q10 10 "DNS Resolution"
check "dns-check Pod Running" \
  '[ "$(jp $NS pod dns-check .status.phase)" = Running ]'
check "/tmp/backend-ip.txt = backend-service ClusterIP (IP만)" \
  '[ "$(tr -d "[:space:]" < /tmp/backend-ip.txt)" = "$(jp $NS svc backend-service .spec.clusterIP)" ] && [ "$(grep -c . /tmp/backend-ip.txt)" = 1 ]'
check "/tmp/service-dns.txt 에 FQDN과 ClusterIP" \
  'grep -q backend-service.day02.svc.cluster.local /tmp/service-dns.txt && grep -q "$(jp $NS svc backend-service .spec.clusterIP)" /tmp/service-dns.txt'
check "/tmp/resolv-conf.txt 에 search day02.svc.cluster.local" \
  'grep -q "search.*day02.svc.cluster.local" /tmp/resolv-conf.txt && grep -q "^nameserver" /tmp/resolv-conf.txt'

finish
