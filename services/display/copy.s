# Copies rows of pixels from windows to a framebuffer, 16 bytes at a time. There are two ways to store them:
#
# - 1: ordinary stores
# - 2: streaming stores, which don't read the memory into the cache first
#
# SCREEN_COPY chooses one when this is built. If it is 0, service.ghul copies the rows itself, 8 bytes at a time.

# display_copy_method(): returns SCREEN_COPY.
.globl display_copy_method
display_copy_method:
    mov     $SCREEN_COPY, %eax
    ret

# display_times_copies(): returns whether the service has to time each way of copying when it starts.
.globl display_times_copies
display_times_copies:
    mov     $TIME_COPIES, %eax
    ret

# display_copy_row(to, from, count, method): copies count pixels.
.globl display_copy_row
display_copy_row:
    cmp     $2, %ecx
    jne     2f
    # Streaming stores need an address that is a multiple of 16.
1:  test    $15, %dil
    jz      4f
    test    %rdx, %rdx
    jz      9f
    movl    (%rsi), %eax
    movl    %eax, (%rdi)
    add     $4, %rsi
    add     $4, %rdi
    dec     %rdx
    jmp     1b

2:  sub     $4, %rdx
    jb      5f
3:  movdqu  (%rsi), %xmm0
    movdqu  %xmm0, (%rdi)
    add     $16, %rsi
    add     $16, %rdi
    sub     $4, %rdx
    jae     3b
    jmp     5f

4:  sub     $4, %rdx
    jb      5f
3:  movdqu  (%rsi), %xmm0
    movntdq %xmm0, (%rdi)
    add     $16, %rsi
    add     $16, %rdi
    sub     $4, %rdx
    jae     3b

5:  add     $4, %rdx
    jz      9f
6:  movl    (%rsi), %eax
    movl    %eax, (%rdi)
    add     $4, %rsi
    add     $4, %rdi
    dec     %rdx
    jnz     6b
9:  ret

# display_double_row(to, from, count, method): copies count pixels, and makes each one two pixels wide.
.globl display_double_row
display_double_row:
    cmp     $2, %ecx
    jne     2f
    test    $7, %dil
    jnz     2f
    test    $15, %dil
    jz      4f
    test    %rdx, %rdx
    jz      9f
    movd    (%rsi), %xmm0
    punpckldq %xmm0, %xmm0
    movq    %xmm0, (%rdi)
    add     $4, %rsi
    add     $8, %rdi
    dec     %rdx
    jmp     4f

2:  sub     $4, %rdx
    jb      5f
3:  movdqu  (%rsi), %xmm0
    movdqa  %xmm0, %xmm1
    punpckldq %xmm0, %xmm0
    punpckhdq %xmm1, %xmm1
    movdqu  %xmm0, (%rdi)
    movdqu  %xmm1, 16(%rdi)
    add     $16, %rsi
    add     $32, %rdi
    sub     $4, %rdx
    jae     3b
    jmp     5f

4:  sub     $4, %rdx
    jb      5f
3:  movdqu  (%rsi), %xmm0
    movdqa  %xmm0, %xmm1
    punpckldq %xmm0, %xmm0
    punpckhdq %xmm1, %xmm1
    movntdq %xmm0, (%rdi)
    movntdq %xmm1, 16(%rdi)
    add     $16, %rsi
    add     $32, %rdi
    sub     $4, %rdx
    jae     3b

5:  add     $4, %rdx
    jz      9f
6:  movd    (%rsi), %xmm0
    punpckldq %xmm0, %xmm0
    movq    %xmm0, (%rdi)
    add     $4, %rsi
    add     $8, %rdi
    dec     %rdx
    jnz     6b
9:  ret

# display_finish_copies(): waits until streaming stores are in memory.
.globl display_finish_copies
display_finish_copies:
    sfence
    ret
