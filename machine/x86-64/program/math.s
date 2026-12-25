# The mathematical functions of the runtime library, but for those that are one instruction (common/runtime.s has them).
#
# They use the processor's older floating-point instructions, which work with 64 bits of precision. A double has 53, so the
# result is nearly always the double nearest to the exact one, if what the instructions are given is exact enough. Most of
# this is to make it so. A double comes in xmm0, or two in xmm0 and xmm1, and the result goes in xmm0. Every register that
# is changed is one that a function can change.
#
# The comments with | are what is on the floating-point stack, with the top first.

.macro function name
.globl "$ghul_host_math_\name"
"$ghul_host_math_\name":
.endm

# Room for a double, with the argument in it and on the stack.
.macro begin
    sub     $24, %rsp
    movsd   %xmm0, (%rsp)
    fldl    (%rsp)
.endm

.macro finish
    fstpl   (%rsp)
    movsd   (%rsp), %xmm0
    add     $24, %rsp
    ret
.endm

# | b, a: gives | a - b, or | a / b for `divide`. The assembler has some of these the wrong way round without intel_syntax.
.macro subtract
    .intel_syntax noprefix
    fsubp   st(1), st
    .att_syntax prefix
.endm

# | b, a: gives | b, a - b.
.macro subtract_from_next
    .intel_syntax noprefix
    fsub    st(1), st
    .att_syntax prefix
.endm

.macro divide
    .intel_syntax noprefix
    fdivp   st(1), st
    .att_syntax prefix
.endm

.section .rodata
.balign 8
quarter:            .double 0.25
half:               .double 0.5
one:                .double 1
root_of_two:        .double 1.4142135623730951
farthest:           .double 1100        # e to this is too large for a double
minus_farthest:     .double -1100
most_power:         .double 18446744073709551616
minus_most_power:   .double -18446744073709551616
most_exponent:      .double 1200
infinity:           .quad   0x7ff0000000000000
most_whole:         .double 9007199254740992
first_32_bits:      .quad   0xffffffffffe00000

# 80-bit constants, some in two parts, of which the first has zeros at the end, so that its products are exact.
minus_ln2_high:
    .quad   0xb17217f7d1cf0000
    .word   0xbffe
minus_ln2_low:
    .quad   0xf35793c7673007e6
    .word   0xbfcd
half_pi:
    .quad   0xc90fdaa22168c235
    .word   0x3fff
third:
    .quad   0xaaaaaaaaaaaaaaab
    .word   0x3ffd
two_over_ln2_high:
    .quad   0xb8aa300000000000
    .word   0x4000
two_over_ln2_low:
    .quad   0xb295c17f0bbbe880
    .word   0x3fec
two_over_ln2:
    .quad   0xb8aa3b295c17f0bc
    .word   0x4000
# 1/29, 1/27 and so on to 1/3.
odd_reciprocals:
    .quad   0x8d3dcb08d3dcb08d
    .word   0x3ffa
    .quad   0x97b425ed097b425f
    .word   0x3ffa
    .quad   0xa3d70a3d70a3d70a
    .word   0x3ffa
    .quad   0xb21642c8590b2164
    .word   0x3ffa
    .quad   0xc30c30c30c30c30c
    .word   0x3ffa
    .quad   0xd79435e50d79435e
    .word   0x3ffa
    .quad   0xf0f0f0f0f0f0f0f1
    .word   0x3ffa
    .quad   0x8888888888888889
    .word   0x3ffb
    .quad   0x9d89d89d89d89d8a
    .word   0x3ffb
    .quad   0xba2e8ba2e8ba2e8c
    .word   0x3ffb
    .quad   0xe38e38e38e38e38e
    .word   0x3ffb
    .quad   0x9249249249249249
    .word   0x3ffc
    .quad   0xcccccccccccccccd
    .word   0x3ffc
    .quad   0xaaaaaaaaaaaaaaab
    .word   0x3ffd
.set ODD_RECIPROCALS, (. - odd_reciprocals) / 10

.balign 16
magnitude:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff

# The bits of 2/pi, after 64 zeros.
two_over_pi:
    .quad   0x0000000000000000, 0xa2f9836e4e441529, 0xfc2757d1f534ddc0
    .quad   0xdb6295993c439041, 0xfe5163abdebbc561, 0xb7246e3a424dd2e0
    .quad   0x06492eea09d1921c, 0xfe1deb1cb129a73e, 0xe88235f52ebb4484
    .quad   0xe99c7026b45f7e41, 0x3991d639835339f4, 0x9c845f8bbdf9283b
    .quad   0x1ff897ffde05980f, 0xef2f118b5a0a6d1f, 0x6d367ecf27cb09b7
    .quad   0x4f463f669e5fea2d, 0x7527bac7ebe5f17b, 0x3d0739f78a5292ea
    .quad   0x6bfb5fb11f8d5d08, 0x56033046fc7b6bab, 0xf0cfbc209af4361d

