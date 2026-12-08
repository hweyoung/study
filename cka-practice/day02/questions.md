# Day 2. Services & Networking

- 학습 목표: Kubernetes 네트워크 리소스 구성 및 통신 검증
- Namespace: `day02` (Q5만 별도 namespace)
- 제한 시간: 120분 / 배점 100점
- 원본: [archive/day2.md](../archive/day2.md)

## 시작하기

```bash
bash day02/setup.sh          # 환경 구성 (3~5분)
bash day02/setup.sh info     # 접속 정보(NODE_IP, INGRESS_PORT, LAB_GW_PORT) 다시 보기
bash day02/verify.sh         # 전체 채점 (실제 통신 확인, 2~4분)
bash day02/verify.sh q6      # 한 문제만 채점
bash day02/cleanup.sh        # 내가 만든 리소스 삭제 → 처음부터 다시
```

setup이 출력한 `export NODE_IP=... INGRESS_PORT=... LAB_GW_PORT=...` 줄을 터미널에 붙여넣어 두면 아래 완료 기준 명령을 그대로 쓸 수 있습니다.

**setup이 미리 만들어 두는 것** (문제에서 "기존 ○○"라고 부르는 것)
- IngressClass 1개 — 이름은 직접 조회 (Q7)
- GatewayClass 1개 — 이름은 직접 조회 (Q8)
- Gateway `lab-gateway` — namespace는 직접 조회 (Q9)

**공통 규칙**
- 테스트용 클라이언트 Pod는 `busybox:1.36`에 `sleep 3600`으로 띄웁니다.
- 일회용 테스트: `kubectl -n day02 run tmp --rm -it --image=busybox:1.36 --restart=Never -- sh`
- 의존 관계: Q6은 Q4의 `backend` Pod를, Q8·Q10은 Q7의 `backend-service`를 사용합니다.

| 번호 | 문제 유형 | 권장 시간 | 배점 |
| --- | --- | --- | --- |
| 1 | NodePort Service | 5분 | 5 |
| 2 | Multi-port Service | 5분 | 5 |
| 3 | Headless Service | 10분 | 10 |
| 4 | NetworkPolicy Ingress | 10분 | 10 |
| 5 | NetworkPolicy Namespace | 10분 | 10 |
| 6 | NetworkPolicy Egress | 15분 | 15 |
| 7 | Ingress | 10분 | 10 |
| 8 | Gateway & HTTPRoute | 15분 | 15 |
| 9 | Gateway Traffic Splitting | 15분 | 10 |
| 10 | DNS Resolution | 15분 | 10 |

---

## Q1. NodePort Service (5점)

| 리소스 | 조건 |
| --- | --- |
| Deployment `web` | `nginx:alpine`, replicas 3, Pod label `app=web` |
| Service `web-nodeport` | NodePort, port 80 → targetPort 80, nodePort **30080** |

**완료 기준**: `curl -s http://$NODE_IP:30080 | grep title` → `<title>Welcome to nginx!</title>`

## Q2. Multi-port Service (5점)

Pod `multi-app` (label `app=multi-app`)

| 컨테이너 | image | 수신 포트 | 응답 본문 |
| --- | --- | --- | --- |
| `web` | `nginx:alpine` | 80 | nginx 기본 페이지 |
| `admin` | `busybox:1.36` | 8080 | `admin` |

Service `multi-service` (ClusterIP)

| Port Name | Service Port | Target Port |
| --- | --- | --- |
| http | 80 | 80 |
| admin | 8080 | 8080 |

<details><summary>힌트</summary>

- 한 Pod 안의 컨테이너는 네트워크(포트)를 공유합니다.
- busybox에는 웹 서버 `httpd -f -p <포트> -h <디렉터리>`가 있습니다.
</details>

**완료 기준**: Pod `2/2 Running`(재시작 0), `wget -qO- multi-service:8080` → `admin`

## Q3. Headless Service (10점)

| 리소스 | 조건 |
| --- | --- |
| Service `database-headless` | Headless, port 6379 (name `redis`), selector `app=database` |
| StatefulSet `database` | `redis:7-alpine`, replicas 2, Pod label `app=database` |

**완료 기준**: `nslookup database-0.database-headless.day02.svc.cluster.local` → Pod IP (database-1도 동일)

## Q4. NetworkPolicy — Ingress (10점)

| Pod | Label | Image | Command |
| --- | --- | --- | --- |
| `frontend` | `app=frontend` | `busybox:1.36` | `sleep 3600` |
| `backend` | `app=backend` | `nginx:alpine` | (기본) |
| `test-client` | `app=test` | `busybox:1.36` | `sleep 3600` |

NetworkPolicy `allow-frontend`
- `backend`에 적용, `frontend`에서 오는 TCP 80만 허용, 나머지 차단

**완료 기준** (`BIP=$(kubectl -n day02 get pod backend -o jsonpath='{.status.podIP}')`)
- `kubectl -n day02 exec frontend -- wget -qO- -T 3 http://$BIP` → nginx 페이지
- `kubectl -n day02 exec test-client -- wget -qO- -T 3 http://$BIP` → `download timed out`

