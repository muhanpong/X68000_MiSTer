// Verilated -*- C++ -*-
// DESCRIPTION: Verilator output: Design implementation internals
// See Vx68030_l2.h for the primary calling header

#include "Vx68030_l2__pch.h"
#include "Vx68030_l2___024root.h"

VL_INLINE_OPT void Vx68030_l2___024root___ico_sequent__TOP__0(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___ico_sequent__TOP__0\n"); );
    // Body
    vlSelf->x68030_l2__DOT__dat_wa = (0xfffU & vlSelf->x68030_l2__DOT__r_addr);
    vlSelf->x68030_l2__DOT__dat_wd = vlSelf->x68030_l2__DOT__r_wd;
    if ((4U != (IData)(vlSelf->x68030_l2__DOT__st))) {
        vlSelf->x68030_l2__DOT__dat_wa = ((0xffcU & (IData)(vlSelf->x68030_l2__DOT__dat_wa)) 
                                          | (IData)(vlSelf->d_word));
        vlSelf->x68030_l2__DOT__dat_wd = vlSelf->d_rdata;
    }
    vlSelf->u_ready = ((1U == (IData)(vlSelf->x68030_l2__DOT__st)) 
                       & ((~ (IData)(vlSelf->x68030_l2__DOT__d_wbusy)) 
                          | (IData)(vlSelf->u_rw)));
    vlSelf->x68030_l2__DOT__inv_i = (0x3ffU & ((IData)(vlSelf->inv_a)
                                                ? vlSelf->inv_a_addr
                                                : ((IData)(vlSelf->x68030_l2__DOT__b_pend)
                                                    ? vlSelf->x68030_l2__DOT__b_addr
                                                    : vlSelf->inv_b_addr)));
    vlSelf->x68030_l2__DOT__inv = ((IData)(vlSelf->inv_a) 
                                   | ((IData)(vlSelf->inv_b) 
                                      | (IData)(vlSelf->x68030_l2__DOT__b_pend)));
    vlSelf->d_ce = (1U & ((~ (IData)(vlSelf->u_valid)) 
                          | (IData)(vlSelf->cpu_ce)));
    vlSelf->x68030_l2__DOT__tag_we = 0U;
    vlSelf->x68030_l2__DOT__tag_wd = 0x3ffU;
    if ((0U != (IData)(vlSelf->x68030_l2__DOT__st))) {
        if ((1U & (~ (IData)(vlSelf->x68030_l2__DOT__inv)))) {
            if ((7U == (IData)(vlSelf->x68030_l2__DOT__st))) {
                vlSelf->x68030_l2__DOT__tag_wd = (0x3ffU 
                                                  & (vlSelf->x68030_l2__DOT__r_addr 
                                                     >> 0xcU));
            }
        }
    }
    vlSelf->x68030_l2__DOT__tag_wa = (0x3ffU & (vlSelf->x68030_l2__DOT__r_addr 
                                                >> 2U));
    if ((0U == (IData)(vlSelf->x68030_l2__DOT__st))) {
        vlSelf->x68030_l2__DOT__tag_we = 1U;
        vlSelf->x68030_l2__DOT__tag_wa = vlSelf->x68030_l2__DOT__clr_n;
    } else if (vlSelf->x68030_l2__DOT__inv) {
        vlSelf->x68030_l2__DOT__tag_we = 1U;
        vlSelf->x68030_l2__DOT__tag_wa = vlSelf->x68030_l2__DOT__inv_i;
    } else if ((7U == (IData)(vlSelf->x68030_l2__DOT__st))) {
        vlSelf->x68030_l2__DOT__tag_we = (1U & (~ (IData)(vlSelf->x68030_l2__DOT__r_kill)));
    }
    vlSelf->x68030_l2__DOT__dat_ra = (0xfffU & ((1U 
                                                 == (IData)(vlSelf->x68030_l2__DOT__st))
                                                 ? 
                                                (vlSelf->u_addr 
                                                 >> 2U)
                                                 : 
                                                ((2U 
                                                  == (IData)(vlSelf->x68030_l2__DOT__st))
                                                  ? 
                                                 ((0xffcU 
                                                   & vlSelf->x68030_l2__DOT__r_addr) 
                                                  | (3U 
                                                     & ((IData)(1U) 
                                                        + vlSelf->x68030_l2__DOT__r_addr)))
                                                  : 
                                                 ((0xffcU 
                                                   & vlSelf->x68030_l2__DOT__r_addr) 
                                                  | (3U 
                                                     & ((IData)(vlSelf->d_ce)
                                                         ? 
                                                        ((IData)(1U) 
                                                         + (IData)(vlSelf->x68030_l2__DOT__n))
                                                         : (IData)(vlSelf->x68030_l2__DOT__n)))))));
    vlSelf->x68030_l2__DOT__fill_beat = ((6U == (IData)(vlSelf->x68030_l2__DOT__st)) 
                                         & ((IData)(vlSelf->x68030_l2__DOT__d_rbusy) 
                                            & ((IData)(vlSelf->d_valid) 
                                               & (IData)(vlSelf->d_ce))));
    vlSelf->x68030_l2__DOT__dat_we = 0U;
    if ((4U == (IData)(vlSelf->x68030_l2__DOT__st))) {
        if (vlSelf->x68030_l2__DOT__hit) {
            vlSelf->x68030_l2__DOT__dat_we = vlSelf->x68030_l2__DOT__r_be;
        }
    } else if (((IData)(vlSelf->x68030_l2__DOT__fill_beat) 
                & (IData)(vlSelf->x68030_l2__DOT__r_cache))) {
        vlSelf->x68030_l2__DOT__dat_we = 0xfU;
    }
}

