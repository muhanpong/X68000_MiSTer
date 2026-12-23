| MMU test through the X68000 bridge, with NetBSD/m68k's 68030 set-up:
| TC $82C0AA00 (SRE, 4 KB pages, TIA 10, TIB 10), SRP for the kernel, CRP for
| the user, short descriptors, faults repaired and restarted with RTE.
        .equ    TB,0xE8F000
        .equ    RESULT,0
        .equ    COUNTER,4
        .equ    IRQ6,8
        .equ    CHK,16
        .equ    SA,0x10000              | SRP level A
        .equ    SB0,0x11000             | VA $00000000-$003FFFFF
        .equ    SB3,0x12000             | VA $00C00000-$00FFFFFF
        .equ    UA,0x13000              | CRP level A
        .equ    UB,0x14000
        .equ    W,0x80000000            | physical memory window, cache inhibited
        .equ    V,0x3000                | variables
        .equ    NBERR,V
        .equ    SSW,V+4
        .equ    FA,V+8
        .equ    FIXA,V+12
        .equ    FIXV,V+16
        .equ    MODE,V+20               | 0: unexpected, 1: repair, 2: resume at RESUME
        .equ    RESUME,V+24
        .equ    SAVESP,V+28
        .equ    NIRQ,V+32
        .equ    NTRAP,V+36
        .equ    FMT,V+40
        .equ    TMP,V+48
        .equ    PASSNO,V+64
        .macro  PDE va                  | a0 = window address of the kernel PTE of \va
        lea     W+SB0+(\va>>10),%a0
        .endm
        .macro  FAIL n
        move.l  #\n,%d7
        bra     failx
        .endm
        .macro  CKEQ n                  | Z must be set
        beq     7f
        FAIL    \n
7:
        .endm
        .macro  EXPECT pte, val         | the next access faults once; PTE gets \val
        move.l  #W+\pte,FIXA
        move.l  #\val,FIXV
        move.w  #1,MODE
        clr.l   NBERR
        .endm

        .text
        .long   0x0000F000
        .long   start
        .org    0x400
start:  lea     TB,%a5
        move.w  #100,CHK(%a5)           | the IPL overlay goes with this access
        clr.l   PASSNO
        lea     8,%a0
        lea     unexp,%a1
        move.w  #253,%d0
1:      move.l  %a1,(%a0)+
        dbra    %d0,1b
        move.l  #berr_h,8
        move.l  #irq_h,0x4C*4
        move.l  #trap_h,32*4

