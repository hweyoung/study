from enum import StrEnum
import re

# 에러 코드 관리 Enum
class ResultCode(StrEnum):
    SUCCESS = "SUCCESS"
    ID_INVALID = "ID INVALID" 
    PW_INVALID = "PW INVALID"
    ID_PW_INVALID = "ID PW INVALID"

# ID Check
def checkID(ID):
    # 길이 검사
    if not (1 < len(ID) < 100): return False
    # 공백 검사
    if " " in ID : return False
    return True


# PW Check
def checkPW(PW):
    # 길이 검사
    if not (1 < len(PW) < 100): return False
    # 공백 검사
    if " " in PW : return False
    # 대문자 검사
    if not re.search(r"[A-Z]", PW) : return False
    # 소문자 검사
    if not re.search(r"[a-z]", PW) : return False
    # 숫자 검사
    if not re.search(r"[0-9]", PW) : return False
    # 연속된 문자/숫자 검사
    alphabet = "abcdefghijklmnopqrstuvwxyz" * 2
    number = "0123456789" * 2
    for i in range(len(PW)-1):
        pair = PW[i:i+2].lower()
        if pair in number or pair in number[::-1]: return False
        if pair in alphabet or pair in alphabet[::-1]: return False
    return True



def solution(ID, PW):
    id_valid = checkID(ID)
    pw_valid = checkPW(PW)

    if not id_valid and not pw_valid : return ResultCode.ID_PW_INVALID
    if not id_valid : return ResultCode.ID_INVALID
    if not pw_valid : return ResultCode.PW_INVALID
    else : return ResultCode.SUCCESS




### Test Case
test_cases = [
    ("user123",  "Ax135",  "SUCCESS"),
    ("user 123", "Ax135",  "ID INVALID"),
    ("user123",  "Ax 135", "PW INVALID"),
    ("user123",  "ax135",  "PW INVALID"),
    ("user123",  "AX135",  "PW INVALID"),
    ("user123",  "AxY",    "PW INVALID"),
    ("user123",  "Ab135",  "PW INVALID"),
    ("user123",  "Az135",  "PW INVALID"),
    ("user123",  "Ax901",  "PW INVALID"),
    ("user123",  "Ax109",  "PW INVALID"),
    ("user123",  "Ax2468", "SUCCESS"),
    ("user123",  "Ax111",  "SUCCESS"),
    ("user123",  "Ax@135", "SUCCESS"),
    ("user123",  "A1b3C5", "SUCCESS"),
    ("user123",  "Ax9@0",  "SUCCESS"),
    ("user 123", "ax135",  "ID PW INVALID"),
    ("user 123", "Ax 135", "ID PW INVALID"),
]

success = 0

for i, (ID, PW, expected) in enumerate(test_cases, start=1):
    result = solution(ID, PW)

    if result == expected:
        print(f"Test {i}: PASS")
        success += 1
    else:
        print(f"Test {i}: FAIL")
        print(f"  ID       : {ID}")
        print(f"  PW       : {PW}")
        print(f"  Expected : {expected}")
        print(f"  Result   : {result}")

print(f"\nTotal: {success}/{len(test_cases)}")