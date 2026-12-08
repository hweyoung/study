#!/usr/bin/env bash
# Day 4 장애 주입: day04 namespace에 고장 난 워크로드 10개를 만듭니다.
# 다시 실행하면 day04를 지우고 처음 상태로 되돌립니다.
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

step "초기화"
untaint_cp
delete_ns day04
kubectl delete pv database-pv --ignore-not-found >/dev/null
state_clear day04
ensure_ns day04
ok "day04 재생성"

step "기반 애드온"
install_metrics_server
check_np_cni

step "Q1 schedule-app"
kubectl label node "$WORKER01" tier=app --overwrite >/dev/null
kubectl taint node "$WORKER01" workload=app:NoSchedule --overwrite >/dev/null
kubectl apply -f - >/dev/null <<YAML
apiVersion: apps/v1
kind: Deployment
metadata: {name: schedule-app, namespace: day04}
spec:
  replicas: 3
  selector: {matchLabels: {app: schedule-app}}
  template:
    metadata: {labels: {app: schedule-app}}
    spec:
      nodeSelector: {tier: application}
      tolerations:
      - {key: workload, operator: Equal, value: apps, effect: NoSchedule}
      containers:
      - {name: nginx, image: nginx:alpine}
YAML
ok "주입"

step "Q2 payment-api"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: payment-api, namespace: day04}
spec:
  replicas: 2
  selector: {matchLabels: {app: payment-api}}
  template:
    metadata: {labels: {app: payment-api}}
    spec:
      containers:
      - name: api
        image: busybox:1.36
        command: ["sh", "-c", "echo 'starting payment-api'; if [ -z \"$PAYMENT_DB_URL\" ]; then echo 'ERROR: PAYMENT_DB_URL is required'; exit 1; fi; echo \"connected to $PAYMENT_DB_URL\"; sleep 3600"]
        env:
        - {name: PAYMENT_DB_URI, value: "postgres://payment-db:5432/payments"}
        - {name: PAYMENT_MODE, value: "live"}
YAML
ok "주입"

step "Q3 web-server"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: web-server, namespace: day04}
spec:
  replicas: 1
  selector: {matchLabels: {app: web-server}}
  template:
    metadata: {labels: {app: web-server}}
    spec:
      containers:
      - name: nginx
        image: nginx:alpline
        resources:
          requests: {memory: 16Gi}
        volumeMounts:
        - {name: extra, mountPath: /usr/share/nginx/html/extra}
      volumes:
      - name: extra
        configMap: {name: web-extra-content}
YAML
ok "주입"

step "Q4 frontend"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: frontend, namespace: day04}
spec:
  replicas: 2
  selector: {matchLabels: {app: frontend}}
  template:
    metadata: {labels: {app: frontend}}
    spec:
      containers:
      - name: nginx
        image: nginx:alpine
        readinessProbe:
          httpGet: {path: /healthz, port: 80}
          periodSeconds: 5
---
apiVersion: v1
kind: Service
metadata: {name: frontend-svc, namespace: day04}
spec:
  selector: {app: frontend}
  ports: [{port: 80, targetPort: 80}]
YAML
ok "주입"

step "Q5 backend-service"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: backend, namespace: day04}
spec:
  replicas: 2
  selector: {matchLabels: {app: backend, tier: api}}
  template:
    metadata: {labels: {app: backend, tier: api}}
    spec:
      containers:
      - {name: nginx, image: nginx:alpine}
---
apiVersion: v1
kind: Service
metadata: {name: backend-service, namespace: day04}
spec:
  selector: {app: backend, tier: web}
  ports: [{port: 80, targetPort: 80}]
YAML
ok "주입"

step "Q6 api-service"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: api, namespace: day04}
spec:
  replicas: 2
  selector: {matchLabels: {app: api}}
  template:
    metadata: {labels: {app: api}}
    spec:
      containers:
      - {name: nginx, image: nginx:alpine}
---
apiVersion: v1
kind: Service
metadata: {name: api-service, namespace: day04}
spec:
  selector: {app: api}
  ports: [{name: http, port: 80, targetPort: 8080}]
YAML
ok "주입"

