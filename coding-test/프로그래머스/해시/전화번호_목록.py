def solution(phone_book):
    answer = True
    numbers = sorted(phone_book)
    print(phone_book)

    for i in range(len(numbers)-1):
        current = numbers[i]
        next = numbers[i+1]
        if next.startswith(current): 
            answer = False
            break
    return answer

phone_book = ["119", "97674223", "1195524421"]

answer = solution(phone_book)
print(answer)