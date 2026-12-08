from collections import deque

def solution(arr):
    answer = []
    
    for num in arr:
        if not answer or answer[-1] != num:
            answer.append(num)

    return answer


arr = [1,1,3,3,0,1,1]
print(solution(arr))