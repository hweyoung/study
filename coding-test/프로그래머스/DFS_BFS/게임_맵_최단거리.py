from collections import deque
def solution(maps):
    n,m = len(maps), len(maps[0])
    queue = deque([(0,0)])

    distance = [[-1] * n for _ in range(m)]
    distance[0][0] = 1 # 방문한 곳은 1 처리 

    while queue:
        x, y = queue.popleft()
        print(x,y)
        if (x, y) == (n-1, m-1): return distance[x][y]
        for dx, dy in [(0,-1), (0, 1), (-1, 0), (1, 0)] : #상하좌우 좌표
            nx, ny = x+dx, y+dy
            if 0 <= nx < n and 0 <= ny < m and distance[nx][ny] != 1 and maps[nx][ny] != 0:
                queue.append((nx, ny))
                distance[nx][ny] = distance[x][y] + 1

    return -1

maps = [
    [1,0,1,1,1],
    [1,0,1,0,1],
    [1,0,1,1,1],
    [1,1,1,0,1],
    [0,0,0,0,1]
]

print(solution(maps))

# [(r-1,c-1),   (r-1,c),    (r-1,c+1)]
# [(r,c-1),     (r,c),      (r,c+1)]
# [(r+1,c-1),   (r+1,c),    (r+1,c+1)]