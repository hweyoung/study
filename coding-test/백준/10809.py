# 알파벳찾기
# 알파벳 소문자로만 이루어진 단어 S가 주어진다. 각각의 알파벳에 대해서, 단어에 포함되어 있는 경우에는 처음 등장하는 위치를, 포함되어 있지 않은 경우에는 -1을 출력하는 프로그램을 작성하시오.

def solution(str):
    arr = []
    for a in "abcdefghijklmnopqrstuvwxyz":
        arr.append(a)
    print(arr)

    answer = [-1] * len(arr)
    i = 0
    for i, s in enumerate(str):
        for j, a in enumerate(arr):
            if s is a:
                answer[j] = i
                print(s, j)
    
    print(answer)
    
    # 정답
    # answer = []
    # for s in "abcdefghijklmnopqrstuvwxyz":
    #     position = str.find(s)
    #     answer.append(position)
    # print(answer)

solution(input().strip())
# s = 'baekjoon'
# solution(s)