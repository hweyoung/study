def solution(numbers):
    answer = ''

    arr = list(map(str, numbers))
    arr.sort(key=lambda x: x * 4, reverse=True)
    answer = "".join(arr)
    
    return answer


numbers = [3, 30, 34, 5, 9]
print(solution(numbers))