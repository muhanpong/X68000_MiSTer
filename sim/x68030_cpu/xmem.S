| Memory above 16 MB ($01000000-$07FFFFFF, x68030_xmem) through the bridge and
| its second-level cache: sizes and alignments, atomic operations, code that
| runs there, copies both ways, and pages and translation tables in it.
        .equ    TB,0xE8F000
        .equ    RESULT,0
        .equ    CHK,16
        .equ    X,0x01000000
        .equ    SA,0x10000              | SRP level A
        .equ    XB,X+0x8000             | level B for VA 0-4 MB, above 16 MB
        .macro  CK n                    | Z must be set
        beq     7f
        move.l  #\n,%d7
        bra     failx
7:
        .endm

        .text
        .long   0x0000F000
        .long   start
        .org    0x400
start:  lea     TB,%a5
        move.w  #200,CHK(%a5)           | the IPL overlay goes with this access
        lea     8,%a0
        lea     unexp,%a1
        move.w  #253,%d0
1:      move.l  %a1,(%a0)+
        dbra    %d0,1b
        lea     cacrs,%a4

pass:   move.l  (%a4)+,%d0
        bmi     mmu
        movec   %d0,%cacr

        | 1: one longword in each of ten places, none of them main RAM or I/O
        move.w  #1,CHK(%a5)
        lea     places,%a0
        move.l  #0x13579BDF,%d1
1:      move.l  (%a0)+,%d2
        beq     2f
        move.l  %d2,%a1
        move.l  %d1,(%a1)
        rol.l   #3,%d1
        bra     1b
2:      lea     0x20000,%a1             | what aliases of them would hit
        cmp.l   #0x4D41494E,(%a1)
        bne     3f
        bra     4f
3:      tst.l   %d6                     | first pass: put it there
        bne     8f
4:      move.l  #0x4D41494E,(%a1)
        moveq   #1,%d6
        bra     9f
8:      move.l  #0x10,%d7
        bra     failx
9:      move.l  #0x0BADF00D,X+0x20000
        cmp.l   #0x4D41494E,0x20000
        CK      0x11
        lea     places,%a0
        move.l  #0x13579BDF,%d1
1:      move.l  (%a0)+,%d2
        beq     2f
        move.l  %d2,%a1
        cmp.l   (%a1),%d1
        CK      0x12
        rol.l   #3,%d1
        bra     1b
2:
        | 2: bytes, words and longwords at every alignment across a line
        move.w  #2,CHK(%a5)
        lea     X+0x3000,%a0
        lea     0x23000,%a1             | the same in main RAM
        moveq   #15,%d0
1:      clr.l   (%a0)+
        clr.l   (%a1)+
        dbra    %d0,1b
        lea     X+0x3000,%a0
        lea     0x23000,%a1
        move.l  #0xC1D2E3F4,%d1
        moveq   #0,%d0
2:      move.l  %d1,(%a0,%d0.l)
        move.l  %d1,(%a1,%d0.l)
        move.w  %d1,17(%a0,%d0.l)
        move.w  %d1,17(%a1,%d0.l)
        move.b  %d1,38(%a0,%d0.l)
        move.b  %d1,38(%a1,%d0.l)
        rol.l   #5,%d1
        addq.l  #3,%d1
        addq.l  #5,%d0
        cmp.l   #25,%d0
        bne     2b
        moveq   #0,%d0
3:      move.l  (%a0,%d0.l),%d2
        cmp.l   (%a1,%d0.l),%d2
        CK      0x21
        move.w  (%a0,%d0.l),%d2
        cmp.w   (%a1,%d0.l),%d2
        CK      0x22
        move.b  (%a0,%d0.l),%d2
        cmp.b   (%a1,%d0.l),%d2
        CK      0x23
        addq.l  #1,%d0
        cmp.l   #60,%d0
        bne     3b

        | 3: atomic operations, there and in main RAM
        move.w  #3,CHK(%a5)
        lea     X+0x4004,%a0
        bsr     atomic
        lea     0x24004,%a0
        bsr     atomic

        | 4: code there, with a loop longer than a line and data beside it
        move.w  #4,CHK(%a5)
        lea     code,%a0
        lea     X+0x5006,%a1
        moveq   #(codee-code)/2-1,%d0
1:      move.w  (%a0)+,(%a1)+
        dbra    %d0,1b
        movec   %cacr,%d0
        or.l    #0x808,%d0              | the caches emptied: new code
        movec   %d0,%cacr
        moveq   #0,%d1
        jsr     X+0x5006
        cmp.l   #5050,%d1
        CK      0x41

        | 5: 6 KB from main RAM up, back down elsewhere, compared
        move.w  #5,CHK(%a5)
        lea     0x25000,%a0
        lea     X+0x26010,%a1
        move.w  #1535,%d0
        move.l  #0x9E3779B1,%d1
