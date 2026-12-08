def solution(email):
    answer = True

    return answer




### Test Code
test_cases = [
    ("user@example.com", True),
    ("User123@example.com", True),
    ("user.name@example.com", True),
    ("user_name@example.com", True),
    ("user-name@example.com", True),
    ("user@mail.example.co.kr", True),
    ("a@b.io", True),
    ("user@my-domain.com", True),
    ("user@123.com", True),
    ("user@@example.com", False),
    ("@example.com", False),
    ("user@", False),
    (".user@example.com", False),
    ("user.@example.com", False),
    ("user..name@example.com", False),
    ("user+name@example.com", False),
    ("user@-example.com", False),
    ("user@example-.com", False),
    ("user@example..com", False),
    ("user@example.c", False),
    ("user@example.123", False),
    ("user@example", False),
    ("user name@example.com", False),
    ("user@example.com\n", False),
    ("user\tname@example.com", False),
    ("user@example.abcdefg", False),
    ("user@exam_ple.com", False),
    ("user_@example.com", False),
    ("", False),

    # 경계값 테스트
    ("a" * 64 + "@example.com", True),
    ("a" * 65 + "@example.com", False),
    ("user@" + "a" * 63 + ".com", True),
    ("user@" + "a" * 64 + ".com", False),
    ("user@example.abcdef", True),
]

### Test Code
passed = 0
failed = 0

for i, test_case in enumerate(test_cases, 1):
    *args, expected = test_case

    try:
        result = solution(*args)

        if type(result) is type(expected) and result == expected:
            passed += 1
            print(f"Test {i}: PASS")
        else:
            failed += 1
            print(f"Test {i}: FAIL")
            print(f"  Input    : {args!r}")
            print(f"  Expected : {expected!r}")
            print(f"  Result   : {result!r}")

    except Exception as e:
        failed += 1
        print(f"Test {i}: ERROR")
        print(f"  Input : {args!r}")
        print(f"  Error : {type(e).__name__}: {e}")

print("\n" + "=" * 40)
print(f"Total  : {len(test_cases)}")
print(f"Passed : {passed}")
print(f"Failed : {failed}")
print("=" * 40)