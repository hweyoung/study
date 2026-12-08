
# 일부 테케만 통과 ㅠ
def solution(answers):
    n = 5
    persons = [
        [1,2,3,4,5] * n,
        [2,1,2,3,2,4,2,5] * n,
        [3,3,1,1,2,2,4,4,5,5] * n
    ]

    count = {}

    for num, picks in enumerate(persons):
        for answer, pick in zip(answers, picks):
            if answer == pick:
                print(answer, pick)
                count[num] = count.get(num, 0) + 1

    answer = []

    all = sorted(count.items(), key=lambda x:x[1], reverse=True)
    for i in all:
        answer.append(i[0] + 1)
    
    return answer

# answers = [1,2,3,4,5]
answers = [1,3,2,4,2]
# answers = [2,1,2,3,2,4,2,5]
print(solution(answers))