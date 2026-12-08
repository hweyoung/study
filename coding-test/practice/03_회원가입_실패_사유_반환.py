from enum import StrEnum
import re

# 에러 코드 관리 Enum
class ResultCode(StrEnum):
    SUCCESS = "SUCCESS"
    
    # ID
    ID_LENGTH = "ID001"
    ID_START_CHAR = "ID002"
    ID_ALLOWED_CHAR = "ID003"
    ID_CONSECURIVE_UNDERSCORE = "ID004"
    ID_END_UNDERSCORE = "ID005"

    # PW
    PW_LENGTH = "PW001"
    PW_NO_UPPERCASE = "PW002"
    PW_NO_LOWERCASE = "PW003"
    PW_NO_DIGIT = "PW004"
    PW_NO_SPECIAL_CHAR = "PW005"
    PW_ALLOWED_CHAR = "PW006"
    PW_REPEATED_CHAR = "PW007"
    PW_CONSECUTIVE_ALPHABET = "PW008"
    PW_CONSECUTIVE_NUMBER = "PW009"
    PW_CONTAINS_ID = "PW010"
    PW_REPEATED_PAIR = "PW011"

# ID Check
def checkID(ID):
    result = set()
    # 길이 검사
    if not (5 <= len(ID) <= 15): 
        result.add(ResultCode.ID_LENGTH) 
    
    # 공백 검사
    if " " in ID : 
        result.add(ResultCode.ID_ALLOWED_CHAR) 
    
    # 첫번째 문자는 영문 소문자
    if not re.match(r"[a-z]", ID) : 
        result.add(ResultCode.ID_START_CHAR)
    
    # 영문 소문자, 숫자, 언더바(_) 허용
    if not re.fullmatch(r"[a-z0-9_]+", ID) : 
        result.add(ResultCode.ID_ALLOWED_CHAR)
    
    # 연속된 언더바 검사
    if "__" in ID : 
        result.add(ResultCode.ID_CONSECURIVE_UNDERSCORE)
    
    # 마지막 문자 검사
    if ID.endswith("_") : 
        result.add(ResultCode.ID_END_UNDERSCORE)

    return list(result)


# PW Check
def checkPW(ID, PW):
    result = set()
    # 길이 검사
    if not (8 <= len(PW) <= 20): 
        result.add(ResultCode.PW_LENGTH)
    
    # 공백 검사
    if " " in PW : 
        result.add(ResultCode.PW_ALLOWED_CHAR)

    # # 허용된 문자로만 구성되어 있는지 확인
    if not re.fullmatch(r"[A-Za-z0-9!@#$%^&*]+", PW) : 
        result.add(ResultCode.PW_ALLOWED_CHAR)

    # 대문자 미포함
    if not re.search(r"[A-Z]", PW) : 
        result.add(ResultCode.PW_NO_UPPERCASE)
    # 소문자 미포함
    if not re.search(r"[a-z]", PW) : 
        result.add(ResultCode.PW_NO_LOWERCASE)
    # 숫자 미포함
    if not re.search(r"[0-9]", PW) : 
        result.add(ResultCode.PW_NO_DIGIT)
    
    # # 허용된 특수문자가 최소 1개 존재
    if not re.search(r"[!@#$%^&*]", PW) : 
        result.add(ResultCode.PW_NO_SPECIAL_CHAR)
    
    # # PW에 ID 포함 여부 확인
    if ID and ID.lower() in PW.lower() : 
        result.add(ResultCode.PW_CONTAINS_ID)

    # # 문자/숫자 검사
    alphabet = "abcdefghijklmnopqrstuvwxyz" * 2
    number = "0123456789" * 2
    for i in range(len(PW)-2):
        # 연속된 문자/숫자 검사
        segment = PW[i:i+3].lower()
        if segment in number or segment in number[::-1]: 
            result.add(ResultCode.PW_CONSECUTIVE_NUMBER)

        if segment in alphabet or segment in alphabet[::-1]: 
            result.add(ResultCode.PW_CONSECUTIVE_ALPHABET)
        # 동일한 문자 3회이상 연속 등장 검사 
        if PW[i] == PW[i+1] == PW[i+2] : 
            result.add(ResultCode.PW_REPEATED_CHAR)
        # if re.search(r"(.)\1{2, }") : return False
    # # 동일한 두자리 문자열 검사
    if re.search(r"(..)\1", PW): 
        result.add(ResultCode.PW_REPEATED_PAIR)
        
    return list(result)


def solution(ID, PW):
    id_errors = checkID(ID)
    pw_errors = checkPW(ID, PW)

    errors = sorted(id_errors + pw_errors)

    if not errors:
        return ["SUCCESS"]

    return [str(error) for error in errors]











