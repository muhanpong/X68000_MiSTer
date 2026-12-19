| Test program for x68030_cpu (the AP68030 bridge to the X68000 bus).
| Assembled with GNU as (m68k-linux-gnu-as -m68030 -m68881), linked at 0.
| Reports through the testbench registers at $E8F000.

        .equ    TB,       0xE8F000
        .equ    RESULT,   0             | long write: 1 = pass, other = fail code
        .equ    COUNTER,  4             | word read: +1 on every read (I/O, never cached)
        .equ    IRQ6,     8             | word write: raise level 6, vector $4C
        .equ    DMAGO,    12            | word write: DMAC writes 16 words and a flag
        .equ    CHK,      16            | word write: checkpoint

        .equ    BERRCNT,  0x3000
        .equ    FLINECNT, 0x3004
        .equ    IRQCNT,   0x3008
        .equ    RESUME,   0x300C
        .equ    SAVESP,   0x3010
        .equ    MMUREGS,  0x3020

        .equ    DMABUF,   0x80000
        .equ    DMAFLAG,  0x80100

        .text
        .long   0x0000F000              | reset SSP
        .long   start                   | reset PC

        .org    0x400
start:
        lea     TB,%a5
        move.w  #1,CHK(%a5)

        | vectors 2-255: unexpected exception
        lea     8,%a0
        lea     unexp,%a1
        move.w  #253,%d0
1:      move.l  %a1,(%a0)+
        dbra    %d0,1b
        lea     8,%a0
        move.l  #berr_h,(%a0)           | 2: bus error
        lea     44,%a0
        move.l  #fline_h,(%a0)          | 11: F-line
        lea     0x4C*4,%a0
        move.l  #irq6_h,(%a0)           | $4C: level 6 device

        | ---- 2: RAM, caches off ---------------------------------------
        move.w  #2,CHK(%a5)
        bsr     ramtest
        tst.l   %d7
        bne     fail

        | ---- 3: caches on: RAM again, VRAM, I/O never cached --------
        move.w  #3,CHK(%a5)
        move.l  #0x0101,%d0             | EI | ED
        movec   %d0,%cacr
        bsr     ramtest
        tst.l   %d7
        bne     fail
        lea     0xC00000,%a0
        move.l  #0x89ABCDEF,(%a0)
        move.l  (%a0),%d0
        cmp.l   #0x89ABCDEF,%d0
        bne     fail3
        move.w  COUNTER(%a5),%d1
        move.w  COUNTER(%a5),%d2
        cmp.w   %d1,%d2
        beq     fail3

        | ---- 4: bus errors ---------------------------------------------
        move.w  #4,CHK(%a5)
        lea     BERRCNT,%a4
        clr.l   (%a4)
        clr.l   4(%a4)
        move.l  %sp,SAVESP-BERRCNT(%a4)
        move.l  #2f,RESUME-BERRCNT(%a4)
        tst.w   0xE9E000                | X68000 side BERR (no I/O FPU)
        bra     fail4
2:      cmp.l   #1,(%a4)
        bne     fail4
        | A31-A24 are not decoded: the 16 MB repeat (no bus error)
        move.l  #0x13572468,0x01003100  | RAM through mirrors
        cmp.l   #0x13572468,0x00003100
        bne     fail4
        move.l  #0x2468ACE0,0x00003104
        cmp.l   #0x2468ACE0,0xFF003104
        bne     fail4
        move.w  0xFFE8F000+COUNTER,%d1  | I/O through a mirror, not cached
        move.w  0xFFE8F000+COUNTER,%d2
        cmp.w   %d1,%d2
        beq     fail4
        cmp.l   #1,(%a4)
        bne     fail4
        move.l  #4f,RESUME-BERRCNT(%a4)
        fmove.l %fp0,%d0                | coprocessor cycle: no FPU, F-line
        bra     fail4
4:      cmp.l   #1,4(%a4)
        bne     fail4

        | ---- 5: interrupts, VBR 0 and moved ----------------------------
        move.w  #5,CHK(%a5)
        lea     IRQCNT,%a4
        clr.l   (%a4)
        move.w  #0x2000,%sr
        move.w  #1,IRQ6(%a5)
        move.l  #20000,%d0
5:      cmp.l   #1,(%a4)
        beq     6f
        subq.l  #1,%d0
        bne     5b
        bra     fail5
6:      sub.l   %a0,%a0                 | copy the vector table to $4000
        lea     0x4000,%a1
        move.w  #255,%d0
