from collections import deque

start, target = map(int, input().split())

limit = 100_000
distance = [-1] * (limit + 1)
distance[start] = 0

queue = deque([start])

while queue:
    x = queue.popleft()
    if x == target:
        print(distance[x])
        break
    for next_x in (x-1, x+1, x*2):
        if 0 <= next_x < limit and distance[next_x] == -1:
            distance[next_x] = distance[x] + 1
            queue.append(next_x)
