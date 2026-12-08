#!/usr/bin/env bash
# Day 2 환경 구성: IngressClass, GatewayClass, 기존 Gateway(infra/lab-gateway)
#   bash setup.sh        구성 (3~5분)
#   bash setup.sh info   접속 정보만 출력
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

show_info() {
  local ingress_port lab_port
  ingress_port=$(kubectl -n traefik get svc traefik -o jsonpath='{.spec.ports[?(@.name=="web")].nodePort}' 2>/dev/null)
  lab_port=$(gw_nodeport infra lab-gateway)
  step "접속 정보"
  info "NODE_IP=$NODE_IP"
  info "INGRESS_PORT=${ingress_port:-확인 실패}   (Q7)"
  info "LAB_GW_PORT=${lab_port:-확인 실패}   (Q9)"
  info "Q8의 GW_PORT는 Gateway 생성 후: kubectl -n day02 get svc | grep application-gateway"
  info ""
  info "복사해서 쓰기:  export NODE_IP=$NODE_IP INGRESS_PORT=$ingress_port LAB_GW_PORT=$lab_port"
}
if [ "${1:-}" = info ]; then show_info; exit 0; fi

step "노드 준비"
untaint_cp; ok "control-plane taint 제거"

step "namespace"
ensure_ns day02 && ok "day02"

step "NetworkPolicy (Q4~Q6)"
check_np_cni

step "helm"
ensure_helm

step "Gateway API + GatewayClass (Q8, Q9)"
install_gateway_api

step "IngressClass (Q7)"
install_ingress_controller

step "기존 Gateway (Q9)"
make_gateway infra lab-gateway

print_node_map
show_info
print_warnings
step "준비 완료"
info "문제: day02/questions.md / 채점: bash day02/verify.sh"