### Test Case
test_cases = [
    # 정상 입력
    ("user01", "Ax13!mQ7", ["SUCCESS"]),
    ("user_01", "Ab13!mQ7", ["SUCCESS"]),
    ("user01", "Ax11!mQ7", ["SUCCESS"]),
    ("user01", "Ax13!13Q", ["SUCCESS"]),

    # ID001: 길이 조건 위반
    ("abcd", "Ax13!mQ7", ["ID001"]),
    ("abcdefghijklmnop", "Ax13!mQ7", ["ID001"]),

    # ID002: 시작 문자 조건 위반
    ("1user01", "Ax13!mQ7", ["ID002"]),
    ("_user01", "Ax13!mQ7", ["ID002"]),

    # ID003: 허용 문자 조건 위반
    ("userA01", "Ax13!mQ7", ["ID003"]),
    ("user 01", "Ax13!mQ7", ["ID003"]),
    ("user@01", "Ax13!mQ7", ["ID003"]),

    # ID004: 언더바 연속 등장
    ("user__01", "Ax13!mQ7", ["ID004"]),

    # ID005: 마지막 문자 언더바
    ("user01_", "Ax13!mQ7", ["ID005"]),

    # PW001: 길이 조건 위반
    ("user01", "Ax13!", ["PW001"]),

    # PW002: 대문자 미포함
    ("user01", "ax13!mq7", ["PW002"]),

    # PW003: 소문자 미포함
    ("user01", "AX13!MQ7", ["PW003"]),

    # PW004: 숫자 미포함
    ("user01", "Ax!mq@Qz", ["PW004"]),

    # PW005: 필수 특수문자 미포함
    ("user01", "Ax135mQ7", ["PW005"]),

    # PW006: 허용되지 않은 문자 포함
    ("user01", "Ax13!mQ?", ["PW006"]),
    ("user01", "Ax13!mQ_", ["PW006"]),
    ("user01", "Ax13!mQ ", ["PW006"]),
    ("user01", "Ax13!mQ한", ["PW006"]),

    # PW007: 동일 문자 3회 이상 연속 반복
    ("user01", "Axxx!135", ["PW007"]),
    ("user01", "Ax111!mQ", ["PW007"]),
    ("user01", "Ax!!!mQ7", ["PW007"]),

    # PW008: 알파벳 연속
    ("user01", "AbC13!mQ", ["PW008"]),
    ("user01", "Cba13!mQ", ["PW008"]),
    ("user01", "Zab13!mQ", ["PW008"]),
    ("user01", "Baz13!mQ", ["PW008"]),

    # PW009: 숫자 연속
    ("user01", "Ax123!mQ", ["PW009"]),
    ("user01", "Ax321!mQ", ["PW009"]),
    ("user01", "Ax901!mQ", ["PW009"]),
    ("user01", "Ax109!mQ", ["PW009"]),

    # PW010: ID 전체 포함
    ("user01", "User01!Ax", ["PW010"]),
    ("user01", "user01!Ax", ["PW010"]),

    # PW011: 동일한 두 자리 문자열 연속 반복
    ("user01", "Ax1313!Q", ["PW011"]),
    ("user01", "AxAx!137", ["PW011"]),

    # ID 복합 오류
    ("User01", "Ax13!mQ7", 
     ["ID002", "ID003"]),

    ("user__01_", "Ax13!mQ7", 
     ["ID004", "ID005"]),

    ("User__01_", "Ax13!mQ7", 
     ["ID002", "ID003", "ID004", "ID005"]),

    # PW 복합 오류
    ("user01", "ax135mqp",
     ["PW002", "PW005"]),

    ("user01", "Ax13?mQ7",
     ["PW005", "PW006"]),

    ("user01", "12345678",
     ["PW002", "PW003", "PW005", "PW009"]),

    ("user01", "abcdefgh",
     ["PW002", "PW004", "PW005", "PW008"]),

    ("user01", "AAAAAAAA",
     ["PW003", "PW004", "PW005", "PW007", "PW011"]),

    ("user01", "AbC123!Q",
     ["PW008", "PW009"]),

    # ID/PW 복합 오류
    ("User01", "Ax13!",
     ["ID002", "ID003", "PW001"]),

    ("user__01", "Axxx!135",
     ["ID004", "PW007"]),

    ("user01_", "Ax901!mQ",
     ["ID005", "PW009"]),

    ("abc", "123",
     ["ID001", "PW001", "PW002", "PW003", 
      "PW005", "PW009"]),

    # ID 길이 경계값
    ("abcde", "Ax13!mQ7", ["SUCCESS"]),
    ("abcdefghijklmno", "Ax13!mQ7", ["SUCCESS"]),

    # PW 길이 경계값
    ("user01", "Ax13!mQ", ["PW001"]),
    ("user01", "Ax13!mQ7", ["SUCCESS"]),
    ("user01", "Ax13!mQ7@B5n#R8k$T2p", ["SUCCESS"]),
    ("user01", "Ax13!mQ7@B5n#R8k$T2p9", ["PW001"]),

    # 빈 문자열
    ("", "Ax13!mQ7",
     ["ID001", "ID002", "ID003"]),

    ("user01", "",
     ["PW001", "PW002", "PW003", "PW004", 
      "PW005", "PW006"]),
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