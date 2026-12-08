#!/usr/bin/env bash
# Day 5 되돌리기: 현재 주입된 장애를 정상 상태로 복구합니다. (직접 고친 뒤에도 실행해도 안전)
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

Q=$(state_get day05 active)
[ -z "$Q" ] && { ok "주입된 장애가 없습니다."; exit 0; }
BK=/root/.cka-backup/day05
MAN=/etc/kubernetes/manifests
CP_NODE=$(hostname)

step "$Q 복구"
case "$Q" in
q1)
  W=$(kubectl get nodes -l '!node-role.kubernetes.io/control-plane' -o jsonpath='{.items[0].metadata.name}' 2>/dev/null); W=${W:-node01}
  on_node "$W" "[ -f $BK/kubelet.conf ] && cp $BK/kubelet.conf /etc/kubernetes/kubelet.conf; systemctl enable --now kubelet >/dev/null 2>&1; systemctl restart kubelet"
  ;;
q2)
  W=$(kubectl get nodes -l '!node-role.kubernetes.io/control-plane' -o jsonpath='{.items[0].metadata.name}' 2>/dev/null); W=${W:-node01}
  on_node "$W" "if [ -f $BK/config.toml ]; then cp $BK/config.toml /etc/containerd/config.toml; elif [ -f $BK/config.toml.absent ]; then rm -f /etc/containerd/config.toml; fi; systemctl restart containerd; systemctl restart kubelet"
  ;;
q3) [ -f $BK/kube-apiserver.yaml ] && cp $BK/kube-apiserver.yaml $MAN/kube-apiserver.yaml ;;
q4) [ -f $BK/kube-scheduler.yaml ] && cp $BK/kube-scheduler.yaml $MAN/kube-scheduler.yaml ;;
q5) [ -f $BK/kube-controller-manager.yaml ] && cp $BK/kube-controller-manager.yaml $MAN/kube-controller-manager.yaml ;;
q6)
  kubectl -n kube-system patch svc kube-dns --type=merge -p '{"spec":{"selector":{"k8s-app":"kube-dns"}}}' >/dev/null
  kubectl -n kube-system scale deploy coredns --replicas="$(state_get day05 coredns-replicas || echo 2)" >/dev/null
  ;;
q7)
  kubectl uncordon "$(kubectl get nodes -l '!node-role.kubernetes.io/control-plane' -o jsonpath='{.items[0].metadata.name}')" >/dev/null 2>&1
  delete_ns day05
  ;;
q8)
  W=$(state_get day05 q8-node); W=${W:-node01}
  if ! kubectl get node "$W" >/dev/null 2>&1; then
    JOIN=$(kubeadm token create --print-join-command 2>/dev/null)
    on_node "$W" "kubeadm reset -f >/dev/null 2>&1; $JOIN" && ok "$W 재가입"
  fi
  ;;
esac
on_node "$CP_NODE" "rm -rf $BK" 2>/dev/null
state_set day05 active ""
ok "$Q 복구 명령 실행 완료. 노드/컴포넌트가 정상화되기까지 1~2분 걸릴 수 있습니다."
