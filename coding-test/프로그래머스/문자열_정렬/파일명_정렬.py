# 파일명 : 100 글자 이내, 영문 대소문자, 숫자, 공백(" "), 마침표(.), 대시(-)로 이루어짐
# 파일명은 영문자로 시작, 숫자 하나 이상 포함
import re
def solution(files):
    answer = []
    answer = sorted(files, key=sort_key)
    return answer

def sort_key(file_name):
    head, number, tail = re.split(r"([0-9]{1,5})", file_name, maxsplit=1)
    return(head.lower(), int(number))

input = ["img12.png", "img10.png", "img02.png", "img1.png", "IMG01.GIF", "img2.JPG"]
print(solution(input))