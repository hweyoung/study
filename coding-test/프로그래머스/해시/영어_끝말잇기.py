def solution(n, words):
    seen = set()

    for w, word in enumerate(words):
        
        repeated = word in seen
        break_word = w > 0 and words[w-1][-1] != words[w][0]

        if repeated or break_word:
            person = w % n + 1
            turn = w // n + 1
            return [person, turn]

        seen.add(word)
    
    return [0,0]


n = 2
# words = ["tank", "kick", "know", "wheel", "land", "dream", "mother", "robot", "tank"]
words = ["hello", "one", "even", "never", "now", "world", "draw"]
print(solution(n, words))