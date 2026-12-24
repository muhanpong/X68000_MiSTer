// Verilated -*- C++ -*-
// DESCRIPTION: Verilator output: Design internal header
// See Vx68030_l2.h for the primary calling header

#ifndef VERILATED_VX68030_L2___024ROOT_H_
#define VERILATED_VX68030_L2___024ROOT_H_  // guard

#include "verilated.h"


class Vx68030_l2__Syms;

class alignas(VL_CACHE_LINE_BYTES) Vx68030_l2___024root final : public VerilatedModule {
  public:

    // DESIGN SPECIFIC STATE
    // Anonymous structures to workaround compiler member-count bugs
    struct {
        VL_IN8(clk,0,0);
        VL_IN8(reset_n,0,0);
        VL_IN8(cpu_ce,0,0);
        VL_IN8(u_req,0,0);
        VL_IN8(u_rw,0,0);
        VL_IN8(u_burst,0,0);
        VL_IN8(u_be,3,0);
        VL_OUT8(u_ready,0,0);
        VL_OUT8(u_valid,0,0);
        VL_OUT8(u_last,0,0);
        VL_OUT8(u_word,1,0);
        VL_OUT8(d_req,0,0);
        VL_OUT8(d_rw,0,0);
        VL_OUT8(d_burst,0,0);
        VL_OUT8(d_be,3,0);
        VL_OUT8(d_ce,0,0);
        VL_IN8(d_ready,0,0);
        VL_IN8(d_valid,0,0);
        VL_IN8(d_last,0,0);
        VL_IN8(d_word,1,0);
        VL_IN8(inv_a,0,0);
        VL_IN8(inv_b,0,0);
        CData/*2:0*/ x68030_l2__DOT__st;
        CData/*0:0*/ x68030_l2__DOT__r_burst;
        CData/*0:0*/ x68030_l2__DOT__r_cache;
        CData/*0:0*/ x68030_l2__DOT__r_first;
        CData/*0:0*/ x68030_l2__DOT__r_kill;
        CData/*3:0*/ x68030_l2__DOT__r_be;
        CData/*1:0*/ x68030_l2__DOT__n;
        CData/*1:0*/ x68030_l2__DOT__left;
        CData/*0:0*/ x68030_l2__DOT__d_wbusy;
        CData/*0:0*/ x68030_l2__DOT__d_rbusy;
        CData/*0:0*/ x68030_l2__DOT__tag_we;
        CData/*3:0*/ x68030_l2__DOT__dat_we;
        CData/*7:0*/ x68030_l2__DOT__q3;
        CData/*7:0*/ x68030_l2__DOT__q2;
        CData/*7:0*/ x68030_l2__DOT__q1;
        CData/*7:0*/ x68030_l2__DOT__q0;
        CData/*0:0*/ x68030_l2__DOT__hit;
        CData/*1:0*/ x68030_l2__DOT__n_next;
        CData/*0:0*/ x68030_l2__DOT__fill_beat;
        CData/*0:0*/ x68030_l2__DOT__b_pend;
        CData/*0:0*/ x68030_l2__DOT__inv;
        CData/*0:0*/ x68030_l2__DOT__miss_go;
        CData/*0:0*/ __VstlFirstIteration;
        CData/*0:0*/ __VicoFirstIteration;
        CData/*0:0*/ __Vtrigprevexpr___TOP__clk__0;
        CData/*0:0*/ __VactContinue;
        SData/*9:0*/ x68030_l2__DOT__clr_n;
        SData/*9:0*/ x68030_l2__DOT__tag_wa;
        SData/*9:0*/ x68030_l2__DOT__tag_wd;
        SData/*9:0*/ x68030_l2__DOT__tag_q;
        SData/*11:0*/ x68030_l2__DOT__dat_wa;
        SData/*11:0*/ x68030_l2__DOT__dat_ra;
        SData/*9:0*/ x68030_l2__DOT__inv_i;
        VL_IN(u_addr,23,0);
        VL_IN(u_wdata,31,0);
        VL_OUT(u_rdata,31,0);
        VL_OUT(d_addr,23,0);
        VL_OUT(d_wdata,31,0);
        VL_IN(d_rdata,31,0);
        VL_IN(inv_a_addr,23,4);
        VL_IN(inv_b_addr,23,4);
        IData/*21:0*/ x68030_l2__DOT__r_addr;
    };
    struct {
        IData/*31:0*/ x68030_l2__DOT__r_wd;
        IData/*31:0*/ x68030_l2__DOT__dat_wd;
        IData/*31:0*/ x68030_l2__DOT__dat_q;
        IData/*19:0*/ x68030_l2__DOT__b_addr;
        IData/*31:0*/ __VactIterCount;
        VlUnpacked<SData/*9:0*/, 1024> x68030_l2__DOT__tag;
        VlUnpacked<CData/*7:0*/, 4096> x68030_l2__DOT__dat3;
        VlUnpacked<CData/*7:0*/, 4096> x68030_l2__DOT__dat2;
        VlUnpacked<CData/*7:0*/, 4096> x68030_l2__DOT__dat1;
        VlUnpacked<CData/*7:0*/, 4096> x68030_l2__DOT__dat0;
    };
    VlTriggerVec<1> __VstlTriggered;
    VlTriggerVec<1> __VicoTriggered;
    VlTriggerVec<1> __VactTriggered;
    VlTriggerVec<1> __VnbaTriggered;

    // INTERNAL VARIABLES
    Vx68030_l2__Syms* const vlSymsp;

    // CONSTRUCTORS
    Vx68030_l2___024root(Vx68030_l2__Syms* symsp, const char* v__name);
    ~Vx68030_l2___024root();
    VL_UNCOPYABLE(Vx68030_l2___024root);

    // INTERNAL METHODS
    void __Vconfigure(bool first);
};


#endif  // guard
