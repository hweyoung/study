
def solution(cacheSize, cities):
    answer = 0
    caches = []

    HIT = 1
    MISS = 5

    if cacheSize == 0:
        return len(cities) * MISS

    for city in cities:
        city = city.lower()
        if city in caches:
            caches.remove(city)
            caches.append(city)
            answer += HIT
        else:
            if len(caches) >= cacheSize:
                del caches[0]
            caches.append(city)  
            answer += MISS
    
    return answer


cacheSize = 3
cities = ["Jeju", "Pangyo", "Seoul", "NewYork", "LA", "Jeju", "Pangyo", "Seoul", "NewYork", "LA"]
# cities = 	["Jeju", "Pangyo", "Seoul", "Jeju", "Pangyo", "Seoul", "Jeju", "Pangyo", "Seoul"]
# cities = ["Jeju", "Pangyo", "Seoul", "NewYork", "LA", "SanFrancisco", "Seoul", "Rome", "Paris", "Jeju", "NewYork", "Rome"]

print(solution(cacheSize, cities))