.section .text

# | x: gives | 2^f - 1, n, where e^x is 2^(n + f), f is at most a half, and x is at most 2200 either way.
split_power:
    fldl2e
    fmul    %st(1), %st
    frndint                             # | n, x
    fldt    minus_ln2_high(%rip)
    fmul    %st(1), %st
    faddp   %st, %st(2)
    fldt    minus_ln2_low(%rip)
    fmul    %st(1), %st
    faddp   %st, %st(2)                 # | n, x - n ln 2
    fxch
    fldl2e
    fmulp
    f2xm1
    ret

# | x: gives | e^x - 1, exact for a small x too.
power_less_one:
    call    split_power
    fld     %st(1)
    fld1
    fscale
    fstp    %st(1)                      # | 2^n, 2^f - 1, n
    fmul    %st, %st(1)
    fld1
    subtract                            # | 2^n - 1, 2^n (2^f - 1), n
    faddp
    fstp    %st(1)
    ret

# Leaves a function with what it was given if that isn't a number. Otherwise makes it at most `farthest` either way.
.macro limit
    ucomisd %xmm0, %xmm0
    jp      give_back
    minsd   farthest(%rip), %xmm0
    maxsd   minus_farthest(%rip), %xmm0
.endm

give_back:
    ret

function exp
    limit
    begin
    call    split_power
    fld1
    faddp
    fscale
    fstp    %st(1)
    finish

function sinh
    limit
    begin
    fabs
    call    power_less_one              # | p, where the result is (p + p / (p + 1)) / 2
    fld     %st
    fld     %st
    fld1
    faddp
    divide
    faddp
    fmull   half(%rip)
    jmp     finish_with_sign

function cosh
    limit
    begin
    call    split_power
    fld1
    faddp
    fscale
    fstp    %st(1)
    fld1
    fdiv    %st(1), %st
    faddp
    fmull   half(%rip)
    finish

function tanh
    limit
    begin
    fabs
    fadd    %st, %st
    call    power_less_one              # | p, where the result is p / (p + 2)
    fld     %st
    fld1
    fadd    %st, %st
    faddp
    divide

# Gives the result the sign of the argument, which is still in (%rsp).
finish_with_sign:
    testb   $0x80, 7(%rsp)
    jz      1f
    fchs
1:  finish

# | x, y: gives | y log2(x).
times_log:
    fld1
    fsubr   %st(1), %st                 # | x - 1, x, y
    fld     %st
    fabs
    fldl    quarter(%rip)
    fcomip  %st(1), %st
    fstp    %st
    jb      1f
    # The other instruction isn't exact enough so near to 1.
    fstp    %st(1)
    fyl2xp1
    ret
1:  fstp    %st
    fyl2x
    ret

.macro logarithm name, factor
function \name
    begin
    \factor
    fxch
    call    times_log
    finish
.endm

logarithm log, fldln2
logarithm log2, fld1
logarithm log10, fldlg2

function cbrt
    movq    %xmm0, %rax
    btr     $63, %rax
    test    %rax, %rax
    jz      give_back
    cmp     infinity(%rip), %rax
    jae     give_back
    begin
    fabs
    fldt    third(%rip)
    fld     %st(1)
    fyl2x                               # | log2(x) / 3, x
    fld     %st
    frndint
    subtract_from_next
    fxch
    f2xm1
    fld1
    faddp
    fscale
    fstp    %st(1)                      # | r, x, where r is nearly the root
    fld     %st(1)
    fdiv    %st(1), %st
    fdiv    %st(1), %st
    fsub    %st(1), %st
    fldt    third(%rip)
    fmulp                               # | (x / r^2 - r) / 3, r, x
    faddp
    fstp    %st(1)
    jmp     finish_with_sign

# | x: adds | sqrt(1 - x^2).
.macro other_side
    fld1
    fadd    %st(1), %st
    fld1
    fsub    %st(2), %st
    fmulp
    fsqrt
.endm

function asin
    begin
    other_side
    fpatan
    finish

function acos
    begin
    other_side
    fxch
    fpatan
    finish

function atan
    begin
    fld1
    fpatan
    finish

function atan2
    begin
    movsd   %xmm1, (%rsp)
    fldl    (%rsp)
    fpatan
    finish

# Gives | r, and q in eax, where the angle in xmm0 is q quarter turns and r, which is at most pi/4 either way. Only the last 2 bits
# of q count. The angle times 2/pi is worked out as whole numbers, with as many bits of 2/pi as the angle's size asks for.
turn:
    movq    %xmm0, %rax
    btr     $63, %rax
    movabs  $0x3fe921fb54442d18, %rdx   # pi/4
    cmp     %rdx, %rax
    ja      1f
    sub     $8, %rsp
    movsd   %xmm0, (%rsp)
    fldl    (%rsp)
    add     $8, %rsp
    xor     %eax, %eax
    ret