void Vx68030_l2___024root___eval_ico(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_ico\n"); );
    // Body
    if ((1ULL & vlSelf->__VicoTriggered.word(0U))) {
        Vx68030_l2___024root___ico_sequent__TOP__0(vlSelf);
    }
}

void Vx68030_l2___024root___eval_triggers__ico(Vx68030_l2___024root* vlSelf);

bool Vx68030_l2___024root___eval_phase__ico(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_phase__ico\n"); );
    // Init
    CData/*0:0*/ __VicoExecute;
    // Body
    Vx68030_l2___024root___eval_triggers__ico(vlSelf);
    __VicoExecute = vlSelf->__VicoTriggered.any();
    if (__VicoExecute) {
        Vx68030_l2___024root___eval_ico(vlSelf);
    }
    return (__VicoExecute);
}

void Vx68030_l2___024root___eval_act(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_act\n"); );
}

VL_INLINE_OPT void Vx68030_l2___024root___nba_sequent__TOP__0(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___nba_sequent__TOP__0\n"); );
    // Init
    SData/*9:0*/ __Vdlyvdim0__x68030_l2__DOT__tag__v0;
    __Vdlyvdim0__x68030_l2__DOT__tag__v0 = 0;
    SData/*9:0*/ __Vdlyvval__x68030_l2__DOT__tag__v0;
    __Vdlyvval__x68030_l2__DOT__tag__v0 = 0;
    CData/*0:0*/ __Vdlyvset__x68030_l2__DOT__tag__v0;
    __Vdlyvset__x68030_l2__DOT__tag__v0 = 0;
    SData/*11:0*/ __Vdlyvdim0__x68030_l2__DOT__dat3__v0;
    __Vdlyvdim0__x68030_l2__DOT__dat3__v0 = 0;
    CData/*7:0*/ __Vdlyvval__x68030_l2__DOT__dat3__v0;
    __Vdlyvval__x68030_l2__DOT__dat3__v0 = 0;
    CData/*0:0*/ __Vdlyvset__x68030_l2__DOT__dat3__v0;
    __Vdlyvset__x68030_l2__DOT__dat3__v0 = 0;
    SData/*11:0*/ __Vdlyvdim0__x68030_l2__DOT__dat2__v0;
    __Vdlyvdim0__x68030_l2__DOT__dat2__v0 = 0;
    CData/*7:0*/ __Vdlyvval__x68030_l2__DOT__dat2__v0;
    __Vdlyvval__x68030_l2__DOT__dat2__v0 = 0;
    CData/*0:0*/ __Vdlyvset__x68030_l2__DOT__dat2__v0;
    __Vdlyvset__x68030_l2__DOT__dat2__v0 = 0;
    SData/*11:0*/ __Vdlyvdim0__x68030_l2__DOT__dat1__v0;
    __Vdlyvdim0__x68030_l2__DOT__dat1__v0 = 0;
    CData/*7:0*/ __Vdlyvval__x68030_l2__DOT__dat1__v0;
    __Vdlyvval__x68030_l2__DOT__dat1__v0 = 0;
    CData/*0:0*/ __Vdlyvset__x68030_l2__DOT__dat1__v0;
    __Vdlyvset__x68030_l2__DOT__dat1__v0 = 0;
    SData/*11:0*/ __Vdlyvdim0__x68030_l2__DOT__dat0__v0;
    __Vdlyvdim0__x68030_l2__DOT__dat0__v0 = 0;
    CData/*7:0*/ __Vdlyvval__x68030_l2__DOT__dat0__v0;
    __Vdlyvval__x68030_l2__DOT__dat0__v0 = 0;
    CData/*0:0*/ __Vdlyvset__x68030_l2__DOT__dat0__v0;
    __Vdlyvset__x68030_l2__DOT__dat0__v0 = 0;
    CData/*0:0*/ __Vdly__d_req;
    __Vdly__d_req = 0;
    CData/*2:0*/ __Vdly__x68030_l2__DOT__st;
    __Vdly__x68030_l2__DOT__st = 0;
    CData/*1:0*/ __Vdly__x68030_l2__DOT__left;
    __Vdly__x68030_l2__DOT__left = 0;
    SData/*9:0*/ __Vdly__x68030_l2__DOT__clr_n;
    __Vdly__x68030_l2__DOT__clr_n = 0;
    // Body
    __Vdlyvset__x68030_l2__DOT__tag__v0 = 0U;
    __Vdlyvset__x68030_l2__DOT__dat0__v0 = 0U;
    __Vdlyvset__x68030_l2__DOT__dat1__v0 = 0U;
    __Vdlyvset__x68030_l2__DOT__dat2__v0 = 0U;
    __Vdlyvset__x68030_l2__DOT__dat3__v0 = 0U;
    __Vdly__x68030_l2__DOT__left = vlSelf->x68030_l2__DOT__left;
    __Vdly__d_req = vlSelf->d_req;
    __Vdly__x68030_l2__DOT__clr_n = vlSelf->x68030_l2__DOT__clr_n;
    __Vdly__x68030_l2__DOT__st = vlSelf->x68030_l2__DOT__st;
    if (vlSelf->x68030_l2__DOT__tag_we) {
        __Vdlyvval__x68030_l2__DOT__tag__v0 = vlSelf->x68030_l2__DOT__tag_wd;
        __Vdlyvset__x68030_l2__DOT__tag__v0 = 1U;
        __Vdlyvdim0__x68030_l2__DOT__tag__v0 = vlSelf->x68030_l2__DOT__tag_wa;
    }
    if ((1U & (IData)(vlSelf->x68030_l2__DOT__dat_we))) {
        __Vdlyvval__x68030_l2__DOT__dat0__v0 = (0xffU 
                                                & vlSelf->x68030_l2__DOT__dat_wd);
        __Vdlyvset__x68030_l2__DOT__dat0__v0 = 1U;
        __Vdlyvdim0__x68030_l2__DOT__dat0__v0 = vlSelf->x68030_l2__DOT__dat_wa;
    }
    if ((2U & (IData)(vlSelf->x68030_l2__DOT__dat_we))) {
        __Vdlyvval__x68030_l2__DOT__dat1__v0 = (0xffU 
                                                & (vlSelf->x68030_l2__DOT__dat_wd 
                                                   >> 8U));
        __Vdlyvset__x68030_l2__DOT__dat1__v0 = 1U;
        __Vdlyvdim0__x68030_l2__DOT__dat1__v0 = vlSelf->x68030_l2__DOT__dat_wa;
    }
    if ((4U & (IData)(vlSelf->x68030_l2__DOT__dat_we))) {
        __Vdlyvval__x68030_l2__DOT__dat2__v0 = (0xffU 
                                                & (vlSelf->x68030_l2__DOT__dat_wd 
                                                   >> 0x10U));
        __Vdlyvset__x68030_l2__DOT__dat2__v0 = 1U;
        __Vdlyvdim0__x68030_l2__DOT__dat2__v0 = vlSelf->x68030_l2__DOT__dat_wa;
    }
    if ((8U & (IData)(vlSelf->x68030_l2__DOT__dat_we))) {
        __Vdlyvval__x68030_l2__DOT__dat3__v0 = (vlSelf->x68030_l2__DOT__dat_wd 
                                                >> 0x18U);
        __Vdlyvset__x68030_l2__DOT__dat3__v0 = 1U;
        __Vdlyvdim0__x68030_l2__DOT__dat3__v0 = vlSelf->x68030_l2__DOT__dat_wa;
    }
    vlSelf->x68030_l2__DOT__q0 = vlSelf->x68030_l2__DOT__dat0
        [vlSelf->x68030_l2__DOT__dat_ra];
    vlSelf->x68030_l2__DOT__q1 = vlSelf->x68030_l2__DOT__dat1
        [vlSelf->x68030_l2__DOT__dat_ra];
    vlSelf->x68030_l2__DOT__q2 = vlSelf->x68030_l2__DOT__dat2
        [vlSelf->x68030_l2__DOT__dat_ra];
    vlSelf->x68030_l2__DOT__q3 = vlSelf->x68030_l2__DOT__dat3
        [vlSelf->x68030_l2__DOT__dat_ra];
    if (((IData)(vlSelf->inv_b) & ((IData)(vlSelf->inv_a) 
                                   | (IData)(vlSelf->x68030_l2__DOT__b_pend)))) {
        vlSelf->x68030_l2__DOT__b_pend = 1U;
        vlSelf->x68030_l2__DOT__b_addr = vlSelf->inv_b_addr;
    } else if ((1U & (~ (IData)(vlSelf->inv_a)))) {
        vlSelf->x68030_l2__DOT__b_pend = 0U;
    }
    vlSelf->x68030_l2__DOT__tag_q = vlSelf->x68030_l2__DOT__tag
        [(0x3ffU & ((1U == (IData)(vlSelf->x68030_l2__DOT__st))
                     ? (vlSelf->u_addr >> 4U) : (vlSelf->x68030_l2__DOT__r_addr 
                                                 >> 2U)))];
    if (vlSelf->reset_n) {
        if (((IData)(vlSelf->u_valid) & (IData)(vlSelf->cpu_ce))) {
            vlSelf->u_valid = 0U;
            vlSelf->u_last = 0U;
        }
        if ((((IData)(vlSelf->d_req) & (IData)(vlSelf->d_ready)) 
             & (IData)(vlSelf->d_ce))) {
            __Vdly__d_req = 0U;
            if (vlSelf->d_rw) {
                vlSelf->x68030_l2__DOT__d_rbusy = 1U;
            }
        }
        if (((((IData)(vlSelf->x68030_l2__DOT__d_wbusy) 
               & (~ (IData)(vlSelf->d_req))) & (IData)(vlSelf->d_valid)) 
             & (IData)(vlSelf->d_ce))) {
            vlSelf->x68030_l2__DOT__d_wbusy = 0U;
        }
        if (((IData)(vlSelf->x68030_l2__DOT__inv) & 
             ((IData)(vlSelf->x68030_l2__DOT__inv_i) 
              == (0x3ffU & (vlSelf->x68030_l2__DOT__r_addr 
                            >> 2U))))) {
            vlSelf->x68030_l2__DOT__r_kill = 1U;
        }
        if ((4U & (IData)(vlSelf->x68030_l2__DOT__st))) {
            if ((2U & (IData)(vlSelf->x68030_l2__DOT__st))) {
                if ((1U & (IData)(vlSelf->x68030_l2__DOT__st))) {
                    if ((1U & (~ (IData)(vlSelf->x68030_l2__DOT__inv)))) {
                        __Vdly__x68030_l2__DOT__st = 1U;
                    }
                } else if (vlSelf->x68030_l2__DOT__fill_beat) {
                    if (((IData)(vlSelf->x68030_l2__DOT__r_first) 
                         | (IData)(vlSelf->x68030_l2__DOT__r_burst))) {
                        vlSelf->u_valid = 1U;
                        vlSelf->u_rdata = vlSelf->d_rdata;
                        vlSelf->u_word = vlSelf->d_word;
                        vlSelf->u_last = (1U & ((~ (IData)(vlSelf->x68030_l2__DOT__r_burst)) 
                                                | (IData)(vlSelf->d_last)));
                    }
                    if (vlSelf->d_last) {
                        vlSelf->x68030_l2__DOT__d_rbusy = 0U;
                        __Vdly__x68030_l2__DOT__st 
                            = ((IData)(vlSelf->x68030_l2__DOT__r_cache)
                                ? 7U : 1U);
                    }
                    vlSelf->x68030_l2__DOT__r_first = 0U;
                }
            } else if ((1U & (IData)(vlSelf->x68030_l2__DOT__st))) {
                if (vlSelf->x68030_l2__DOT__miss_go) {
                    __Vdly__d_req = 1U;
                    vlSelf->d_rw = 1U;
                    vlSelf->d_burst = ((IData)(vlSelf->x68030_l2__DOT__r_cache) 
                                       | (IData)(vlSelf->x68030_l2__DOT__r_burst));
                    vlSelf->d_addr = (vlSelf->x68030_l2__DOT__r_addr 
                                      << 2U);
                    vlSelf->d_be = 0xfU;
                    __Vdly__x68030_l2__DOT__st = 6U;
                }
            } else {
                __Vdly__x68030_l2__DOT__st = 1U;
            }
        } else if ((2U & (IData)(vlSelf->x68030_l2__DOT__st))) {
            if ((1U & (IData)(vlSelf->x68030_l2__DOT__st))) {
                if (vlSelf->d_ce) {
                    vlSelf->u_valid = 1U;
                    vlSelf->u_rdata = vlSelf->x68030_l2__DOT__dat_q;
                    vlSelf->u_word = vlSelf->x68030_l2__DOT__n;
                    vlSelf->u_last = (0U == (IData)(vlSelf->x68030_l2__DOT__left));
                    __Vdly__x68030_l2__DOT__left = 
                        (3U & ((IData)(vlSelf->x68030_l2__DOT__left) 
                               - (IData)(1U)));
                    if ((0U == (IData)(vlSelf->x68030_l2__DOT__left))) {
                        __Vdly__x68030_l2__DOT__st = 1U;
                    }
                    vlSelf->x68030_l2__DOT__n = vlSelf->x68030_l2__DOT__n_next;
                }
            } else {
                vlSelf->x68030_l2__DOT__n = (3U & ((IData)(1U) 
                                                   + vlSelf->x68030_l2__DOT__r_addr));
                __Vdly__x68030_l2__DOT__left = 2U;
                if (vlSelf->x68030_l2__DOT__hit) {
                    vlSelf->u_valid = 1U;
                    vlSelf->u_rdata = vlSelf->x68030_l2__DOT__dat_q;
                    vlSelf->u_word = (3U & vlSelf->x68030_l2__DOT__r_addr);
                    vlSelf->u_last = (1U & (~ (IData)(vlSelf->x68030_l2__DOT__r_burst)));
                    __Vdly__x68030_l2__DOT__st = ((IData)(vlSelf->x68030_l2__DOT__r_burst)
                                                   ? 3U
                                                   : 1U);
                } else {
                    __Vdly__x68030_l2__DOT__st = 5U;
                }
            }
        } else if ((1U & (IData)(vlSelf->x68030_l2__DOT__st))) {
            if (((IData)(vlSelf->u_req) & ((IData)(vlSelf->u_ready) 
                                           & (IData)(vlSelf->cpu_ce)))) {
                vlSelf->x68030_l2__DOT__r_addr = (0x3fffffU 
                                                  & (vlSelf->u_addr 
                                                     >> 2U));
                vlSelf->x68030_l2__DOT__r_burst = vlSelf->u_burst;
                vlSelf->x68030_l2__DOT__r_cache = (3U 
                                                   != 
                                                   (3U 
                                                    & (vlSelf->u_addr 
                                                       >> 0x16U)));
                vlSelf->x68030_l2__DOT__r_be = vlSelf->u_be;
                vlSelf->x68030_l2__DOT__r_wd = vlSelf->u_wdata;
                vlSelf->x68030_l2__DOT__r_first = 1U;
                vlSelf->x68030_l2__DOT__r_kill = 0U;
                if (vlSelf->u_rw) {
                    __Vdly__x68030_l2__DOT__st = 2U;
                } else {
                    vlSelf->u_valid = 1U;
                    vlSelf->u_last = 1U;
                    vlSelf->u_word = (3U & (vlSelf->u_addr 
                                            >> 2U));
                    __Vdly__d_req = 1U;
                    vlSelf->d_rw = 0U;
                    vlSelf->d_burst = 0U;
                    vlSelf->x68030_l2__DOT__d_wbusy = 1U;
                    vlSelf->d_addr = vlSelf->u_addr;
                    vlSelf->d_be = vlSelf->u_be;
                    vlSelf->d_wdata = vlSelf->u_wdata;
                    __Vdly__x68030_l2__DOT__st = 4U;
                }
            }
        } else {
            __Vdly__x68030_l2__DOT__clr_n = (0x3ffU 
                                             & ((IData)(1U) 
                                                + (IData)(vlSelf->x68030_l2__DOT__clr_n)));
            if ((0x3ffU == (IData)(vlSelf->x68030_l2__DOT__clr_n))) {
                __Vdly__x68030_l2__DOT__st = 1U;
            }
        }
    } else {
        __Vdly__x68030_l2__DOT__st = 0U;
        __Vdly__x68030_l2__DOT__clr_n = 0U;
        vlSelf->u_valid = 0U;
        vlSelf->u_last = 0U;
        __Vdly__d_req = 0U;
        vlSelf->x68030_l2__DOT__d_wbusy = 0U;
        vlSelf->x68030_l2__DOT__d_rbusy = 0U;
    }
    if (__Vdlyvset__x68030_l2__DOT__dat0__v0) {
        vlSelf->x68030_l2__DOT__dat0[__Vdlyvdim0__x68030_l2__DOT__dat0__v0] 
            = __Vdlyvval__x68030_l2__DOT__dat0__v0;
    }
    if (__Vdlyvset__x68030_l2__DOT__dat1__v0) {
        vlSelf->x68030_l2__DOT__dat1[__Vdlyvdim0__x68030_l2__DOT__dat1__v0] 
            = __Vdlyvval__x68030_l2__DOT__dat1__v0;
    }
    if (__Vdlyvset__x68030_l2__DOT__dat2__v0) {
        vlSelf->x68030_l2__DOT__dat2[__Vdlyvdim0__x68030_l2__DOT__dat2__v0] 
            = __Vdlyvval__x68030_l2__DOT__dat2__v0;
    }
    if (__Vdlyvset__x68030_l2__DOT__dat3__v0) {
        vlSelf->x68030_l2__DOT__dat3[__Vdlyvdim0__x68030_l2__DOT__dat3__v0] 
            = __Vdlyvval__x68030_l2__DOT__dat3__v0;
    }
    if (__Vdlyvset__x68030_l2__DOT__tag__v0) {
        vlSelf->x68030_l2__DOT__tag[__Vdlyvdim0__x68030_l2__DOT__tag__v0] 
            = __Vdlyvval__x68030_l2__DOT__tag__v0;
    }
    vlSelf->x68030_l2__DOT__left = __Vdly__x68030_l2__DOT__left;
    vlSelf->d_req = __Vdly__d_req;
    vlSelf->x68030_l2__DOT__clr_n = __Vdly__x68030_l2__DOT__clr_n;
    vlSelf->x68030_l2__DOT__st = __Vdly__x68030_l2__DOT__st;
    vlSelf->x68030_l2__DOT__dat_q = (((IData)(vlSelf->x68030_l2__DOT__q3) 
                                      << 0x18U) | (
                                                   ((IData)(vlSelf->x68030_l2__DOT__q2) 
                                                    << 0x10U) 
                                                   | (((IData)(vlSelf->x68030_l2__DOT__q1) 
                                                       << 8U) 
                                                      | (IData)(vlSelf->x68030_l2__DOT__q0))));
    vlSelf->x68030_l2__DOT__inv_i = (0x3ffU & ((IData)(vlSelf->inv_a)
                                                ? vlSelf->inv_a_addr
                                                : ((IData)(vlSelf->x68030_l2__DOT__b_pend)
                                                    ? vlSelf->x68030_l2__DOT__b_addr
                                                    : vlSelf->inv_b_addr)));
    vlSelf->x68030_l2__DOT__inv = ((IData)(vlSelf->inv_a) 
                                   | ((IData)(vlSelf->inv_b) 
                                      | (IData)(vlSelf->x68030_l2__DOT__b_pend)));
    vlSelf->x68030_l2__DOT__n_next = (3U & ((IData)(1U) 
                                            + (IData)(vlSelf->x68030_l2__DOT__n)));
    vlSelf->d_ce = (1U & ((~ (IData)(vlSelf->u_valid)) 
                          | (IData)(vlSelf->cpu_ce)));
    vlSelf->x68030_l2__DOT__hit = ((IData)(vlSelf->x68030_l2__DOT__r_cache) 
                                   & ((IData)(vlSelf->x68030_l2__DOT__tag_q) 
                                      == (0x3ffU & 
                                          (vlSelf->x68030_l2__DOT__r_addr 
                                           >> 0xcU))));
    vlSelf->x68030_l2__DOT__dat_wa = (0xfffU & vlSelf->x68030_l2__DOT__r_addr);
    vlSelf->x68030_l2__DOT__dat_wd = vlSelf->x68030_l2__DOT__r_wd;
    if ((4U != (IData)(vlSelf->x68030_l2__DOT__st))) {
        vlSelf->x68030_l2__DOT__dat_wa = ((0xffcU & (IData)(vlSelf->x68030_l2__DOT__dat_wa)) 
                                          | (IData)(vlSelf->d_word));
        vlSelf->x68030_l2__DOT__dat_wd = vlSelf->d_rdata;
    }
    vlSelf->u_ready = ((1U == (IData)(vlSelf->x68030_l2__DOT__st)) 
                       & ((~ (IData)(vlSelf->x68030_l2__DOT__d_wbusy)) 
                          | (IData)(vlSelf->u_rw)));
    vlSelf->x68030_l2__DOT__miss_go = ((5U == (IData)(vlSelf->x68030_l2__DOT__st)) 
                                       & ((~ (IData)(vlSelf->x68030_l2__DOT__d_wbusy)) 
                                          & (~ (IData)(vlSelf->d_req))));
    vlSelf->x68030_l2__DOT__tag_we = 0U;
    vlSelf->x68030_l2__DOT__tag_wd = 0x3ffU;
    if ((0U != (IData)(vlSelf->x68030_l2__DOT__st))) {
        if ((1U & (~ (IData)(vlSelf->x68030_l2__DOT__inv)))) {
            if ((7U == (IData)(vlSelf->x68030_l2__DOT__st))) {
                vlSelf->x68030_l2__DOT__tag_wd = (0x3ffU 
                                                  & (vlSelf->x68030_l2__DOT__r_addr 
                                                     >> 0xcU));
            }
        }
    }
    vlSelf->x68030_l2__DOT__tag_wa = (0x3ffU & (vlSelf->x68030_l2__DOT__r_addr 
                                                >> 2U));
    if ((0U == (IData)(vlSelf->x68030_l2__DOT__st))) {
        vlSelf->x68030_l2__DOT__tag_we = 1U;
        vlSelf->x68030_l2__DOT__tag_wa = vlSelf->x68030_l2__DOT__clr_n;
    } else if (vlSelf->x68030_l2__DOT__inv) {
        vlSelf->x68030_l2__DOT__tag_we = 1U;
        vlSelf->x68030_l2__DOT__tag_wa = vlSelf->x68030_l2__DOT__inv_i;
    } else if ((7U == (IData)(vlSelf->x68030_l2__DOT__st))) {
        vlSelf->x68030_l2__DOT__tag_we = (1U & (~ (IData)(vlSelf->x68030_l2__DOT__r_kill)));
    }
    vlSelf->x68030_l2__DOT__dat_ra = (0xfffU & ((1U 
                                                 == (IData)(vlSelf->x68030_l2__DOT__st))
                                                 ? 
                                                (vlSelf->u_addr 
                                                 >> 2U)
                                                 : 
                                                ((2U 
                                                  == (IData)(vlSelf->x68030_l2__DOT__st))
                                                  ? 
                                                 ((0xffcU 
                                                   & vlSelf->x68030_l2__DOT__r_addr) 
                                                  | (3U 
                                                     & ((IData)(1U) 
                                                        + vlSelf->x68030_l2__DOT__r_addr)))
                                                  : 
                                                 ((0xffcU 
                                                   & vlSelf->x68030_l2__DOT__r_addr) 
                                                  | (3U 
                                                     & ((IData)(vlSelf->d_ce)
                                                         ? 
                                                        ((IData)(1U) 
                                                         + (IData)(vlSelf->x68030_l2__DOT__n))
                                                         : (IData)(vlSelf->x68030_l2__DOT__n)))))));
    vlSelf->x68030_l2__DOT__fill_beat = ((6U == (IData)(vlSelf->x68030_l2__DOT__st)) 
                                         & ((IData)(vlSelf->x68030_l2__DOT__d_rbusy) 
                                            & ((IData)(vlSelf->d_valid) 
                                               & (IData)(vlSelf->d_ce))));
    vlSelf->x68030_l2__DOT__dat_we = 0U;
    if ((4U == (IData)(vlSelf->x68030_l2__DOT__st))) {
        if (vlSelf->x68030_l2__DOT__hit) {
            vlSelf->x68030_l2__DOT__dat_we = vlSelf->x68030_l2__DOT__r_be;
        }
    } else if (((IData)(vlSelf->x68030_l2__DOT__fill_beat) 
                & (IData)(vlSelf->x68030_l2__DOT__r_cache))) {
        vlSelf->x68030_l2__DOT__dat_we = 0xfU;
    }
}