1:      move.l  %d1,(%a0)+
        add.l   #0x9E3779B1,%d1
        dbra    %d0,1b
        lea     0x25000,%a0
        move.w  #1535,%d0
2:      move.l  (%a0)+,(%a1)+
        dbra    %d0,2b
        lea     X+0x26010,%a0
        lea     0x28000,%a1
        move.w  #191,%d0
3:      movem.l (%a0)+,%d2-%d5/%a2-%a3/%a6
        movem.l %d2-%d5/%a2-%a3/%a6,(%a1)
        lea     28(%a1),%a1
        move.l  (%a0)+,(%a1)+
        dbra    %d0,3b
        lea     0x25000,%a0
        lea     0x28000,%a1
        move.w  #1535,%d0
4:      cmp.l   (%a0)+,(%a1)+
        CK      0x51
        dbra    %d0,4b
        bra     pass

        | 6: translation with the tables up there, for pages up there and in main RAM
mmu:    move.w  #6,CHK(%a5)
        move.l  #0x3919,%d0
        movec   %d0,%cacr
        lea     SA,%a0
        move.w  #1023,%d0
1:      clr.l   (%a0)+
        dbra    %d0,1b
        move.l  #XB+2,SA
        move.l  #XB+0x1000+2,SA+12      | $00C00000: identity, for TB
        lea     XB,%a0
        moveq   #1,%d1
        move.w  #1023,%d0
2:      move.l  %d1,(%a0)+
        add.l   #0x1000,%d1
        dbra    %d0,2b
        move.l  #0xC00041,%d1           | cache inhibited
        move.w  #1023,%d0
3:      move.l  %d1,(%a0)+
        add.l   #0x1000,%d1
        dbra    %d0,3b
        move.l  #X+0x31001,XB+0x200*4   | VA $200000 -> PA $01031000
        move.l  #X+0x3D001,XB+0x201*4   | VA $201000 -> PA $0103D000
        move.l  #0x01020304,X+0x31FFE
        move.l  #0x05060708,X+0x3D000
        lea     srp_v,%a0
        pmove   (%a0),%srp
        pmove   (%a0),%crp
        pflusha
        lea     tc_v,%a0
        pmove   (%a0),%tc
        cmp.l   #0x01020506,0x200FFE    | across the two pages
        CK      0x61
        move.l  #0xCAFE1234,0x200FFE
        tas     0x201010
        moveq   #0,%d0
        lea     zero_v,%a0
        pmove   (%a0),%tc               | translation off again
        cmp.w   #0xCAFE,X+0x31FFE
        CK      0x62
        cmp.w   #0x1234,X+0x3D000
        CK      0x63
        tst.b   X+0x3D010
        bmi     4f
        move.l  #0x64,%d7
        bra     failx
4:      cmp.l   #X+0x31019,XB+0x200*4   | used and modified, written by the search
        CK      0x65
        cmp.l   #X+0x3D019,XB+0x201*4
        CK      0x66
        move.l  #1,RESULT(%a5)
5:      bra     5b

atomic: clr.l   (%a0)
        tas     (%a0)
        CK      0x31                    | it was 0
        tas     (%a0)
        bmi     1f
        move.l  #0x32,%d7
        bra     failx
1:      cmp.l   #0x80000000,(%a0)
        CK      0x33
        move.l  #0x80000000,%d0
        move.l  #0x12345678,%d1
        cas.l   %d0,%d1,(%a0)
        CK      0x34
        cmp.l   #0x12345678,(%a0)
        CK      0x35
        moveq   #5,%d0
        cas.l   %d0,%d1,(%a0)
        bne     2f
        move.l  #0x36,%d7
        bra     failx
2:      cmp.l   #0x12345678,%d0
        CK      0x37
        rts

code:   moveq   #100,%d0
1:      add.l   %d0,%d1
        move.l  %d1,0x26000
        move.l  %d1,X+0x5100
        cmp.l   X+0x5100,%d1
        bne     2f
        cmp.l   0x26000,%d1
        bne     2f
        subq.l  #1,%d0
        bne     1b
        rts
2:      moveq   #0,%d1
        rts
codee:

unexp:  move.w  6(%sp),%d7             | $E0000vvv: vector offset; its PC in D6
        and.l   #0xFFF,%d7
        or.l    #0xE0000000,%d7
        move.l  2(%sp),%d6
        move.l  %d6,0x3F00
failx:  lea     TB,%a5
        move.l  %d7,RESULT(%a5)
        bra     failx

        .align  4
cacrs:  .long   0, 0x0909, 0x3919, 0x1919, -1
places: .long   0x01000000, 0x01000010, 0x01BFFFF4, 0x01C00008, 0x01FFFFFC
        .long   0x02E80004, 0x02E8F000, 0x03000000, 0x05F0000C, 0x07FFFFF8, 0
srp_v:  .long   0x80000002, SA
tc_v:   .long   0x82C0AA00
zero_v: .long   0