pass:   | ---------------- once per cache setting
        move.w  #0x2700,%sr
        moveq   #0,%d0
        movec   %d0,%cacr
        bsr     tables
        lea     srp_v,%a0
        pmove   (%a0),%srp
        lea     crp_v,%a0
        pmove   (%a0),%crp
        pflusha
        lea     tc_v,%a0
        pmove   (%a0),%tc
        move.l  PASSNO,%d0
        move.l  (cacrs,%pc,%d0.l*4),%d0
        movec   %d0,%cacr

        | 1: translation is on
        move.w  #1,CHK(%a5)
        move.l  W+0x400,%d0
        cmp.l   0x400,%d0
        CKEQ    0x11
        move.l  0x100000,%d0            | VA $100000 -> PA $20000
        cmp.l   #0xA0020000,%d0
        CKEQ    0x12

        | 2: a long across two pages that are apart in memory, both ways
        move.w  #2,CHK(%a5)
        move.l  #0x11223344,0x100FFE
        cmp.w   #0x1122,W+0x20FFE
        CKEQ    0x21
        cmp.w   #0x3344,W+0x22000
        CKEQ    0x22
        cmp.l   #0x11223344,0x100FFE
        CKEQ    0x23
        move.l  #0x55667788,0x100FFD
        cmp.l   #0x55667788,0x100FFD
        CKEQ    0x24
        cmp.b   #0x88,W+0x22000
        CKEQ    0x25

        | 3: history bits
        move.w  #3,CHK(%a5)
        PDE     0x102000
        cmp.l   #0x00023001,(%a0)
        CKEQ    0x31
        tst.l   0x102000
        cmp.l   #0x00023009,(%a0)
        CKEQ    0x32
        move.b  #1,0x102004
        cmp.l   #0x00023019,(%a0)
        CKEQ    0x33

        | 4: write to a read-only page (copy on write)
        move.w  #4,CHK(%a5)
        lea     0x103010,%a1
        cmp.l   #0xA0024010,(%a1)
        CKEQ    0x41
        EXPECT  SB0+0x40C,0x00024001
        move.l  #0xC0C0AAAA,(%a1)+
        cmp.l   #1,NBERR
        CKEQ    0x42
        cmp.l   #0x103014,%a1
        CKEQ    0x43
        cmp.l   #0xC0C0AAAA,W+0x24010
        CKEQ    0x44
        cmp.l   #0x103010,FA
        CKEQ    0x45
        btst    #6,SSW+3                | RW = 0: a write
        CKEQ    0x46

        | 5: demand page, read with a side effect
        move.w  #5,CHK(%a5)
        lea     0x104020,%a1
        EXPECT  SB0+0x410,0x00025001
        move.l  (%a1)+,%d1
        cmp.l   #1,NBERR
        CKEQ    0x51
        cmp.l   #0xA0025020,%d1
        CKEQ    0x52
        cmp.l   #0x104024,%a1
        CKEQ    0x53

        | 6: MOVEM out and in across a missing page
        move.w  #6,CHK(%a5)
        lea     0x106010,%a1
        movem.l regs,%d0-%d6
        EXPECT  SB0+0x414,0x00026001
        movem.l %d0-%d6,-(%a1)
        cmp.l   #1,NBERR
        CKEQ    0x61
        cmp.l   #0x105FF4,%a1
        CKEQ    0x62
        PDE     0x106000
        move.l  (%a0),%d3
        clr.l   (%a0)
        pflush  #5,#7,0x106000
        EXPECT  SB0+0x418,0
        move.l  %d3,FIXV
        moveq   #0,%d0
        moveq   #0,%d6
        movem.l (%a1)+,%d0-%d6
        cmp.l   #1,NBERR
        CKEQ    0x63
        cmp.l   regs,%d0
        CKEQ    0x64
        cmp.l   regs+24,%d6
        CKEQ    0x65
        cmp.l   #0x106010,%a1
        CKEQ    0x66

        | 7: code in missing pages, running over the page boundary
        move.w  #7,CHK(%a5)
        lea     W+0x28FF0,%a1           | VA $107FF0 -> PA $28FF0, VA $108000 -> PA $2A000
        moveq   #7,%d0
2:      move.w  #0x5282,(%a1)+          | addq.l #1,d2
        dbra    %d0,2b
        lea     W+0x2A000,%a1
        moveq   #7,%d0
3:      move.w  #0x5282,(%a1)+
        dbra    %d0,3b
        move.w  #0x4E75,(%a1)
        moveq   #0,%d2
        EXPECT  SB0+0x41C,0x00028001
        move.l  #W+SB0+0x420,FIXA+0x100 | the second fault's repair
        move.l  #0x0002A001,FIXV+0x100
        move.w  #3,MODE
        jsr     0x107FF0
        cmp.l   #16,%d2
        CKEQ    0x71
        cmp.l   #2,NBERR
        CKEQ    0x72

        | 8: TAS and CAS: read-modify-write on a missing, then a mapped page
        move.w  #8,CHK(%a5)
        clr.l   W+0x2B000
        EXPECT  SB0+0x424,0x0002B001
        tas     0x109000
        CKEQ    0x81
        cmp.b   #0x80,W+0x2B000
        CKEQ    0x82
        cmp.l   #1,NBERR
        CKEQ    0x83
        move.l  #0x01020304,0x109008
        move.l  #0x01020304,%d0
        move.l  #0xF1F2F3F4,%d1
        cas.l   %d0,%d1,0x109008
        CKEQ    0x84
        cmp.l   #0xF1F2F3F4,W+0x2B008
        CKEQ    0x85

        | 9: misaligned long, its second half on a missing page
        move.w  #9,CHK(%a5)
        EXPECT  SB0+0x42C,0x0002D001    | VA $10B000
        move.l  0x10AFFE,%d1
        cmp.l   #1,NBERR
        CKEQ    0x91
        cmp.l   #0xCFFCA002,%d1
        CKEQ    0x92
        cmp.l   #0x10B000,FA
        CKEQ    0x93

        | 10: a device through a mapped page: every read reaches it, once
        move.w  #10,CHK(%a5)
        move.w  0x10C000+COUNTER,%d1
        move.w  0x10C000+COUNTER,%d2
        addq.w  #1,%d1
        cmp.w   %d1,%d2
        CKEQ    0xA1
        EXPECT  SB0+0x434,0x00E8F041    | a missing device page: one read after the repair
        move.w  0x10D000+COUNTER,%d3
        addq.w  #1,%d2
        cmp.w   %d2,%d3
        CKEQ    0xA2

        | 11: interrupts with the vectors and the stack in mapped pages
        move.w  #11,CHK(%a5)
        lea     0,%a0
        lea     0x10E000,%a1            | -> PA $2F000
        move.w  #255,%d0
