# Day 4. Application Troubleshooting

- 학습 목표: Pod, Service, Storage, DNS 장애 분석
- Namespace: `day04`
- 제한 시간: 120분 / 배점 100점
- 원본: [archive/day4.md](../archive/day4.md)

이날부터는 문제 제목에서 장애 원인을 알려 주지 않습니다. 현상과 복구 조건만 보고 직접 원인을 찾으세요.

## 시작하기

```bash
bash day04/setup.sh          # 장애 주입 (다시 실행하면 처음 상태로 초기화)
bash day04/verify.sh         # 전체 채점 (재시작 여부를 지켜보느라 1~2분)
bash day04/verify.sh q7      # 한 문제만 채점
bash day04/cleanup.sh        # 정리
```

| 문제의 이름 | 실제 노드 |
| --- | --- |
| worker-01 | `node01` |
| worker-02 | `controlplane` |

**자주 쓰는 진단 순서**: `get` → `describe`(Events) → `logs` / `logs --previous` → `get -o yaml`

| 번호 | 대상 리소스 | 권장 시간 | 배점 |
| --- | --- | --- | --- |
| 1 | schedule-app | 10분 | 10 |
| 2 | payment-api | 10분 | 10 |
| 3 | web-server | 10분 | 10 |
| 4 | frontend | 10분 | 10 |
| 5 | backend-service | 10분 | 10 |
| 6 | api-service | 10분 | 10 |
| 7 | dns-client | 15분 | 15 |
| 8 | api-hpa | 15분 | 15 |
| 9 | database | 10분 | 5 |
| 10 | worker-app | 10분 | 5 |

---

## Q1. schedule-app (10점)

**현상**
- `schedule-app` Deployment의 Pod가 모두 Pending
- 모든 노드는 Ready, 다른 Deployment는 정상

**복구 조건**
- Replicas 3개 모두 Running/Ready
- 노드의 기존 Label과 Taint는 **그대로 유지** (노드를 고치지 말 것)
- 다른 워크로드 삭제 금지

## Q2. payment-api (10점)

**현상**
- `payment-api` Deployment가 반복적으로 재시작
- 이미지 다운로드는 정상

**복구 조건**
- Image 유지, Replicas 2 정상화, 반복 재시작 없음
- 기존 환경 변수 유지 (삭제·이름 변경 금지)

## Q3. web-server (10점)

**현상**
- `web-server` Deployment가 정상 실행되지 않음 (nginx 기반 웹 서버)

**복구 조건**
- Image `nginx:alpine`, Replicas 3
- 모든 Pod Running/Ready

> 원인이 하나가 아닐 수 있습니다.

## Q4. frontend (10점)

**현상**
- `frontend` Pod는 Running이지만 Ready가 되지 않음
- 컨테이너 안에서 웹 서버는 정상 응답
- Service `frontend-svc`로 접근 불가

**복구 조건**
- 기존 Health Check 설정 제거 금지
- 모든 Pod Ready, `frontend-svc`로 HTTP 성공

## Q5. backend-service (10점)

**현상**
- `backend` Deployment의 Pod는 정상, Pod IP로 직접 접근 성공
- `backend-service`로 접근 실패

**복구 조건**
- Service 이름과 ClusterIP 유지 (삭제 후 재생성 금지)
- Deployment 변경 금지
- `backend-service`로 HTTP 성공

## Q6. api-service (10점)

**현상**
- `api-service`에 Endpoint가 있고 DNS 조회도 정상
- HTTP 요청 시 Connection Refused

**복구 조건**
- Deployment `api` 변경 금지
- Service 이름과 Service Port(80) 유지
- `api-service`로 HTTP 성공

## Q7. dns-client (15점)

**현상**
- `dns-client` Pod에서 Service IP로는 `web-target`에 접근 가능
- Service 이름으로는 실패
- 다른 Namespace에서는 DNS 조회 정상

**복구 조건**
- `dns-client`에서 `http://web-target.day04.svc.cluster.local` 요청 성공
- 클러스터 DNS 설정(CoreDNS) 변경 금지
- 기존 네트워크 접근 제한 정책 유지 (정책 삭제 금지, 외부 통신은 계속 차단)

## Q8. api-hpa (15점)

**현상**
- `api-hpa`의 CPU 사용률이 `<unknown>`
- Metrics Server는 정상
- CPU 부하가 늘어도 Replica가 늘지 않음

**복구 조건**
- HPA의 Target과 CPU 목표 사용률 유지
- CPU metric 정상 수집
- 부하를 줘서 Replica가 늘어나는지 확인 (직접 확인, 채점 제외)

## Q9. database (5점)

**현상**
- `database` Pod가 Pending
- 연결된 PVC `database-pvc`가 Bound가 되지 않음

**복구 조건**
- PVC 이름, 요청 용량(1Gi), AccessMode 유지
- PVC Bound, Pod Running

## Q10. worker-app (5점)

**현상**
- `worker-app` Pod가 일정 시간 뒤 반복 종료
- 애플리케이션 자체의 오류 로그는 없음

**복구 조건**
- Image와 실행 명령어 유지
- Memory Limit 제거 금지, **256Mi 이하**로 설정
- 반복 종료 해결
