#!/usr/bin/env bash
# 모의고사 1회차 정리 (Q13/Q14 장애가 남아 있으면 복구)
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
BK=/root/.cka-backup/exam01

step "Q14 복구 (주입했다면)"
[ -f $BK/kube-apiserver.yaml ] && cp $BK/kube-apiserver.yaml /etc/kubernetes/manifests/kube-apiserver.yaml && info "apiserver 매니페스트 복원, 1분 대기" && sleep 60
require_cluster
detect_nodes
step "Q13 복구 (주입했다면)"
on_node "$WORKER01" "[ -f $BK/config.yaml ] && cp $BK/config.yaml /var/lib/kubelet/config.yaml && systemctl restart kubelet; rm -rf $BK" || true
rm -rf $BK

step "리소스 삭제"
helm uninstall exam-web -n helm-exam >/dev/null 2>&1 || true
delete_ns exam01 helm-exam production
kubectl delete pv exam-pv --ignore-not-found >/dev/null
kubectl delete pc payment-critical --ignore-not-found >/dev/null
kubectl -n default delete configmap cka-marker-exam01 --ignore-not-found >/dev/null
kubectl label node "$WORKER01" workload- >/dev/null 2>&1 || true
kubectl taint node "$WORKER01" dedicated- >/dev/null 2>&1 || true
rm -rf /opt/cka /tmp/certificate-status.txt
state_clear exam01
ok "완료"
