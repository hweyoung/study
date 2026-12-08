#!/usr/bin/env bash
# Day 3 환경 구성
#   - node01: /mnt/local-storage (Q2), LVM 볼륨 그룹 (Q3)
#   - OpenEBS LVM LocalPV → StorageClass 2개 (확장 가능 / 불가) (Q3)
#   - 기존 metrics-server 제거 (Q6)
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
on_node "$WORKER01" "mkdir -p /mnt/local-storage /mnt/cka/app-data" && ok "$WORKER01: /mnt/local-storage, /mnt/cka/app-data"

step "namespace"
ensure_ns day03 && ok "day03"

step "helm"
ensure_helm

step "metrics-server 제거 (Q6에서 Helm으로 설치)"
remove_metrics_server
helm uninstall metrics -n monitoring >/dev/null 2>&1 || true
ok "제거 완료"

step "볼륨 확장용 스토리지 (Q3)"
if on_node "$WORKER01" '
  set -e
  command -v vgcreate >/dev/null || { apt-get update -qq && apt-get install -y -qq lvm2; } >/dev/null 2>&1
  mkdir -p /var/lib/cka
  [ -f /var/lib/cka/lvm.img ] || truncate -s 8G /var/lib/cka/lvm.img
  LOOP=$(losetup -j /var/lib/cka/lvm.img | cut -d: -f1)
  [ -n "$LOOP" ] || LOOP=$(losetup -f --show /var/lib/cka/lvm.img)
  vgs lvmvg >/dev/null 2>&1 || { pvcreate -q "$LOOP" && vgcreate -q lvmvg "$LOOP"; }
'; then ok "$WORKER01: 볼륨 그룹 lvmvg (8G loop)"; else warn "$WORKER01 LVM 준비 실패 → Q3를 풀 수 없습니다"; fi

helm repo add openebs-lvm https://openebs.github.io/lvm-localpv >/dev/null 2>&1
helm repo update openebs-lvm >/dev/null 2>&1
if helm status lvm-localpv -n openebs >/dev/null 2>&1 || \
   helm upgrade --install lvm-localpv openebs-lvm/lvm-localpv -n openebs --create-namespace --wait --timeout 5m >/dev/null 2>&1; then
  ok "OpenEBS LVM LocalPV"
else
  warn "OpenEBS LVM LocalPV 설치 실패 → Q3를 풀 수 없습니다"
fi

for sc in "fast-expand:true" "fast-fixed:false"; do
  name=${sc%%:*}; expand=${sc##*:}
  cat <<YAML | kubectl apply -f - >/dev/null
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: ${name}
provisioner: local.csi.openebs.io
allowVolumeExpansion: ${expand}
volumeBindingMode: WaitForFirstConsumer
parameters:
  storage: lvm
  volgroup: lvmvg
  fsType: ext4
allowedTopologies:
- matchLabelExpressions:
  - key: openebs.io/nodename
    values: ["${WORKER01}"]
YAML
done
ok "StorageClass fast-expand, fast-fixed"

print_node_map
print_warnings
step "준비 완료"
info "문제: day03/questions.md / 채점: bash day03/verify.sh"
