# 제일 긴 배열부터 시작하기 
def solution(s):
    answer = []
    seen = set()

    arr1 = s[2:-2].split("},{")

    arr2 = []
    for arr in arr1:
        arr2.append(arr.split(","))

    for group in sorted(arr2, key=len):
        for num in group:
            if num not in seen:
                answer.append(int(num))
                seen.add(num)

    return answer


input = "{{2},{2,1},{2,1,3},{2,1,3,4}}"
# input = "{{20,111},{111}}"	
# input = "{{1,2,3},{2,1},{1,2,4,3},{2}}"	
# input = "{{4,2,3},{3},{2,3,4,1},{2,3}}"	
print(solution(input))