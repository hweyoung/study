
depth = int(input())
triangle = []


for i in range(depth):
    triangle.append(map(int, input().split()))

print(list(triangle[1]))

dp = [0] * len(depth + 1)
dp[0] = triangle[0]

for i in range(1, depth):
    dp[i] = max(dp[i-1] + triangle[i-1], dp[i-1] + triangle[i])

print(dp[depth])