4:      move.l  (%a0)+,(%a1)+
        dbra    %d0,4b
        lea     0x10E000,%a0
        movec   %a0,%vbr
        clr.l   NIRQ
        move.w  #0x2000,%sr
        move.w  #1,IRQ6(%a5)
        move.l  #20000,%d0
5:      tst.l   NIRQ
        bne     6f
        subq.l  #1,%d0
        bne     5b
        FAIL    0xB1
6:      move.w  #0x2700,%sr
        moveq   #0,%d0
        movec   %d0,%vbr

        | 12: user space on the CRP
        move.w  #12,CHK(%a5)
        lea     ucode,%a0               | user text: VA $1000 -> PA $30000
        lea     W+0x30000,%a1
        move.w  #(ucend-ucode)/2,%d0
8:      move.w  (%a0)+,(%a1)+
        dbra    %d0,8b
        clr.l   NTRAP
        movec   %cacr,%d0
        or.w    #0x0808,%d0             | new code: empty the caches
        movec   %d0,%cacr
        lea     0x5000,%a0              | user stack: VA $4000-$4FFF, missing
        move.l  %a0,%usp
        EXPECT  UB+0x10,0x00033001
        move.l  #W+UB+0x0C,FIXA+0x100   | then data VA $3000, missing
        move.l  #0x00032001,FIXV+0x100
        move.w  #3,MODE
        move.l  %sp,SAVESP
        clr.w   -(%sp)
        move.l  #0x1000,-(%sp)
        clr.w   -(%sp)
        rte
uback:  cmp.l   #1,NTRAP
        CKEQ    0xC1
        cmp.l   #2,NBERR
        CKEQ    0xC2
        cmp.l   #0x600DF00D,W+0x33FFC   | pushed on the user stack
        CKEQ    0xC3
        cmp.l   #0xA0032000,%d5         | read from the user's missing page
        CKEQ    0xC4
        cmp.l   #0xBEEF0001,W+0x31000   | user VA $2000 -> PA $31000
        CKEQ    0xC5
        moveq   #1,%d0                  | copyin, copyout
        movec   %d0,%sfc
        movec   %d0,%dfc
        moves.l 0x2000,%d1
        cmp.l   #0xBEEF0001,%d1
        CKEQ    0xC6
        move.l  #0xBEEF0002,%d1
        moves.l %d1,0x2000
        cmp.l   #0xBEEF0002,W+0x31000
        CKEQ    0xC7
        cmp.l   #0xBEEF0002,0x2000      | the kernel's own $2000 is another page
        bne     9f
        FAIL    0xC8
9:
        | 13: badaddr(): no device there, with the MMU on
        move.w  #13,CHK(%a5)
        clr.l   NBERR
        move.w  #2,MODE
        move.l  #10f,RESUME
        move.l  %sp,SAVESP
        tst.w   0xE9E000
        FAIL    0xD1
10:     cmp.l   #1,NBERR
        CKEQ    0xD2

        | next cache setting
        clr.l   TMP
        pmove   TMP,%tc
        addq.l  #1,PASSNO
        cmp.l   #4,PASSNO
        bne     pass
        move.w  #14,CHK(%a5)
        move.l  #1,RESULT(%a5)
11:     bra     11b

        .balign 4
