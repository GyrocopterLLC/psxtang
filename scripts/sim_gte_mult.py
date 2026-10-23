from random import getrandbits

def getrandbits_signed(k: int):
    rawval = getrandbits(k)
    if rawval >= (1 << (k-1)):
        rawval -= (1 << k)
    return rawval

def gte_mul(a: int, b: int, c:int) -> tuple[int, int, int]:
    print(f'Computing {a} * {b} + {c}')
    print(f'Expected ({a*b+c})')
    expected = a*b+c
    # split on 24 bit boundary to make things easier
    alo = a & 0x00FFFFFF
    ahi = a >> 24
    print(f'Split {a} into lo:{alo} and hi:{ahi} (2^24*hi = {ahi<<24})')
    mullo = alo*b + c
    outlo = mullo & 0x00FFFFFF
    outhi = mullo >> 24
    print(f'MulLo output: {alo} * {b} + {c} = {mullo}. Splits into {outlo} and 2^24 * {outhi} (={outhi << 24})')
    mulhi = ahi*b + outhi
    print(f'MulHi output: {ahi} * {b} + {outhi} = {mulhi}')
    final_output = outlo + (mulhi<<24)
    print(f'Final output = {outlo} + 2^24 * {mulhi + outhi} = {final_output}')

    if final_output == expected:
        print('Success!')
    else:
        print(f'Fail. Final {final_output} does not match expected {expected}')
    return final_output, mullo, mulhi

def gte_mul_acc(a: int, b: int, c:int, acclo: int, acchi: int, prevResult: int) -> tuple[int, int, int]:
    print(f'Computing {a} * {b} + {c} + {prevResult}')
    print(f'Expected ({a*b+c+prevResult})')
    expected = a*b+c+prevResult
    # split on 24 bit boundary to make things easier
    alo = a & 0x00FFFFFF
    ahi = a >> 24
    print(f'Split {a} into lo:{alo} and hi:{ahi} (2^24*hi = {ahi<<24})')
    mullo = alo*b + c + acclo
    outlo = mullo & 0x00FFFFFF
    outhi = mullo >> 24
    print(f'MulLo output: {alo} * {b} + {c} + {acclo} = {mullo}. Splits into {outlo} and 2^24 * {outhi} (={outhi << 24})')
    mulhi = ahi*b + outhi + acchi
    print(f'MulHi output: {ahi} * {b} + {outhi} + {acchi} = {mulhi}')
    final_output = outlo + (mulhi<<24)
    print(f'Final output = {outlo} + 2^24 * {mulhi + outhi} = {final_output}')

    if final_output == expected:
        print('Success!')
    else:
        print(f'Fail. Final {final_output} does not match expected {expected}')
    return final_output, mullo, mulhi

if __name__ == '__main__':
    out1, acclo1, acchi1 = gte_mul(getrandbits_signed(32), getrandbits_signed(16), getrandbits_signed(32))
    out2, acclo2, acchi2 = gte_mul_acc(getrandbits_signed(32), getrandbits_signed(16), getrandbits_signed(32), acclo1, acchi1, out1)
