| The same random loads and stores (any size, any alignment, clustered as
| programs do) in main RAM and above 16 MB; the values read and the two
| areas must agree. Caches as NetBSD sets them, then without write allocate.
        .equ    TB,0xE8F000
        .equ    OPS,8000                | for each cache setting
        .equ    RESULT,0
        .equ    CHK,16
        .ifdef  MAIN                    | without memory above 16 MB: both in main RAM
        .equ    X,0x00040000
        .else
        .equ    X,0x01000000
        .endif
        .equ    M,0x30000               | 16 KB in main RAM
        .equ    H,X+0x54000             | 16 KB above 16 MB
        .text
        .long   0x0000F000
        .long   start
        .org    0x400
start:  lea     TB,%a5
        move.w  #300,CHK(%a5)
        lea     8,%a0
        lea     unexp,%a1
        move.w  #253,%d0
1:      move.l  %a1,(%a0)+
        dbra    %d0,1b
        lea     M,%a0
        lea     H,%a1
        move.w  #4095,%d0
        move.l  #0x9E3779B1,%d1
2:      move.l  %d1,(%a0)+
        move.l  %d1,(%a1)+
        add.l   #0x7F4A7C15,%d1
        dbra    %d0,2b
        move.l  #0x2545F491,%d7         | random state
        lea     cacrs,%a4
next:   move.l  (%a4)+,%d0
        bmi     done
        movec   %d0,%cacr
        move.w  #OPS-1,%d6
        lea     M,%a0
        lea     H,%a1
op:     bsr     rnd
        move.l  %d7,%d5                 | offset: mostly near the last one
        and.l   #0x3F,%d5
        btst    #20,%d7
        bne     3f
        move.l  %d7,%d5
        lsr.l   #7,%d5
        and.l   #0x3FF0,%d5
3:      add.l   %d4,%d5
        and.l   #0x3FF7,%d5
        move.l  %d5,%d4
        and.l   #0x3FC0,%d4
        moveq   #0,%d2
        moveq   #0,%d3
        move.l  %d7,%d0
        rol.l   #6,%d0
        and.l   #7,%d0
        jmp     (tab,%pc,%d0.l*4)
tab:    bra.w   ldl
        bra.w   ldw
        bra.w   ldb
        bra.w   stl
        bra.w   stw
        bra.w   stb
        bra.w   ldl
        bra.w   ldm
ldl:    move.l  (%a0,%d5.l),%d2
        move.l  (%a1,%d5.l),%d3
        bra     cmp
ldw:    move.w  (%a0,%d5.l),%d2
        move.w  (%a1,%d5.l),%d3
        bra     cmp
ldb:    move.b  (%a0,%d5.l),%d2
        move.b  (%a1,%d5.l),%d3
        bra     cmp
stl:    move.l  %d7,(%a0,%d5.l)
        move.l  %d7,(%a1,%d5.l)
        bra     cmp
stw:    move.w  %d7,(%a0,%d5.l)
        move.w  %d7,(%a1,%d5.l)
        bra     cmp
stb:    move.b  %d7,(%a0,%d5.l)
        move.b  %d7,(%a1,%d5.l)
        bra     cmp
ldm:    lea     (%a0,%d5.l),%a2         | three longwords, summed
        lea     (%a1,%d5.l),%a3
        movem.l (%a2),%d0-%d2
        add.l   %d0,%d2
        eor.l   %d1,%d2
        movem.l (%a3),%d0-%d1/%d3
        add.l   %d0,%d3
        eor.l   %d1,%d3
cmp:    cmp.l   %d2,%d3
        bne     bad
        dbra    %d6,op
        move.w  #4095,%d0               | the areas themselves
4:      move.l  (%a0)+,%d2
        cmp.l   (%a1)+,%d2
        bne     bad2
        dbra    %d0,4b
        bra     next
done:   move.l  #1,RESULT(%a5)
5:      bra     5b
bad:    move.l  %d2,0x3F00
        move.l  %d3,0x3F04
        move.l  %d5,0x3F08
        or.l    #0xBAD00000,%d5
        move.l  %d5,RESULT(%a5)
        bra     bad
bad2:   move.l  #0xBAD2,RESULT(%a5)
        bra     bad2
rnd:    move.l  %d7,%d0
        lsl.l   #8,%d0
        lsl.l   #5,%d0
        eor.l   %d0,%d7
        move.l  %d7,%d0
        swap    %d0
        ext.l   %d0
        lsr.w   #1,%d0
        and.l   #0x7FFF,%d0
        eor.l   %d0,%d7
        move.l  %d7,%d0
        lsl.l   #5,%d0
        eor.l   %d0,%d7
        rts
unexp:  move.w  6(%sp),%d7
        and.l   #0xFFF,%d7
        or.l    #0xE0000000,%d7
        move.l  %d7,RESULT(%a5)
        bra     unexp
        .align  4
cacrs:  .long   0x3919, 0x1919, 0x0909, 0x3919, -1
