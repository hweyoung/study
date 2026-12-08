# CKA 7일 실습

Killercoda Kubernetes playground에서 매번 새로 시험 환경을 만들고, 풀고, 자동 채점하는 구성입니다. playground는 1시간마다 초기화되므로 **각 Day의 `setup.sh`가 그날 필요한 모든 것을 처음부터 다시 만듭니다.**

```
cka-practice/
├── README.md
├── lib/common.sh          # 공통 함수 (노드 매핑, 애드온 설치, 채점 프레임워크)
├── day01/                 # Workloads & Scheduling
│   ├── questions.md       #   문제 (실습 환경에 맞게 구체화)
│   ├── setup.sh           #   환경 구성 / 장애 주입
│   ├── verify.sh          #   자동 채점
│   ├── cleanup.sh         #   정리 → 처음부터 다시
│   └── answers/           #   내 답안과 채점 기록 (번들에는 포함 안 됨)
├── day02/                 # Services & Networking
├── day03/                 # Cluster Architecture & Storage
├── day04/                 # Application Troubleshooting
├── day05/                 # Cluster Troubleshooting (문제별 장애 주입)
├── mock-exam01/           # 실전 모의고사 1회차
├── mock-exam02/           # 실전 모의고사 2회차
├── archive/               # 원본 문제 (day1.md ~ day7.md)
├── tools/make-bundle.sh   # Killercoda 붙여넣기용 번들 생성
└── dist/                  # 생성된 번들
```

## Killercoda에서 시작하기

1. [killercoda.com/playgrounds](https://killercoda.com/playgrounds)에서 **Kubernetes** playground(노드 2대)를 엽니다.
2. 파일을 옮깁니다. 둘 중 편한 방법을 쓰세요.
   - **번들 붙여넣기 (추천)**: `dist/day02-bundle.txt`처럼 그날의 파일을 열어 **전체 내용**을 Killercoda 터미널에 붙여넣습니다. `~/cka`에 `lib/`와 `day02/`가 풀립니다.
   - **GitHub**: 이 폴더를 GitHub 저장소로 올려 두었다면 `git clone <저장소 URL> ~/cka`.
   - **파일 하나씩 (vim 등)**: `dayNN/*.sh`는 `lib/common.sh`가 옆에 있어야 동작합니다. 파일만 따로 옮길 때는 lib가 들어 있는 `dist/standalone/<세트>/` 의 파일을 쓰세요. vim에 붙여넣을 때는 먼저 `:set paste`.
3. 실행합니다.
   ```bash
   cd ~/cka
   bash day02/setup.sh        # 환경 구성
   cat day02/questions.md     # 문제 확인 (로컬 에디터로 봐도 됨)
   bash day02/verify.sh       # 채점
   bash day02/verify.sh q6    # 한 문제만 채점
   bash day02/cleanup.sh      # 처음부터 다시
   ```

`sh setup.sh`로 실행해도 스크립트가 알아서 bash로 다시 실행하지만, 되도록 `bash`로 실행하세요.

스크립트를 수정했다면 번들을 다시 만드세요: `bash tools/make-bundle.sh all` (standalone도 함께 다시 만들어집니다)

## Day별 진행 방식

| 폴더 | setup이 하는 일 | 특이사항 |
| --- | --- | --- |
| day01 | metrics-server, 노드 2대 준비 | |
| day02 | IngressClass, GatewayClass, 기존 Gateway(`infra/lab-gateway`) | 채점이 실제 통신을 확인해서 2~4분 |
| day03 | `node01` 디렉터리, 확장 가능한 StorageClass(OpenEBS LVM), metrics-server 제거 | setup 3~5분 |
| day04 | 고장 난 워크로드 10개 주입 | setup을 다시 실행하면 장애 초기화 |
| day05 | `bash day05/setup.sh q1`처럼 **문제마다 하나씩** 주입 | 못 풀면 `cleanup.sh`가 자동 복구 |
| mock-exam01 | Q1~Q12, Q15 환경. Q13·Q14 장애는 `setup.sh q13`/`q14`로 나중에 주입 | |
| mock-exam02 | Q1~Q11 환경. Q12~Q15는 `setup.sh q12` ~ `q15`로 주입 | Q15(업그레이드)는 실험적 |

## 이 환경과 원본 문제의 차이

- **노드 이름**: Killercoda는 `controlplane` + `node01` 2대입니다. setup이 control-plane taint를 제거해 두 노드 모두 worker처럼 씁니다. 각 `questions.md` 상단에 `worker-01 → node01`, `worker-02 → controlplane` 같은 매핑이 있습니다.
- **별도 클러스터(context)**: 원본의 `cka-node-fault`, `cka-control-fault` 같은 별도 클러스터는 "나중에 장애 주입"으로 대신합니다.
- **채점 방식**: 문제마다 여러 항목을 확인하고, `배점 × 통과 항목 / 전체 항목`(내림)으로 부분 점수를 줍니다.
- **NetworkPolicy**: playground의 CNI가 NetworkPolicy를 지원하지 않으면 setup이 경고합니다. 그 경우 "차단" 항목 채점이 정확하지 않습니다.

## 주의

- 스크립트는 문법 검사와 매니페스트 스키마 검사(로컬 클러스터 dry-run)만 거쳤고, **Killercoda에서 실제로 실행해 보지는 않았습니다.** 처음 돌릴 때 `[WARN]`이나 이상한 FAIL이 나오면 출력과 함께 알려 주세요.
- 장애 주입 스크립트는 노드의 kubelet, containerd, Static Pod 매니페스트를 직접 바꿉니다. **Killercoda 같은 일회용 환경에서만** 실행하세요.
