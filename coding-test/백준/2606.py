# 바이러스 (BFS/DFS)
# https://acmicpc.net/problem/2606
from collections import deque

num = int(input())
connection_num = int(input())


# 양방향 감염일 수 있음
connection = [[] for _ in range(num + 1)]

for c in range(connection_num):
    start, end = map(int, input().split())
    connection[start].append(end)
    connection[end].append(start)


virus_connect = {1}
queue = deque([1])

while queue:
    print(queue)
    print(virus_connect)
    current = queue.popleft()
    for neighbor in connection[current]:
        if neighbor not in virus_connect:
            print("add neighbor", neighbor)
            queue.append(neighbor)
            virus_connect.add(neighbor)

print(len(virus_connect)-1)

