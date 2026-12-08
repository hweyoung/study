def solution(participant, completion):
    answer = ''
    participant.sort()
    completion.sort()

    for i in range(len(participant)):
        if participant[i-1] != completion[i-1]:
            answer = participant[i-1]
            break
    return answer


participant = ["leo", "kiki", "eden"]
completion = ["eden", "kiki"]
solution(participant, completion)