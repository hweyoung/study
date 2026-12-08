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
    if not (5 <= len(ID) <= 15): return False
    # 공백 검사
    if " " in ID : return False
    # 첫번째 문자는 영문 소문자
    if not re.match(r"[a-z]", ID) : return False
    # 영문 소문자, 숫자, 언더바(_) 허용
    if not re.fullmatch(r"[a-z0-9_]+", ID) : return False
    # 연속된 언더바 검사
    if "__" in ID : return False
    # 마지막 문자 검사
    if ID.endswith("_") : return False
    return True


# PW Check
def checkPW(ID, PW):
    # 길이 검사
    if not (8 <= len(PW) <= 20): return False
    # 공백 검사
    if " " in PW : return False
    # 허용된 문자로만 구성되어 있는지 확인
    if not re.fullmatch(r"[A-Za-z0-9!@#$%^&*]+", PW) : return False
    # 허용된 특수문자가 최소 1개 존재
    if not re.search(r"[!@#$%^&*]", PW) : return False
    # PW에 ID 포함 여부 확인
    if ID and ID.lower() in PW.lower() : return False
    # 문자/숫자 검사
    alphabet = "abcdefghijklmnopqrstuvwxyz" * 2
    number = "0123456789" * 2
    for i in range(len(PW)-2):
        # 연속된 문자/숫자 검사
        segment = PW[i:i+3].lower()
        if segment in number or segment in number[::-1]: return False
        if segment in alphabet or segment in alphabet[::-1]: return False
        # 동일한 문자 3회이상 연속 등장 검사 
        if PW[i] == PW[i+1] == PW[i+2] : return False
        # if re.search(r"(.)\1{2, }") : return False
    # 동일한 두자리 문자열 검사
    if re.search(r"(..)\1", PW): return False
        
    return True


def solution(ID, PW):
    id_valid = checkID(ID)
    pw_valid = checkPW(ID, PW)

    if not id_valid and not pw_valid : return ResultCode.ID_PW_INVALID
    if not id_valid : return ResultCode.ID_INVALID
    if not pw_valid : return ResultCode.PW_INVALID
    else : return ResultCode.SUCCESS


### Test Case
test_cases = [
    ("user01",    "Ax13!mQ7",  "SUCCESS"),
    ("User01",    "Ax13!mQ7",  "ID INVALID"),
    ("1user01",   "Ax13!mQ7",  "ID INVALID"),
    ("user__01",  "Ax13!mQ7",  "ID INVALID"),
    ("user01_",   "Ax13!mQ7",  "ID INVALID"),
    ("user01",    "Ax13!",     "PW INVALID"),
    ("user01",    "Ax135mQ7",  "PW INVALID"),
    ("user01",    "Axxx!135",  "PW INVALID"),
    ("user01",    "Ax901!mQ",  "PW INVALID"),
    ("user01",    "AbC13!mQ",  "PW INVALID"),
    ("user01",    "Zab13!mQ",  "PW INVALID"),
    ("user01",    "User01!Ax", "PW INVALID"),
    ("user01",    "Ax1313!Q",  "PW INVALID"),
    ("user01",    "Ab13!mQ7",  "SUCCESS"),
    ("user01",    "Ax11!mQ7",  "SUCCESS"),
    ("user01",    "Ax13?mQ7",  "PW INVALID"),

    # ID와 PW 모두 유효하지 않은 경우
    ("User01",    "Ax13!",     "ID PW INVALID"),
    ("1user01",   "Ax135mQ7",  "ID PW INVALID"),
    ("user__01",  "Axxx!135",  "ID PW INVALID"),
    ("user01_",   "Ax901!mQ",  "ID PW INVALID"),
]
# 추가 테스트 케이스
test_cases += [
    # ID 길이 경계값
    ("abcd",             "Ax13!mQ7", "ID INVALID"),
    ("abcde",            "Ax13!mQ7", "SUCCESS"),
    ("abcdefghijklmno",  "Ax13!mQ7", "SUCCESS"),
    ("abcdefghijklmnop", "Ax13!mQ7", "ID INVALID"),

    # 허용되지 않은 문자
    ("user01", "Ax13!mQ?", "PW INVALID"),
    ("user01", "Ax13!mQ_", "PW INVALID"),
    ("user01", "Ax13!mQ ", "PW INVALID"),
    ("user01", "Ax13!한글Q", "PW INVALID"),

    # 대문자, 소문자, 숫자 필수 조건 제거 검증
    ("user01", "ax13!mq7", "SUCCESS"),
    ("user01", "AX13!MQ7", "SUCCESS"),
    ("user01", "Ax!mq@Qz", "SUCCESS"),
    ("user01", "13!57@90", "SUCCESS"),
    ("user01", "!@#$%^&*", "SUCCESS"),

    # 동일한 문자 연속 등장
    ("user01", "Ax111!mQ", "PW INVALID"),
    ("user01", "Ax!!!mQ7", "PW INVALID"),
    ("user01", "Ax11!mQ7", "SUCCESS"),

    # 알파벳 및 숫자 역순 검사
    ("user01", "Ax321!mQ", "PW INVALID"),
    ("user01", "Ax109!mQ", "PW INVALID"),
    ("user01", "Cba13!mQ", "PW INVALID"),
    ("user01", "Baz13!mQ", "PW INVALID"),

    # 동일한 두 자리 문자열 연속 반복 검사
    ("user01", "Ax1313!Q", "PW INVALID"),
    ("user01", "Ax13!13Q", "SUCCESS"),
    ("user01", "AxAx!137", "PW INVALID"),
    ("user01", "Ax!Ax137", "SUCCESS"),

    # PW 내 ID 포함 검사
    ("user01", "USER01!Ax", "PW INVALID"),
    ("user01", "user01!Ax", "PW INVALID"),

    # 빈 ID 검사
    ("", "Ax13!mQ7", "ID INVALID"),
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