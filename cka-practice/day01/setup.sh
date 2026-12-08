#!/usr/bin/env bash
# Day 1 환경 구성: namespace, metrics-server, 노드 2대 준비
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

step "노드 준비"
untaint_cp
kubectl label nodes --all disk- >/dev/null 2>&1 || true
kubectl taint nodes --all dedicated- >/dev/null 2>&1 || true
ok "control-plane taint 제거, 이전 실습의 disk label / dedicated taint 정리"

step "namespace"
ensure_ns day01 && ok "day01"

step "metrics-server (Q1~Q3)"
install_metrics_server

print_node_map
print_warnings
step "준비 완료"
info "문제: day01/questions.md"
info "채점: bash day01/verify.sh  (한 문제만: bash day01/verify.sh q3)"
