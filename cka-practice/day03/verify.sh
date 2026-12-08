#!/usr/bin/env bash
# Day 3 채점: bash verify.sh [q번호]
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
