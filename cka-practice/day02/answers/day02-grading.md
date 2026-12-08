# Day 2 채점 결과

- 채점 방식: Day 1과 같이 **결과 기준**. 리소스가 만들어져도 문제의 동작 조건(HTTP 응답, DNS 이름, 차단 여부)을 만족하지 못하면 감점.
- 검증: `kubectl apply --dry-run=server --validate=strict`. 로컬 클러스터에 Gateway API CRD가 없어서 Q8·Q9는 스키마를 눈으로 검토했습니다.

| 번호 | 문제 | 배점 | 점수 | 핵심 원인 |
| --- | --- | --- | --- | --- |
| 1 | NodePort | 5 | 0 | Service selector가 Pod label과 다름(Endpoint 없음), nodePort `30007` |
| 2 | Multi-port | 5 | 2 | Service는 맞음. 두 nginx 컨테이너가 둘 다 80을 열려다 충돌, 8080은 응답 없음 |
| 3 | Headless | 10 | 3 | StatefulSet에 `serviceName`이 없어 Pod별 DNS가 생기지 않음 |
| 4 | NP Ingress | 10 | 3 | `from`이 `role: frontend`(실제는 `app: frontend`), busybox Pod가 바로 종료됨 |
| 5 | NP Namespace | 10 | **10** | 정답 |
| 6 | NP Egress | 15 | 0 | 문서 예제를 그대로 붙여넣음 |
| 7 | Ingress | 10 | 5 | Ingress 규칙은 맞음. Service에 selector가 없어 응답할 Pod가 없음 |
| 8 | Gateway | 15 | 5 | GatewayClass 이름 추측, listener hostname이 HTTPRoute hostname과 안 맞음 |
| 9 | Traffic Split | 10 | 0 | Service 이름 `api-v*`, `weigh` 오타, parentRef가 Gateway가 아님 |
| 10 | DNS | 10 | 1 | Pod만 만들고 파일 3개를 만들지 않음 |
| **합계** | | **100** | **29** | 합격선 66 |

---

## 이번 회차에서 가장 큰 문제: 문서 예제를 고치지 않고 사용

Day 1의 `php-apache`와 같은 패턴이 이번에 훨씬 많이 나왔습니다. 아래 값은 모두 kubernetes.io 문서 예제에 있는 값으로, 문제 조건과 관계가 없습니다.

| 파일 | 남은 예제 값 | 있어야 할 값 |
| --- | --- | --- |
| 01 | `app.kubernetes.io/name: web`, `nodePort: 30007` | Pod label `app: nginx`, `30080` |
| 02 | `nginx:stable` 두 개, 포트 이름 중복 | 8080을 실제로 여는 컨테이너 |
| 04 | `role: frontend` | `app: frontend` |
| 06 | `role: db`, `10.0.0.0/24`, `5978`, `namespace: default` | 전부 |
| 08 | `hostname: "www.example.com"` | 없어야 함 |
| 05·10 | `nginx:1.14.2` | 문제에 지정 없음(10은 nslookup이 있는 busybox가 적합) |

**규칙:** 예제를 붙여넣은 직후 `name`, `labels`/`selector`, `port`, `namespace` 네 군데를 문제와 한 줄씩 대조하세요.

## 두 번째 문제: "실제로 응답하는가"를 확인하지 않음

Day 2는 **네트워크가 실제로 통하는지**가 채점 대상입니다. Service를 만든 뒤 바로 아래 명령으로 확인하면 Q1·Q2·Q3·Q7을 스스로 잡을 수 있습니다.

```bash
kubectl -n day02 get endpoints            # ENDPOINTS가 <none>이면 selector가 틀린 것
kubectl -n day02 run tmp --rm -it --image=busybox:1.36 --restart=Never -- wget -qO- -T 3 http://SERVICE:PORT
```

---

## 문항별 상세

### Q1. NodePort — 0/5
- Service selector `app.kubernetes.io/name: web` ↔ Pod label `app: nginx` 불일치 → Endpoint가 없어 HTTP 요청이 실패합니다.
- `nodePort: 30007` → `30080`.

