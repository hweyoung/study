def solution(s):
    answer = []
    last_seen = {}

    arr = enumerate(s)
    for i, char in arr:
        print(i, char)
        if char in last_seen:
            answer.append(i-last_seen[char])
        else:
            answer.append(-1)
        last_seen[char]=i
    return answer

s="banana"
print(solution(s))