7:      move.l  (%a0)+,(%a1)+
        dbra    %d0,7b
        lea     0x4000,%a0
        movec   %a0,%vbr
        move.w  #1,IRQ6(%a5)
        move.l  #20000,%d0
8:      cmp.l   #2,(%a4)
        beq     9f
        subq.l  #1,%d0
        bne     8b
        bra     fail5
9:      moveq   #0,%d0
        movec   %d0,%vbr

        | ---- 6: DMAC while the processor runs from its caches ---------
        move.w  #6,CHK(%a5)
        lea     DMABUF,%a0
        moveq   #15,%d0
10:     tst.w   (%a0)+                  | the buffer and the flag into the data cache
        dbra    %d0,10b
        lea     DMAFLAG,%a0
        tst.w   (%a0)
        bne     fail6
        move.w  #64,DMAGO(%a5)          | DMAC starts after 1024 clocks, inside the loop
        move.l  #200000,%d0
11:     cmp.w   #0xAAAA,(%a0)           | cache hits only: the bus is idle
        beq     12f
        subq.l  #1,%d0
        bne     11b
        bra     fail6
12:     lea     DMABUF,%a0
        move.w  #0x5A00,%d1
        moveq   #15,%d0
13:     cmp.w   (%a0)+,%d1
        bne     fail6
        addq.w  #1,%d1
        dbra    %d0,13b

        | ---- 7: MC68EC030: PMOVE to TC/CRP stores and translates nothing
        | (IPLROM 1.3 enables a table and compares to find an MMU)
        move.w  #7,CHK(%a5)
        move.l  #0x13579BDF,0x80400     | what a translation would read at $400
        lea     MMUREGS,%a0
        move.l  #0x7FFF0001,(%a0)       | CRP: no limit, page descriptor: every
        move.l  #0x00080000,4(%a0)      |   address maps to itself + $80000
        move.l  #0x80C0AA00,8(%a0)      | TC: enabled, 4 KB pages, TIA 10, TIB 10
        pmove   (%a0),%crp
        pmove   8(%a0),%tc
        move.l  0x400,%d0               | must be the code at $400
        pmove   %tc,16(%a0)
        clr.l   12(%a0)
        pmove   12(%a0),%tc
        cmp.l   #0x13579BDF,%d0
        beq     fail7
        cmp.l   0x400,%d0
        bne     fail7
        cmp.l   #0x80C0AA00,16(%a0)     | the value is kept
        bne     fail7

        | ---- pass ------------------------------------------------------
        move.w  #8,CHK(%a5)
        move.l  #1,RESULT(%a5)
14:     bra     14b

| RAM: long, byte and misaligned accesses; d7 = 0 when they all pass
ramtest:
        moveq   #1,%d7
        lea     0x2000,%a0
        clr.l   4(%a0)
        move.l  #0x12345678,(%a0)
        cmp.l   #0x12345678,(%a0)
        bne     99f
        move.b  #0xAB,1(%a0)
        cmp.l   #0x12AB5678,(%a0)
        bne     99f
        move.l  #0xCAFEBABE,3(%a0)      | misaligned long: three cycles on a 16-bit port
        cmp.l   #0x12AB56CA,(%a0)
        bne     99f
        cmp.l   #0xFEBABE00,4(%a0)
        bne     99f
        move.w  3(%a0),%d0              | misaligned word
        cmp.w   #0xCAFE,%d0
        bne     99f
        move.l  1(%a0),%d0
        cmp.l   #0xAB56CAFE,%d0
        bne     99f
        moveq   #0,%d7
99:     rts

berr_h:
        move.l  SAVESP,%sp
        addq.l  #1,BERRCNT
        move.l  RESUME,%a0
        jmp     (%a0)

fline_h:
        move.l  SAVESP,%sp
        addq.l  #1,FLINECNT
        move.l  RESUME,%a0
        jmp     (%a0)

irq6_h:
        addq.l  #1,IRQCNT
        rte

unexp:
        lea     TB,%a5
        move.w  6(%sp),%d0
        and.l   #0xFFF,%d0
        or.l    #0xE0000000,%d0
        move.l  %d0,RESULT(%a5)
15:     bra     15b

fail:   move.l  #2,RESULT(%a5)
        bra     fail
fail3:  move.l  #3,RESULT(%a5)
        bra     fail3
fail4:  move.l  #4,RESULT(%a5)
        bra     fail4
fail5:  move.l  #5,RESULT(%a5)
        bra     fail5
fail6:  move.l  #6,RESULT(%a5)
        bra     fail6
fail7:  move.l  #7,RESULT(%a5)
        bra     fail7
