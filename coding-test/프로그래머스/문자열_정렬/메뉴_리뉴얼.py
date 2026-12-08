# 최소 2명 이상의 손님에게서 주문한 구성 포함
# course는 코스의 메뉴 개수 
# 각 조합이 들어갈 수 있는걸, seen에 넣은 뒤 2개 이상인 조합을 찾기
from itertools import combinations
from collections import Counter

from itertools import combinations
from collections import Counter


def solution(orders, course):
    answer = []

    # 1. 코스 메뉴 개수별 반복
    for n in course:
        menus = []

        # 2. 각 손님의 주문 메뉴 확인
        for order in orders:

            # 3. 정렬 후 가능한 조합 생성
            for combo in combinations(sorted(order), n):
                menus.append("".join(combo))

        # 4. 메뉴별 주문 횟수 집계
        counter = Counter(menus)

        # 5. 가장 많이 주문된 횟수 확인
        max_count = max(counter.values(), default=0)

        # 6. 조건에 맞는 메뉴 추출
        for menu, count in counter.items():
            if count == max_count and count >= 2:
                answer.append(menu)

    # 7. 사전순 정렬
    return sorted(answer)


orders = ["ABCFG", "AC", "CDE", "ACDE", "BCFG", "ACDEH"]
course = [2,3,4]
print(solution(orders, course))