```bash
kubectl -n day02 create deploy web --image=nginx:alpine --replicas=3
kubectl -n day02 expose deploy web --name=web-nodeport --type=NodePort --port=80 --target-port=80 --dry-run=client -o yaml > q1-svc.yaml
# q1-svc.yaml의 ports에 nodePort: 30080 추가 후 apply
kubectl get nodes -o wide                 # INTERNAL-IP 확인
curl http://<노드IP>:30080
```
`kubectl expose`는 Deployment의 label을 selector로 자동 복사하므로 label 불일치가 생기지 않습니다.

### Q2. Multi-port Service — 2/5
- Service(이름, 포트 이름, 80/8080)는 정확합니다.
- 한 Pod 안의 컨테이너는 **네트워크를 공유**합니다. nginx 두 개는 둘 다 80번을 열려 하므로 두 번째 컨테이너가 `Address in use`로 계속 재시작됩니다. `containerPort: 8080`은 설명용 메타데이터일 뿐 nginx 설정을 바꾸지 않습니다.
- 두 컨테이너의 포트 이름이 `http-web-svc`로 중복됩니다(서버 경고).
- Pod에 namespace가 없습니다.

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: multi-app
  namespace: day02
  labels:
    app: multi-app
spec:
  containers:
  - name: web
    image: nginx:alpine                    # 80
  - name: admin
    image: busybox:1.36                    # 8080
    command: ['sh', '-c', 'mkdir -p /www && echo admin > /www/index.html && httpd -f -p 8080 -h /www']
---
apiVersion: v1
kind: Service
metadata:
  name: multi-service
  namespace: day02
spec:
  type: ClusterIP
  selector:
    app: multi-app
  ports:
  - name: http
    port: 80
    targetPort: 80
  - name: admin
    port: 8080
    targetPort: 8080
```
확인: `wget -qO- multi-service:80`, `wget -qO- multi-service:8080` 둘 다 응답해야 합니다.

### Q3. Headless Service — 3/10
- Headless Service(`clusterIP: None`)는 맞습니다.
- StatefulSet에 **`serviceName: database-headless`**가 없습니다. 이 필드가 있어야 `database-0.database-headless.day02.svc.cluster.local` 같은 Pod별 DNS가 생깁니다. 문제의 핵심 조건입니다.
- 확인 명령이 `curl`인데, redis는 HTTP가 아니라서 확인이 되지 않습니다. DNS 문제이므로 `nslookup`으로 확인합니다.

```yaml
spec:
  serviceName: database-headless   # 추가
  replicas: 2
```
```bash
kubectl -n day02 run tmp --rm -it --image=busybox:1.36 --restart=Never -- nslookup database-0.database-headless.day02.svc.cluster.local
```

### Q4. NetworkPolicy Ingress — 3/10
- 정책의 `from.podSelector`가 `role: frontend`입니다. frontend Pod의 label은 `app: frontend`이므로 **frontend까지 차단**됩니다.
- busybox 이미지는 기본 명령이 `sh`라서 바로 종료됩니다(Completed/CrashLoopBackOff). frontend·test-client에서 요청을 보낼 수 없습니다. `sleep 3600`이 필요합니다.
- 정책 이름, 대상(`app: backend`), TCP 80은 맞습니다.

```bash
kubectl -n day02 run frontend --image=busybox:1.36 --labels=app=frontend -- sleep 3600
kubectl -n day02 run test-client --image=busybox:1.36 --labels=app=test -- sleep 3600
kubectl -n day02 run backend --image=nginx:alpine --labels=app=backend
```
```yaml
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: frontend
    ports:
    - protocol: TCP
      port: 80
