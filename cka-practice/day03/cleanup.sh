#!/usr/bin/env bash
# Day 3 정리 (설치한 스토리지 드라이버와 StorageClass는 유지)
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
step "Day 3 리소스 삭제"
helm uninstall metrics -n monitoring >/dev/null 2>&1 || true
helm repo remove metrics-server >/dev/null 2>&1 || true
delete_ns day03 dev prod monitoring
kubectl delete pv app-pv local-pv --ignore-not-found >/dev/null
kubectl delete sc local-storage --ignore-not-found >/dev/null
kubectl delete clusterrolebinding monitoring-reader-binding --ignore-not-found >/dev/null
kubectl delete clusterrole monitoring-reader --ignore-not-found >/dev/null
kubectl delete crd backups.exam.example.com --ignore-not-found >/dev/null
rm -rf /opt/cka/kustomize
rm -f /tmp/metrics-values.yaml /tmp/helm-history.txt /tmp/cert-expiration.txt
on_node "$WORKER01" "rm -rf /mnt/cka/app-data/* /mnt/local-storage/*" || true
ensure_ns day03
ok "완료 (day03 재생성)"
