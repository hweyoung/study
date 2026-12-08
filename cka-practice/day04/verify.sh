#!/usr/bin/env bash
# Day 4 채점: bash verify.sh [q번호]   (재시작 여부를 지켜보느라 1~2분 걸립니다)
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
NS=day04

# 메모리 값을 Mi로 변환 (64Mi, 0.25Gi, 200M, 268435456 등)
to_mi() {
  echo "$1" | awk '
    /Ki$/ {sub(/Ki$/,""); print $0/1024; exit}
    /Mi$/ {sub(/Mi$/,""); print $0; exit}
    /Gi$/ {sub(/Gi$/,""); print $0*1024; exit}
    /K$/  {sub(/K$/,"");  print $0*1000/1048576; exit}
    /M$/  {sub(/M$/,"");  print $0*1000000/1048576; exit}
    /G$/  {sub(/G$/,"");  print $0*1000000000/1048576; exit}
    /^[0-9]+$/ {print $0/1048576; exit}'
}
stable_for() { # ns selector seconds → 지켜보는 동안 재시작이 없으면 성공
  local a b; a=$(restart_count "$1" "$2"); sleep "$3"; b=$(restart_count "$1" "$2"); [ "$a" = "$b" ]
}

# ---------------------------------------------------------------- Q1
begin_q Q1 10 "schedule-app"
check "Pod 3개 Running/Ready" \
  '[ "$(jp $NS deploy schedule-app .status.readyReplicas)" = 3 ]'
check "노드 label tier=app 유지 ($WORKER01)" \
  '[ "$(jp - node $WORKER01 .metadata.labels.tier)" = app ]'
check "노드 taint workload=app:NoSchedule 유지" \
  'kubectl get node $WORKER01 -o jsonpath="{range .spec.taints[*]}{.key}={.value}:{.effect}{\"\n\"}{end}" | grep -qx "workload=app:NoSchedule"'

# ---------------------------------------------------------------- Q2
begin_q Q2 10 "payment-api"
check "image busybox:1.36 유지, 기존 env(PAYMENT_DB_URI, PAYMENT_MODE) 유지" \
  '[ "$(jp $NS deploy payment-api ".spec.template.spec.containers[0].image")" = busybox:1.36 ] && [ -n "$(jp $NS deploy payment-api ".spec.template.spec.containers[0].env[?(@.name==\"PAYMENT_DB_URI\")].value")" ] && [ "$(jp $NS deploy payment-api ".spec.template.spec.containers[0].env[?(@.name==\"PAYMENT_MODE\")].value")" = live ]'
check "Pod 2개 Ready" \
  '[ "$(ready_pods $NS app=payment-api)" -ge 2 ]'
check "20초 동안 재시작 없음" \
  '[ "$(ready_pods $NS app=payment-api)" -ge 2 ] && stable_for $NS app=payment-api 20'

# ---------------------------------------------------------------- Q3
begin_q Q3 10 "web-server"
check "image nginx:alpine, replicas 3" \
  '[ "$(jp $NS deploy web-server ".spec.template.spec.containers[0].image")" = nginx:alpine ] && [ "$(jp $NS deploy web-server .spec.replicas)" = 3 ]'
check "Pod 3개 Running/Ready" \
  '[ "$(jp $NS deploy web-server .status.readyReplicas)" = 3 ]'

# ---------------------------------------------------------------- Q4
begin_q Q4 10 "frontend"
check "readinessProbe 유지" \
  '[ -n "$(jp $NS deploy frontend ".spec.template.spec.containers[0].readinessProbe")" ]'
check "Pod 2개 Ready" \
  '[ "$(ready_pods $NS app=frontend)" -ge 2 ]'
check "Service(frontend-svc)로 HTTP 성공" \
  'http_from $NS "" http://frontend-svc | grep -q "Welcome to nginx"'

# ---------------------------------------------------------------- Q5
begin_q Q5 10 "backend-service"
check "ClusterIP 유지" \
  'same "$(jp $NS svc backend-service .spec.clusterIP)" "$(state_get day04 backend-svc-ip)"'
