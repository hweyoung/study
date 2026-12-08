def solution(words, n):
    answer = []
    for word in words : 
        print(sort_key(word, n))
    answer = sorted(words, key=lambda word: (word[n], word))
    return answer

def sort_key(word, n):
    return (word[n], word)

strings = ["sun", "bed", "car"]
n = 2

print(solution(strings, n))
