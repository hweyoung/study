
# 앞선 기능들이 모두 작업이 되어야 배포가 가능
# speeds는 한 사람이 처리할 수 있는 작업 속도를 의미함

def solution(progresses, speeds):
    answer = []
    release_day = 0

    for progress, speed in zip(progresses, speeds):
        day = (100 - progress + speed - 1) // speed
        print(day)
        if not answer or day > release_day:
            release_day = day
            answer.append(1)
        else:
            answer[-1] += 1
    return answer

# progresses = [95, 90, 99, 99, 80, 99]
# speeds = [1, 1, 1, 1, 1, 1]

# progresses = [93, 30, 55]
# speeds = [1, 30, 5] 

progresses = [93, 30, 55, 99, 80, 99]
speeds = [1, 30, 5] 

print(solution(progresses, speeds))
