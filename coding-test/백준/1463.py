# 1로 만들기
# https://acmicpc.net/problem/1463
X = int(input())

dp = [0] * (X + 1)  # dp[1]은 0번

# X의 경우까지 모든 경우의 수를 dp에 기입한다.
for i in range(2, X + 1):
    # 1을 빼는 경우는 항상 가능하다.
    dp[i] = dp[i - 1] + 1

    if i % 2 == 0:
        dp[i] = min(dp[i], dp[i // 2] + 1)

    if i % 3 == 0:
        dp[i] = min(dp[i], dp[i // 3] + 1)

print(dp[X])