```
```bash
BIP=$(kubectl -n day02 get pod backend -o jsonpath='{.status.podIP}')
kubectl -n day02 exec frontend -- wget -qO- -T 3 http://$BIP      # 성공
kubectl -n day02 exec test-client -- wget -qO- -T 3 http://$BIP   # timeout
```

### Q5. NetworkPolicy Namespace — 10/10 ✅
Namespace 생성·label, `namespaceSelector: access=allowed`, TCP 80 모두 정확합니다. `podSelector: {}`는 application의 모든 Pod에 적용되지만, Pod가 `api` 하나뿐이라 문제없습니다.
- 확인: `trusted`와 `untrusted`에 각각 busybox Pod를 띄워 `wget -T 3 <api IP>`를 실행합니다. trusted만 성공해야 합니다.

### Q6. NetworkPolicy Egress — 0/15 (문제 해설)
**문제의 의도:** `restricted-client` Pod에서 **나가는** 트래픽을 화이트리스트로 제한하는 문제입니다.
- `policyTypes: [Egress]`를 지정하는 순간, 규칙에 적지 않은 나가는 트래픽은 전부 차단됩니다. 이것이 "모든 외부 통신 차단"입니다.
- 그 위에 두 가지만 허용합니다.
  1. **DNS:** kube-system의 CoreDNS Pod(`k8s-app: kube-dns`)로 가는 UDP/TCP 53
  2. **backend:** `app: backend` Pod로 가는 TCP 80

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: restricted-client
  namespace: day02
  labels:
    app: restricted-client
spec:
  containers:
  - name: busybox
    image: busybox:1.36
    command: ['sleep', '3600']
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: restricted-client-egress
  namespace: day02
spec:
  podSelector:
    matchLabels:
      app: restricted-client
  policyTypes:
  - Egress
  egress:
  - to:                                   # 1) DNS
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: kube-system
      podSelector:                        # '-' 없음 = 위 namespaceSelector와 AND
        matchLabels:
          k8s-app: kube-dns
    ports:
    - protocol: UDP
      port: 53
    - protocol: TCP
      port: 53
  - to:                                   # 2) backend
    - podSelector:
        matchLabels:
          app: backend
    ports:
    - protocol: TCP
      port: 80
```

**검증 (문제에서 세 가지를 각각 요구함)**
```bash
kubectl -n day02 exec restricted-client -- nslookup kubernetes.default        # 1) 성공
BIP=$(kubectl -n day02 get pod backend -o jsonpath='{.status.podIP}')
kubectl -n day02 exec restricted-client -- wget -qO- -T 3 http://$BIP          # 2) 성공
kubectl -n day02 exec restricted-client -- wget -qO- -T 3 http://example.com   # 3) DNS는 풀리지만 연결 timeout
```

**함정:** Q4의 `allow-frontend`가 backend로 들어오는 트래픽을 frontend로만 제한하고 있습니다. 그래서 egress를 열어도 **backend 쪽 ingress에서 막혀** 2)가 실패합니다. backend에 restricted-client를 허용하는 ingress 정책을 하나 더 추가하세요. NetworkPolicy는 OR로 합쳐지므로 Q4 조건은 그대로 유지됩니다.

### Q7. Ingress — 5/10
- Ingress 규칙(host, 두 path, Prefix, backend)은 정확합니다.
- 두 Service에 **selector가 없습니다.** 연결된 Pod가 없어 Ingress로 요청하면 503이 납니다.
- "기존 IngressClass 사용": `kubectl get ingressclass`로 이름을 확인하고 `spec.ingressClassName`에 적으세요. 기본 클래스가 지정돼 있지 않으면 어떤 컨트롤러도 이 Ingress를 처리하지 않습니다.

```bash
kubectl get ingressclass
kubectl -n day02 create deploy frontend-app --image=nginx:alpine
kubectl -n day02 expose deploy frontend-app --name=frontend-service --port=80
kubectl -n day02 create deploy backend-app --image=nginx:alpine
kubectl -n day02 expose deploy backend-app --name=backend-service --port=80
```
Ingress도 명령으로 만들 수 있습니다.
```bash
kubectl -n day02 create ingress application-ingress --class=<이름> \
  --rule="app.example.com/frontend*=frontend-service:80" \
  --rule="app.example.com/backend*=backend-service:80"
```
(`*`를 붙이면 pathType이 Prefix가 됩니다.)

### Q8. Gateway & HTTPRoute — 5/15
- `gatewayClassName: exist-gateway`는 추측한 이름입니다. "기존 GatewayClass"는 `kubectl get gatewayclass`로 확인해야 합니다.
- listener에 `hostname: www.example.com`이 들어가 있습니다. HTTPRoute의 `api.example.com`과 겹치지 않아 Route가 **NoMatchingListenerHostname**으로 거부됩니다. 문제에 없는 조건이니 지우세요.
- HTTPRoute 자체(parentRef, hostname, PathPrefix `/api`, backend)는 정확합니다.
- "수락되었는지 확인"을 하지 않았습니다.