void Vx68030_l2___024root___eval_nba(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_nba\n"); );
    // Body
    if ((1ULL & vlSelf->__VnbaTriggered.word(0U))) {
        Vx68030_l2___024root___nba_sequent__TOP__0(vlSelf);
    }
}

void Vx68030_l2___024root___eval_triggers__act(Vx68030_l2___024root* vlSelf);

bool Vx68030_l2___024root___eval_phase__act(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_phase__act\n"); );
    // Init
    VlTriggerVec<1> __VpreTriggered;
    CData/*0:0*/ __VactExecute;
    // Body
    Vx68030_l2___024root___eval_triggers__act(vlSelf);
    __VactExecute = vlSelf->__VactTriggered.any();
    if (__VactExecute) {
        __VpreTriggered.andNot(vlSelf->__VactTriggered, vlSelf->__VnbaTriggered);
        vlSelf->__VnbaTriggered.thisOr(vlSelf->__VactTriggered);
        Vx68030_l2___024root___eval_act(vlSelf);
    }
    return (__VactExecute);
}

bool Vx68030_l2___024root___eval_phase__nba(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_phase__nba\n"); );
    // Init
    CData/*0:0*/ __VnbaExecute;
    // Body
    __VnbaExecute = vlSelf->__VnbaTriggered.any();
    if (__VnbaExecute) {
        Vx68030_l2___024root___eval_nba(vlSelf);
        vlSelf->__VnbaTriggered.clear();
    }
    return (__VnbaExecute);
}