check "Deployment 변경 없음" \
  'same "$(jp $NS deploy backend .metadata.generation)" "$(state_get day04 backend-gen)"'
check "Service로 HTTP 성공" \
  'http_from $NS "" http://backend-service | grep -q "Welcome to nginx"'

# ---------------------------------------------------------------- Q6
begin_q Q6 10 "api-service"
check "Service 이름·포트(80) 유지, Deployment 변경 없음" \
  '[ "$(jp $NS svc api-service ".spec.ports[0].port")" = 80 ] && same "$(jp $NS deploy api .metadata.generation)" "$(state_get day04 api-gen)"'
check "Service로 HTTP 성공" \
  'http_from $NS "" http://api-service | grep -q "Welcome to nginx"'

# ---------------------------------------------------------------- Q7
begin_q Q7 15 "dns-client"
check "기존 정책 dns-client-egress 유지 (web-target:80 규칙)" \
  'kubectl -n $NS get netpol dns-client-egress -o jsonpath="{.spec.egress[*].to[*].podSelector.matchLabels.app}" | grep -qw web-target'
check "클러스터 DNS 설정(coredns ConfigMap) 변경 없음" \
  'same "$(jp kube-system cm coredns .metadata.resourceVersion)" "$(state_get day04 coredns-rv)"'
check "dns-client → web-target.day04.svc.cluster.local HTTP 성공" \
  'kubectl -n $NS exec dns-client -- wget -qO- -T 5 http://web-target.day04.svc.cluster.local | grep -q "Welcome to nginx"'
check "외부 통신은 여전히 차단" \
  'exists $NS netpol dns-client-egress && exists $NS pod dns-client && ! kubectl -n $NS exec dns-client -- wget -qO- -T 3 http://example.com'

# ---------------------------------------------------------------- Q8
begin_q Q8 15 "api-hpa"
check "HPA target cpu-api, CPU 50% 유지" \
  '[ "$(jp $NS hpa api-hpa .spec.scaleTargetRef.name)" = cpu-api ] && [ "$(jp $NS hpa api-hpa ".spec.metrics[0].resource.target.averageUtilization")" = 50 ]'
check "cpu-api 컨테이너에 CPU request 설정" \
  '[ -n "$(jp $NS deploy cpu-api ".spec.template.spec.containers[0].resources.requests.cpu")" ]'
check "HPA가 CPU metric 수집 (unknown 아님)" \
  '[ -n "$(jp $NS hpa api-hpa ".status.currentMetrics[0].resource.current.averageUtilization")" ]'
manual "부하 테스트(직접 확인): kubectl -n day04 run load --image=busybox:1.36 --restart=Never -- sh -c 'while true; do wget -q -O- http://cpu-api; done'"

# ---------------------------------------------------------------- Q9
begin_q Q9 5 "database"
check "database-pvc: 1Gi, ReadWriteOnce 유지" \
  '[ "$(jp $NS pvc database-pvc .spec.resources.requests.storage)" = 1Gi ] && [ "$(jp $NS pvc database-pvc ".spec.accessModes[0]")" = ReadWriteOnce ]'
check "PVC Bound, Pod Running" \
  '[ "$(jp $NS pvc database-pvc .status.phase)" = Bound ] && [ "$(jp $NS pod database .status.phase)" = Running ]'

# ---------------------------------------------------------------- Q10
begin_q Q10 5 "worker-app"
check "image·command 유지" \
  '[ "$(jp $NS deploy worker-app ".spec.template.spec.containers[0].image")" = busybox:1.36 ] && same "$(jp $NS deploy worker-app ".spec.template.spec.containers[0].command")" "$(state_get day04 worker-cmd)"'
check "Memory limit 유지, 256Mi 이하" \
  'L=$(jp $NS deploy worker-app ".spec.template.spec.containers[0].resources.limits.memory"); [ -n "$L" ] && awk -v v="$(to_mi "$L")" "BEGIN{exit !(v<=256)}"'
check "40초 동안 재시작 없음" \
  '[ "$(ready_pods $NS app=worker-app)" -ge 1 ] && stable_for $NS app=worker-app 40'

finish