step "Q7 dns-client"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: v1
kind: Pod
metadata: {name: dns-client, namespace: day04, labels: {app: dns-client}}
spec:
  containers:
  - {name: client, image: busybox:1.36, command: ["sleep", "3600"]}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: web-target, namespace: day04}
spec:
  replicas: 1
  selector: {matchLabels: {app: web-target}}
  template:
    metadata: {labels: {app: web-target}}
    spec:
      containers:
      - {name: nginx, image: nginx:alpine}
---
apiVersion: v1
kind: Service
metadata: {name: web-target, namespace: day04}
spec:
  selector: {app: web-target}
  ports: [{port: 80, targetPort: 80}]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata: {name: dns-client-egress, namespace: day04}
spec:
  podSelector: {matchLabels: {app: dns-client}}
  policyTypes: [Egress]
  egress:
  - to:
    - podSelector: {matchLabels: {app: web-target}}
    ports: [{protocol: TCP, port: 80}]
YAML
ok "주입"

step "Q8 api-hpa"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: cpu-api, namespace: day04}
spec:
  replicas: 1
  selector: {matchLabels: {app: cpu-api}}
  template:
    metadata: {labels: {app: cpu-api}}
    spec:
      containers:
      - {name: php-apache, image: registry.k8s.io/hpa-example}
---
apiVersion: v1
kind: Service
metadata: {name: cpu-api, namespace: day04}
spec:
  selector: {app: cpu-api}
  ports: [{port: 80, targetPort: 80}]
---
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata: {name: api-hpa, namespace: day04}
spec:
  scaleTargetRef: {apiVersion: apps/v1, kind: Deployment, name: cpu-api}
  minReplicas: 1
  maxReplicas: 5
  metrics:
  - type: Resource
    resource: {name: cpu, target: {type: Utilization, averageUtilization: 50}}
YAML
ok "주입"

step "Q9 database"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: v1
kind: PersistentVolume
metadata: {name: database-pv}
spec:
  capacity: {storage: 1Gi}
  accessModes: [ReadWriteOnce]
  storageClassName: manual
  persistentVolumeReclaimPolicy: Delete
  hostPath: {path: /mnt/day04-db}
---
apiVersion: v1
kind: PersistentVolumeClaim
metadata: {name: database-pvc, namespace: day04}
spec:
  accessModes: [ReadWriteOnce]
  storageClassName: manual-ssd
  resources: {requests: {storage: 1Gi}}
---
apiVersion: v1
kind: Pod
metadata: {name: database, namespace: day04, labels: {app: database}}
spec:
  containers:
  - name: redis
    image: redis:7-alpine
    volumeMounts: [{name: data, mountPath: /data}]
  volumes:
  - name: data
    persistentVolumeClaim: {claimName: database-pvc}
YAML
ok "주입"

step "Q10 worker-app"
kubectl apply -f - >/dev/null <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata: {name: worker-app, namespace: day04}
spec:
  replicas: 1
  selector: {matchLabels: {app: worker-app}}
  template:
    metadata: {labels: {app: worker-app}}
    spec:
      containers:
      - name: worker
        image: busybox:1.36
        command: ["sh", "-c", "echo 'worker started'; while true; do sleep 15; rm -f /cache/batch.bin; dd if=/dev/zero of=/cache/batch.bin bs=1M count=120 2>/dev/null; echo 'batch processed'; done"]
        resources:
          requests: {memory: 32Mi}
          limits: {memory: 64Mi}
        volumeMounts: [{name: cache, mountPath: /cache}]
      volumes:
      - name: cache
        emptyDir: {medium: Memory}
YAML
ok "주입"

step "채점 기준값 저장"
sleep 3
state_set day04 backend-svc-ip "$(jp day04 svc backend-service .spec.clusterIP)"
state_set day04 backend-gen "$(jp day04 deploy backend .metadata.generation)"
state_set day04 api-gen "$(jp day04 deploy api .metadata.generation)"
state_set day04 coredns-rv "$(jp kube-system cm coredns .metadata.resourceVersion)"
state_set day04 worker-cmd "$(jp day04 deploy worker-app '.spec.template.spec.containers[0].command')"
ok "저장 완료"

print_node_map
print_warnings
step "준비 완료"
info "문제: day04/questions.md / 채점: bash day04/verify.sh"