#ifdef VL_DEBUG
VL_ATTR_COLD void Vx68030_l2___024root___dump_triggers__ico(Vx68030_l2___024root* vlSelf);
#endif  // VL_DEBUG
#ifdef VL_DEBUG
VL_ATTR_COLD void Vx68030_l2___024root___dump_triggers__nba(Vx68030_l2___024root* vlSelf);
#endif  // VL_DEBUG
#ifdef VL_DEBUG
VL_ATTR_COLD void Vx68030_l2___024root___dump_triggers__act(Vx68030_l2___024root* vlSelf);
#endif  // VL_DEBUG

void Vx68030_l2___024root___eval(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval\n"); );
    // Init
    IData/*31:0*/ __VicoIterCount;
    CData/*0:0*/ __VicoContinue;
    IData/*31:0*/ __VnbaIterCount;
    CData/*0:0*/ __VnbaContinue;
    // Body
    __VicoIterCount = 0U;
    vlSelf->__VicoFirstIteration = 1U;
    __VicoContinue = 1U;
    while (__VicoContinue) {
        if (VL_UNLIKELY((0x64U < __VicoIterCount))) {
#ifdef VL_DEBUG
            Vx68030_l2___024root___dump_triggers__ico(vlSelf);
#endif
            VL_FATAL_MT("../../rtl/x68030/x68030_l2.v", 25, "", "Input combinational region did not converge.");
        }
        __VicoIterCount = ((IData)(1U) + __VicoIterCount);
        __VicoContinue = 0U;
        if (Vx68030_l2___024root___eval_phase__ico(vlSelf)) {
            __VicoContinue = 1U;
        }
        vlSelf->__VicoFirstIteration = 0U;
    }
    __VnbaIterCount = 0U;
    __VnbaContinue = 1U;
    while (__VnbaContinue) {
        if (VL_UNLIKELY((0x64U < __VnbaIterCount))) {
#ifdef VL_DEBUG
            Vx68030_l2___024root___dump_triggers__nba(vlSelf);
#endif
            VL_FATAL_MT("../../rtl/x68030/x68030_l2.v", 25, "", "NBA region did not converge.");
        }
        __VnbaIterCount = ((IData)(1U) + __VnbaIterCount);
        __VnbaContinue = 0U;
        vlSelf->__VactIterCount = 0U;
        vlSelf->__VactContinue = 1U;
        while (vlSelf->__VactContinue) {
            if (VL_UNLIKELY((0x64U < vlSelf->__VactIterCount))) {
#ifdef VL_DEBUG
                Vx68030_l2___024root___dump_triggers__act(vlSelf);
#endif
                VL_FATAL_MT("../../rtl/x68030/x68030_l2.v", 25, "", "Active region did not converge.");
            }
            vlSelf->__VactIterCount = ((IData)(1U) 
                                       + vlSelf->__VactIterCount);
            vlSelf->__VactContinue = 0U;
            if (Vx68030_l2___024root___eval_phase__act(vlSelf)) {
                vlSelf->__VactContinue = 1U;
            }
        }
        if (Vx68030_l2___024root___eval_phase__nba(vlSelf)) {
            __VnbaContinue = 1U;
        }
    }
}