cacrs:  .long   0x0808,0x2101,0x0909,0x3919 | off; both, WA (IPL 1.3); both, no WA; bursts
srp_v:  .long   0x7FFF0002,SA
crp_v:  .long   0x7FFF0002,UA
tc_v:   .long   0x82C0AA00
regs:   .long   0xD0D00000,0xD1D10001,0xD2D20002,0xD3D30003,0xD4D40004,0xD5D50005,0xD6D60006

| user code at VA $1000: the stack page and then the data page are missing
ucode:  move.l  #0x600DF00D,-(%sp)
        move.l  0x3000,%d5
        move.l  #0xBEEF0001,0x2000
        trap    #0
12:     bra     12b
ucend:

| page tables and page contents (translation off)
tables: lea     SA,%a0
        move.w  #0x13FF,%d0             | five 4 KB tables
1:      clr.l   (%a0)+
        dbra    %d0,1b
        move.l  #SB0+2,SA
        move.l  #SB3+2,SA+12
        move.l  #0x41,SA+0x800          | VA $80000000: PA 0, 4 MB, CI
        move.l  #UB+2,UA
        lea     SB0,%a0                 | the first megabyte onto itself
        moveq   #1,%d1
        move.w  #255,%d0
2:      move.l  %d1,(%a0)+
        add.l   #0x1000,%d1
        dbra    %d0,2b
        lea     SB3,%a0                 | I/O, ROM onto themselves, CI
        move.l  #0x00C00041,%d1
        move.w  #1023,%d0
3:      move.l  %d1,(%a0)+
        add.l   #0x1000,%d1
        dbra    %d0,3b
        lea     SB0+0x400,%a0
        lea     ptes,%a1
        moveq   #15,%d0
4:      move.l  (%a1)+,(%a0)+
        dbra    %d0,4b
        move.l  #0x00030001,UB+4
        move.l  #0x00031001,UB+8
        lea     0x20000,%a0             | each long holds its address + $A0000000
        moveq   #19,%d2                 | the first and last 16 of twenty pages
5:      moveq   #15,%d0
6:      move.l  %a0,%d1
        or.l    #0xA0000000,%d1
        move.l  %d1,(%a0)
        add.l   #0xFC0,%d1
        move.l  %d1,0xFC0(%a0)
        addq.l  #4,%a0
        dbra    %d0,6b
        lea     0x1000-64(%a0),%a0
        dbra    %d2,5b
        rts
        | VA $100000..$10F000
ptes:   .long   0x00020001,0x00022001,0x00023001,0x00024005
        .long   0,0,0x00027001,0
        .long   0,0,0x0002C001,0
        .long   0x00E8F041,0,0x0002F001,0

berr_h: movem.l %d0-%d1/%a0-%a1,-(%sp)
        addq.l  #1,NBERR
        moveq   #0,%d0
        move.w  16+10(%sp),%d0
        move.l  %d0,SSW
        move.w  16+6(%sp),%d0
        move.l  %d0,FMT
        move.l  16+16(%sp),FA
        move.w  MODE,%d0
        beq     2f
        cmp.w   #2,%d0
        beq     3f
        move.l  FIXA,%a0
        move.l  FIXV,(%a0)
        cmp.w   #3,%d0
        bne     1f
        move.l  FIXA+0x100,FIXA         | another one follows
        move.l  FIXV+0x100,FIXV
        move.w  #1,MODE
        pflusha
        movem.l (%sp)+,%d0-%d1/%a0-%a1
        rte
1:      clr.w   MODE
        pflusha
        movem.l (%sp)+,%d0-%d1/%a0-%a1
        rte
2:      move.l  #0xBE000000,%d7
        or.w    SSW+2,%d7
        bra     failx
3:      clr.w   MODE
        move.l  SAVESP,%sp
        move.l  RESUME,%a0
        jmp     (%a0)

irq_h:  addq.l  #1,NIRQ
        rte
trap_h: addq.l  #1,NTRAP
        move.l  SAVESP,%sp
        jmp     uback
unexp:  move.w  6(%sp),%d7
        and.l   #0xFFF,%d7
        or.l    #0xE0000000,%d7
failx:  lea     TB,%a5
        move.l  PASSNO,%d6
        swap    %d6
        or.l    %d6,%d7                 | $000p00nn: pass p, check nn
        move.l  %d7,RESULT(%a5)
        bra     failx
