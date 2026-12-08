def solution(array, commands):
    answer = []
    
    for command in commands:
        i, j, k = command
        subarray = array[i-1:j]
        answer.append(sorted(subarray)[k-1])
    
    return answer



array = [1, 5, 2, 6, 3, 7, 4]
commands = [[2, 5, 3], [4, 4, 1], [1, 7, 3]]
solution(array, commands)