## Q5. NetworkPolicy — Namespace (10점)

1. Namespace `trusted`, `untrusted`, `application` 생성
2. `trusted`에 label `access=allowed`
3. `application`에 Pod `api` (`nginx:alpine`, label `app=api`)
4. `application`에 NetworkPolicy `allow-trusted`
   - 대상 `app=api`
   - `access=allowed` Namespace의 Pod만 TCP 80 허용 (같은 `application` 포함 그 외는 차단)

**완료 기준**: `trusted`의 Pod → api:80 성공, `untrusted`의 Pod → timeout

## Q6. NetworkPolicy — Egress (15점)

Pod `restricted-client` (`busybox:1.36`, `sleep 3600`, label `app=restricted-client`)

NetworkPolicy `restricted-egress`로 **나가는** 트래픽 제한

| 목적지 | 허용 |
| --- | --- |
| 클러스터 DNS (kube-system CoreDNS, UDP·TCP 53) | O |
| Q4의 `backend` Pod, TCP 80 | O |
| 그 외 (인터넷 포함) | X |

- `restricted-client` → `backend:80`이 **실제로 성공**해야 함
- Q4의 `allow-frontend`는 수정 금지 (Q4 완료 기준 유지)

**완료 기준**
- `kubectl -n day02 exec restricted-client -- nslookup kubernetes.default.svc.cluster.local` → 조회됨
- `kubectl -n day02 exec restricted-client -- wget -qO- -T 3 http://$BIP` → nginx 페이지
- `kubectl -n day02 exec restricted-client -- wget -qO- -T 3 http://example.com` → `download timed out`

## Q7. Ingress (10점)

`hashicorp/http-echo:1.0`은 `-text`로 준 문자열을 모든 경로에 응답하며 5678 포트를 수신합니다.

| Deployment | image | args | Service | Port → Target |
| --- | --- | --- | --- | --- |
| `frontend-app` | `hashicorp/http-echo:1.0` | `-text=frontend` | `frontend-service` | 80 → 5678 |
| `backend-app` | `hashicorp/http-echo:1.0` | `-text=backend` | `backend-service` | 80 → 5678 |

**기존 IngressClass**를 사용해 Ingress `application-ingress` 생성

| Host | Path | PathType | Backend |
| --- | --- | --- | --- |
| app.example.com | /frontend | Prefix | frontend-service:80 |
| app.example.com | /backend | Prefix | backend-service:80 |

**완료 기준**: `curl -s -H 'Host: app.example.com' http://$NODE_IP:$INGRESS_PORT/frontend` → `frontend`

## Q8. Gateway API — Gateway 및 HTTPRoute (15점)

**기존 GatewayClass**로 Gateway 생성

| 항목 | 값 |
| --- | --- |
| Name | `application-gateway` (namespace `day02`) |
| Listener | name `http`, HTTP, port 80 |

HTTPRoute `application-route`

| 항목 | 값 |
| --- | --- |
| Parent | `application-gateway` |
| Hostname | `api.example.com` |
| Path | `/api` (PathPrefix) |
| Backend | `backend-service:80` |

**완료 기준**
- `kubectl -n day02 get gateway application-gateway` → PROGRAMMED `True`
- `kubectl -n day02 describe httproute application-route` → Accepted `True`, ResolvedRefs `True`
- `curl -s -H 'Host: api.example.com' http://$NODE_IP:<GW_PORT>/api` → `backend`

## Q9. Gateway API — Traffic Splitting (10점)

| Deployment | image | args | Service | Port → Target |
| --- | --- | --- | --- | --- |
| `app-v1` | `hashicorp/http-echo:1.0` | `-text=v1` | `app-v1` | 80 → 5678 |
| `app-v2` | `hashicorp/http-echo:1.0` | `-text=v2` | `app-v2` | 80 → 5678 |

**기존 Gateway `lab-gateway`**(namespace는 직접 확인)에 연결되는 HTTPRoute `canary-route`를 `day02`에 생성

| 항목 | 값 |
| --- | --- |
| Hostname | `canary.example.com` |
| Path | `/` (PathPrefix) |
| 가중치 | app-v1 **80** / app-v2 **20** |

**완료 기준**: `for i in $(seq 100); do curl -s -H 'Host: canary.example.com' http://$NODE_IP:$LAB_GW_PORT/; echo; done | sort | uniq -c` → v1 약 80, v2 약 20

## Q10. DNS Resolution (10점)

Pod `dns-check` (`busybox:1.36`, `sleep 3600`)

**터미널(controlplane)의 파일**로 저장

| 파일 | 내용 |
| --- | --- |
| `/tmp/backend-ip.txt` | `backend-service`의 ClusterIP — IP 한 줄만 |
| `/tmp/service-dns.txt` | `dns-check` 안에서 `backend-service.day02.svc.cluster.local` 조회 결과 |
| `/tmp/resolv-conf.txt` | `dns-check`의 `/etc/resolv.conf` |
