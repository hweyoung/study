#!/usr/bin/env bash
# Killercoda에 붙여넣을 번들 만들기 (로컬 Mac에서 실행)
#   bash tools/make-bundle.sh day02        → dist/day02-bundle.txt
#   bash tools/make-bundle.sh all          → 7개 전부
# 번들 = lib + 해당 Day 폴더(answers 제외)를 압축해 base64로 만든 셸 명령입니다.
#   Killercoda 터미널에 파일 내용 전체를 붙여넣으면 ~/cka 에 풀립니다.
# standalone = lib/common.sh 를 각 스크립트 안에 넣은 단독 실행 버전입니다.
#   dist/standalone/<세트>/{setup,verify,cleanup}.sh — 파일 하나만 옮겨도 실행됩니다.
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TARGETS=("$@")
[ "${1:-}" = all ] && TARGETS=(day01 day02 day03 day04 day05 mock-exam01 mock-exam02)
[ ${#TARGETS[@]} -eq 0 ] && { echo "사용법: bash tools/make-bundle.sh <day01|...|mock-exam02|all>"; exit 1; }
mkdir -p "$ROOT/dist"

for T in "${TARGETS[@]}"; do
  [ -d "$ROOT/$T" ] || { echo "없는 폴더: $T"; exit 1; }
  OUT="$ROOT/dist/$T-bundle.txt"
  {
    echo "mkdir -p ~/cka && cd ~/cka && base64 -d > /tmp/cka.tgz <<'CKA_BUNDLE_END'"
    COPYFILE_DISABLE=1 tar cf - -C "$ROOT" --exclude answers --exclude '.DS_Store' lib "$T" | gzip -9 | base64 | fold -w 76
    echo "CKA_BUNDLE_END"
    echo "tar xzf /tmp/cka.tgz -C ~/cka 2>/dev/null; cd ~/cka && echo '[OK] ~/cka/$T 준비 완료' && ls $T"
  } > "$OUT"
  echo "$OUT ($(wc -l < "$OUT") 줄)"

  SA="$ROOT/dist/standalone/$T"
  rm -rf "$SA"; mkdir -p "$SA"
  cp "$ROOT/$T/questions.md" "$SA/"
  for S in setup verify cleanup; do
    awk -v lib="$ROOT/lib/common.sh" '
      /^# >>> cka-lib/ {
        print "case \"${BASH_VERSION:-}:${SHELLOPTS:-}\" in :*|*posix*) exec bash \"$0\" \"$@\";; esac   # sh로 실행해도 bash로 다시 실행"
        print "# ---------------- lib/common.sh (내장) ----------------"
        while ((getline l < lib) > 0) if (l !~ /^#!/) print l
        print "# ---------------- lib/common.sh 끝 ----------------"
        skip=1; next }
      /^# <<< cka-lib/ { skip=0; next }
      !skip' "$ROOT/$T/$S.sh" > "$SA/$S.sh"
    chmod +x "$SA/$S.sh"
    bash -n "$SA/$S.sh" || { echo "문법 오류: $SA/$S.sh"; exit 1; }
  done
  echo "$SA/ (standalone)"
done