1:  mov     %rax, %rcx
    shr     $52, %rcx
    cmp     $0x7ff, %ecx
    je      7f

    # The angle is rsi * 2^(ecx - 1075). The bits of 2/pi before those that matter would add whole turns.
    mov     %rax, %rsi
    shl     $12, %rsi
    shr     $12, %rsi
    bts     $52, %rsi
    sub     $1013, %ecx
    mov     %ecx, %eax
    shr     $6, %eax
    lea     two_over_pi(%rip), %rdx
    lea     (%rdx,%rax,8), %rdx
    mov     (%rdx), %r8
    mov     8(%rdx), %r9
    mov     16(%rdx), %r10
    mov     24(%rdx), %r11
    shld    %cl, %r9, %r8
    shld    %cl, %r10, %r9
    shld    %cl, %r11, %r10

    # The product goes in r8, r9 and r10. Its first 2 bits are quarter turns, and the rest are a part of one.
    mov     %rsi, %rax
    mul     %r10
    mov     %rax, %r10
    mov     %rdx, %rdi
    mov     %rsi, %rax
    mul     %r9
    add     %rdi, %rax
    adc     $0, %rdx
    mov     %rax, %r9
    imul    %rsi, %r8
    add     %rdx, %r8

    mov     %r8, %rax
    shr     $62, %rax
    bt      $61, %r8
    adc     $0, %eax
    shld    $2, %r9, %r8
    shld    $2, %r10, %r9
    shl     $2, %r10

    # More than half a quarter turn is less than none.
    xor     %esi, %esi
    test    %r8, %r8
    jns     2f
    mov     $0x8000, %esi
    not     %r8
    not     %r9
    neg     %r10
    cmc
    adc     $0, %r9
    adc     $0, %r8

    # Has the first bit set, as a number of 80 bits needs.
2:  mov     $16382, %edi
3:  test    %r8, %r8
    jnz     4f
    mov     %r9, %r8
    mov     %r10, %r9
    xor     %r10d, %r10d
    sub     $64, %edi
    jmp     3b
4:  bsr     %r8, %rcx
    xor     $63, %ecx
    shld    %cl, %r9, %r8
    sub     %ecx, %edi
    or      %esi, %edi

    movq    %xmm0, %rdx
    test    %rdx, %rdx
    jns     5f
    neg     %eax
    xor     $0x8000, %edi
5:  sub     $24, %rsp
    mov     %r8, (%rsp)
    mov     %di, 8(%rsp)
    fldt    (%rsp)
    add     $24, %rsp
    fldt    half_pi(%rip)
    fmulp
    ret

    # It has no sine if it isn't finite.
7:  fldz
    fldz
    divide
    xor     %eax, %eax
    ret

function sin
    call    turn
finish_sine:
    test    $1, %al
    jnz     1f
    fsin
    jmp     2f
1:  fcos
2:  test    $2, %al
    jz      3f
    fchs
3:  sub     $24, %rsp
    finish

function cos
    call    turn
    inc     %eax
    jmp     finish_sine

function tan
    call    turn
    fsincos                             # | cos, sin
    test    $1, %al
    jz      1f
    fchs
    fxch
1:  divide
    sub     $24, %rsp
    finish

# x^y is 2^(y log2(x)). That can be 1024, so for all 64 bits to be right after the point there have to be 10 more. So the logarithm is
# in three parts: k + a + b, where x is 2^k m, and log2(m) is a + b. a has few bits, and b is much smaller.
.set M, 0
.set K, 8
.set Y, 16
.set Y1, 24
.set Y2, 32
.set N, 40
.set S, 48
.set HIGH, 64
.set A, 80
.set B, 96
.set ROOM, 120

function pow
    movsd   one(%rip), %xmm2
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm1
    jne     1f
    jnp     give_one
1:  ucomisd %xmm2, %xmm0
    jne     2f
    jnp     give_one
2:  ucomisd %xmm1, %xmm0
    jp      give_nan

    # Whether y is whole and odd, which a large one can't be. r8d is the sign of the result.
    xor     %r8d, %r8d
    movq    %xmm0, %rax
    test    %rax, %rax
    jns     4f
    movapd  %xmm1, %xmm4
    andpd   magnitude(%rip), %xmm4
    ucomisd most_whole(%rip), %xmm4
    jae     4f
    cvttsd2si %xmm1, %rcx
    cvtsi2sd %rcx, %xmm4
    ucomisd %xmm4, %xmm1
    jne     3f
    mov     %ecx, %r8d
    and     $1, %r8d
    jmp     4f
    # A negative number to a power that isn't whole, unless it is 0 or infinite.
