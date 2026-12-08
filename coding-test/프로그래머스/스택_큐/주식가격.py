# 처음 가격이 떨어지는 시점까지 시간을 체크함

def solution(prices):
    answer = [0] * len(prices)

    # 각 시점의 가격을 기준으로 잡는다.
    for start, price in enumerate(prices):
        # 기준 시점의 바로 다음 가격을 확인한다.
        for end in range(start+1, len(prices)):
            # 가격이 처음 떨어진 시점까지 경과 시간에 포함한다.
            answer[start] += 1
            # 기준 가격보다 처음 낮아지는 시점에 이 시점의 계산을 끝낸다.
            if prices[end] < price:
                break
    return answer

prices = [1, 2, 3, 2, 3]
print(solution(prices))

# p : [1, 2, 3, 2, 3]
# c : [1, 2, 3, 2, 3]