#ifdef VL_DEBUG
void Vx68030_l2___024root___eval_debug_assertions(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_debug_assertions\n"); );
    // Body
    if (VL_UNLIKELY((vlSelf->clk & 0xfeU))) {
        Verilated::overWidthError("clk");}
    if (VL_UNLIKELY((vlSelf->reset_n & 0xfeU))) {
        Verilated::overWidthError("reset_n");}
    if (VL_UNLIKELY((vlSelf->cpu_ce & 0xfeU))) {
        Verilated::overWidthError("cpu_ce");}
    if (VL_UNLIKELY((vlSelf->u_req & 0xfeU))) {
        Verilated::overWidthError("u_req");}
    if (VL_UNLIKELY((vlSelf->u_rw & 0xfeU))) {
        Verilated::overWidthError("u_rw");}
    if (VL_UNLIKELY((vlSelf->u_burst & 0xfeU))) {
        Verilated::overWidthError("u_burst");}
    if (VL_UNLIKELY((vlSelf->u_addr & 0xff000000U))) {
        Verilated::overWidthError("u_addr");}
    if (VL_UNLIKELY((vlSelf->u_be & 0xf0U))) {
        Verilated::overWidthError("u_be");}
    if (VL_UNLIKELY((vlSelf->d_ready & 0xfeU))) {
        Verilated::overWidthError("d_ready");}
    if (VL_UNLIKELY((vlSelf->d_valid & 0xfeU))) {
        Verilated::overWidthError("d_valid");}
    if (VL_UNLIKELY((vlSelf->d_last & 0xfeU))) {
        Verilated::overWidthError("d_last");}
    if (VL_UNLIKELY((vlSelf->d_word & 0xfcU))) {
        Verilated::overWidthError("d_word");}
    if (VL_UNLIKELY((vlSelf->inv_a & 0xfeU))) {
        Verilated::overWidthError("inv_a");}
    if (VL_UNLIKELY((vlSelf->inv_a_addr & 0xfff00000U))) {
        Verilated::overWidthError("inv_a_addr");}
    if (VL_UNLIKELY((vlSelf->inv_b & 0xfeU))) {
        Verilated::overWidthError("inv_b");}
    if (VL_UNLIKELY((vlSelf->inv_b_addr & 0xfff00000U))) {
        Verilated::overWidthError("inv_b_addr");}
}
#endif  // VL_DEBUG