```bash
kubectl get gatewayclass
kubectl -n day02 get gateway application-gateway          # PROGRAMMED True
kubectl -n day02 describe httproute application-route     # Conditions: Accepted True, ResolvedRefs True
```

### Q9. Traffic Splitting — 0/10
1. Service 이름이 `api-v1`, `api-v2`입니다. `app-v1`, `app-v2`여야 합니다.
2. Service에 selector와 Pod가 없습니다. "두 응답을 구분 가능"하려면 v1/v2가 서로 다른 내용을 응답하는 Pod가 있어야 합니다.
3. `weigh` → **`weight`**. 오타 필드는 strict 검증에서 거부되고, 검증을 끄면 무시되어 기본값 1:1(50/50)로 나뉩니다.
4. `parentRefs.name: exist-gateway`는 GatewayClass 이름입니다. 연결할 대상은 **Gateway**(`application-gateway`)입니다.
5. HTTPRoute에 namespace가 없습니다.

```bash
for v in v1 v2; do
  kubectl -n day02 create deploy app-$v --image=nginx:alpine -- sh -c "echo $v > /usr/share/nginx/html/index.html && nginx -g 'daemon off;'"
  kubectl -n day02 expose deploy app-$v --port=80
done
```
```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: canary-route
  namespace: day02
spec:
  parentRefs:
  - name: application-gateway
  hostnames:
  - canary.example.com
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - name: app-v1
      port: 80
      weight: 80
    - name: app-v2
      port: 80
      weight: 20
```
```bash
GW=$(kubectl -n day02 get gateway application-gateway -o jsonpath='{.status.addresses[0].value}')
for i in $(seq 50); do curl -s -H 'Host: canary.example.com' http://$GW/; done | sort | uniq -c   # 약 40:10
```

### Q10. DNS Resolution — 1/10 (문제 해설)
**문제의 의도:** 세 가지 정보를 조회해서 **kubectl을 실행하는 머신의 `/tmp` 파일**로 저장하는 문제입니다. YAML 한 개로 끝나는 문제가 아니라 명령 3개가 답입니다.
- `nginx:1.14.2` 이미지에는 `nslookup`이 없습니다. DNS 확인용 Pod는 busybox가 적합합니다.
- Pod에 namespace가 없습니다.

```bash
kubectl -n day02 run dns-check --image=busybox:1.36 -- sleep 3600

# 1) ClusterIP (값만)
kubectl -n day02 get svc backend-service -o jsonpath='{.spec.clusterIP}' > /tmp/backend-ip.txt

# 2) FQDN 조회 결과
kubectl -n day02 exec dns-check -- nslookup backend-service.day02.svc.cluster.local > /tmp/service-dns.txt

# 3) Pod 내부 DNS 설정
kubectl -n day02 exec dns-check -- cat /etc/resolv.conf > /tmp/resolv-conf.txt

cat /tmp/backend-ip.txt /tmp/service-dns.txt /tmp/resolv-conf.txt
```
2)의 결과 IP가 1)의 ClusterIP와 같아야 하고, 3)에는 `nameserver <CoreDNS IP>`와 `search day02.svc.cluster.local svc.cluster.local cluster.local`이 보여야 합니다.

---

## 총평
- NetworkPolicy의 namespaceSelector(Q5)와 Ingress/HTTPRoute 규칙 문법(Q7·Q8)은 정확합니다. 문법은 알고 있습니다.
- 감점은 거의 **예제 값 미수정**, **selector ↔ label 불일치**, **실제 통신 확인 생략**에서 나왔습니다.
- Q6·Q10처럼 의도가 안 잡히는 문제는 문제 문장을 "무엇을 만들고, 어떻게 검증하나"로 나눠 읽어 보세요. 마지막 줄의 "검증하시오/저장하시오"가 사실상 채점 기준입니다.
- 다음 회차 목표: Service를 만들 때마다 `kubectl get endpoints` 확인하기, busybox에는 항상 `sleep 3600` 넣기.
