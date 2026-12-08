#!/usr/bin/env bash
# 모의고사 2회차 정리 (Q12~Q14 장애가 남아 있으면 복구)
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
BK=/root/.cka-backup/exam02
MAN=/etc/kubernetes/manifests

step "Control Plane 복구 (주입했다면)"
R=0
[ -f $BK/etcd.yaml ] && cp $BK/etcd.yaml $MAN/etcd.yaml && R=1
[ -f $BK/kube-scheduler.yaml ] && cp $BK/kube-scheduler.yaml $MAN/kube-scheduler.yaml && R=1
[ "$R" = 1 ] && info "매니페스트 복원, 1분 대기" && sleep 60
require_cluster
detect_nodes
if [ -f $BK/Corefile ]; then
  kubectl -n kube-system create cm coredns --from-file=Corefile=$BK/Corefile --dry-run=client -o yaml | kubectl apply -f - >/dev/null 2>&1 \
    && kubectl -n kube-system rollout restart deploy coredns >/dev/null && ok "CoreDNS 복원"
fi
on_node "$WORKER01" "[ -f $BK/k8s.list ] && echo 'Q15: node01 패키지는 업그레이드된 상태 그대로 둡니다.'; rm -rf $BK" || true
rm -rf $BK

step "리소스 삭제"
helm uninstall exam-web -n helm-exam >/dev/null 2>&1 || true
delete_ns exam02 helm-exam secure partner guest gateway-system
kubectl delete pv db-pv --ignore-not-found >/dev/null
kubectl delete sc exam-local --ignore-not-found >/dev/null
kubectl delete pc service-priority --ignore-not-found >/dev/null
kubectl delete crd reports.platform.example.com --ignore-not-found >/dev/null
kubectl -n default delete configmap cka-marker-exam02 --ignore-not-found >/dev/null
rm -rf /opt/cka
on_node "$WORKER02" "rm -rf /mnt/local-db/*" || true
state_clear exam02
ok "완료"