3:  btr     $63, %rax
    test    %rax, %rax
    jz      4f
    cmp     infinity(%rip), %rax
    jne     give_nan

4:  andpd   magnitude(%rip), %xmm0
    ucomisd %xmm3, %xmm0
    je      5f
    ucomisd infinity(%rip), %xmm0
    je      5f
    ucomisd %xmm2, %xmm0
    jne     6f
    jmp     signed
5:  ucomisd %xmm3, %xmm1
    ja      signed
    divsd   %xmm0, %xmm2
    movapd  %xmm2, %xmm0
    jmp     signed

6:  minsd   most_power(%rip), %xmm1
    maxsd   minus_most_power(%rip), %xmm1
    sub     $ROOM, %rsp
    movsd   %xmm1, Y(%rsp)
    movq    %xmm1, %rax
    and     first_32_bits(%rip), %rax
    movq    %rax, %xmm4
    movsd   %xmm4, Y1(%rsp)
    subsd   %xmm4, %xmm1
    movsd   %xmm1, Y2(%rsp)

    # m is between the square roots of 1/2 and 2.
    movsd   %xmm0, M(%rsp)
    fldl    M(%rsp)
    fxtract                             # | m, k
    fldl    root_of_two(%rip)
    fcomip  %st(1), %st
    jae     7f
    fmull   half(%rip)
    fxch
    fld1
    faddp
    fxch
7:  fstpl   M(%rsp)
    fstpl   K(%rsp)

    # log(m) is 2 (s + s^3/3 + s^5/5 ...), where s is (m - 1) / (m + 1). s is also in two parts, of which the first has 11 bits.
    fldl    M(%rsp)
    fld1
    faddp                               # | m + 1
    fldl    M(%rsp)
    fld1
    subtract                            # | m - 1, m + 1
    fld     %st
    fdiv    %st(2), %st
    fld     %st
    fstpt   S(%rsp)
    fstps   HIGH(%rsp)
    andl    $0xffffe000, HIGH(%rsp)
    flds    HIGH(%rsp)
    fld     %st
    fstpt   HIGH(%rsp)                  # | high, m - 1, m + 1
    subtract_from_next
    fmull   M(%rsp)
    subtract
    fxch
    divide                              # | low

    fldt    S(%rsp)
    fmul    %st, %st                    # | z, low, where z is s^2
    fldz
    lea     odd_reciprocals(%rip), %rax
    mov     $ODD_RECIPROCALS, %ecx
8:  fmul    %st(1), %st
    fldt    (%rax)
    faddp
    add     $10, %rax
    dec     %ecx
    jnz     8b
    fmulp
    fldt    S(%rsp)
    fmulp
    faddp                               # | low + s^3/3 + s^5/5 ...

    fldt    two_over_ln2(%rip)
    fmulp
    fldt    HIGH(%rsp)
    fldt    two_over_ln2_low(%rip)
    fmulp
    faddp
    fstpt   B(%rsp)
    fldt    HIGH(%rsp)
    fldt    two_over_ln2_high(%rip)
    fmulp
    fld     %st
    fstpt   A(%rsp)

    fldt    B(%rsp)
    faddp
    faddl   K(%rsp)
    fmull   Y(%rsp)                     # | nearly the exponent
    fld     %st
    fabs
    fldl    most_exponent(%rip)
    fcomip  %st(1), %st
    fstp    %st
    jb      9f
    frndint
    fstpl   N(%rsp)

    # What is left of it. Each of these products but the last is exact, and so are the first sums.
    fldl    K(%rsp)
    fmull   Y(%rsp)
    fsubl   N(%rsp)
    fldt    A(%rsp)
    fmull   Y1(%rsp)
    faddp
    fldt    A(%rsp)
    fmull   Y2(%rsp)
    faddp
    fldt    B(%rsp)
    fmull   Y(%rsp)
    faddp
    fldl    N(%rsp)
    fxch
    jmp     10f

    # Far too large, or too small.
9:  fldz
10: f2xm1
    fld1
    faddp
    fscale
    fstp    %st(1)
    fstpl   (%rsp)
    movsd   (%rsp), %xmm0
    add     $ROOM, %rsp

signed:
    test    %r8d, %r8d
    jz      1f
    movq    %xmm0, %rax
    btc     $63, %rax
    movq    %rax, %xmm0
1:  ret

give_one:
    movapd  %xmm2, %xmm0
    ret

give_nan:
    addsd   %xmm1, %xmm0
    ucomisd %xmm0, %xmm0
    jp      1f
    xorpd   %xmm0, %xmm0
    divsd   %xmm0, %xmm0
1:  ret
