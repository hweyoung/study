# 숫자 카드 2
# 숫자 카드는 정수 하나가 적혀져 있는 카드이다. 상근이는 숫자 카드 N개를 가지고 있다. 정수 M개가 주어졌을 때, 이 수가 적혀있는 숫자 카드를 상근이가 몇 개 가지고 있는지 구하는 프로그램을 작성하시오.

N = int(input()) # 카드 개수
allCard = list(map(int, input().split())) # 전체 카드
M = int(input()) # 카드 개수
sanCard = list(map(int, input().split())) # 상근이가 가진 카드

count = {}
answer = []

for a in allCard:
    count[a] = count.get(a, 0) + 1

for card in sanCard:
    answer.append(count.get(card, 0))

print(*answer)