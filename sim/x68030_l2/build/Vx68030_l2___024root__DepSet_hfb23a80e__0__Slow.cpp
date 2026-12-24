// Verilated -*- C++ -*-
// DESCRIPTION: Verilator output: Design implementation internals
// See Vx68030_l2.h for the primary calling header

#include "Vx68030_l2__pch.h"
#include "Vx68030_l2___024root.h"

VL_ATTR_COLD void Vx68030_l2___024root___eval_static__TOP(Vx68030_l2___024root* vlSelf);

VL_ATTR_COLD void Vx68030_l2___024root___eval_static(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_static\n"); );
    // Body
    Vx68030_l2___024root___eval_static__TOP(vlSelf);
}

VL_ATTR_COLD void Vx68030_l2___024root___eval_static__TOP(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_static__TOP\n"); );
    // Body
    vlSelf->x68030_l2__DOT__st = 0U;
    vlSelf->x68030_l2__DOT__clr_n = 0U;
    vlSelf->x68030_l2__DOT__b_pend = 0U;
}

VL_ATTR_COLD void Vx68030_l2___024root___eval_initial(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_initial\n"); );
    // Body
    vlSelf->__Vtrigprevexpr___TOP__clk__0 = vlSelf->clk;
}

VL_ATTR_COLD void Vx68030_l2___024root___eval_final(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_final\n"); );
}

#ifdef VL_DEBUG
VL_ATTR_COLD void Vx68030_l2___024root___dump_triggers__stl(Vx68030_l2___024root* vlSelf);
#endif  // VL_DEBUG
VL_ATTR_COLD bool Vx68030_l2___024root___eval_phase__stl(Vx68030_l2___024root* vlSelf);

VL_ATTR_COLD void Vx68030_l2___024root___eval_settle(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_settle\n"); );
    // Init
    IData/*31:0*/ __VstlIterCount;
    CData/*0:0*/ __VstlContinue;
    // Body
    __VstlIterCount = 0U;
    vlSelf->__VstlFirstIteration = 1U;
    __VstlContinue = 1U;
    while (__VstlContinue) {
        if (VL_UNLIKELY((0x64U < __VstlIterCount))) {
#ifdef VL_DEBUG
            Vx68030_l2___024root___dump_triggers__stl(vlSelf);
#endif
            VL_FATAL_MT("../../rtl/x68030/x68030_l2.v", 25, "", "Settle region did not converge.");
        }
        __VstlIterCount = ((IData)(1U) + __VstlIterCount);
        __VstlContinue = 0U;
        if (Vx68030_l2___024root___eval_phase__stl(vlSelf)) {
            __VstlContinue = 1U;
        }
        vlSelf->__VstlFirstIteration = 0U;
    }
}

#ifdef VL_DEBUG
VL_ATTR_COLD void Vx68030_l2___024root___dump_triggers__stl(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___dump_triggers__stl\n"); );
    // Body
    if ((1U & (~ (IData)(vlSelf->__VstlTriggered.any())))) {
        VL_DBG_MSGF("         No triggers active\n");
    }
    if ((1ULL & vlSelf->__VstlTriggered.word(0U))) {
        VL_DBG_MSGF("         'stl' region trigger index 0 is active: Internal 'stl' trigger - first iteration\n");
    }
}
#endif  // VL_DEBUG

VL_ATTR_COLD void Vx68030_l2___024root___stl_sequent__TOP__0(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___stl_sequent__TOP__0\n"); );
    // Body
    vlSelf->x68030_l2__DOT__n_next = (3U & ((IData)(1U) 
                                            + (IData)(vlSelf->x68030_l2__DOT__n)));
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
    vlSelf->x68030_l2__DOT__dat_q = (((IData)(vlSelf->x68030_l2__DOT__q3) 
                                      << 0x18U) | (
                                                   ((IData)(vlSelf->x68030_l2__DOT__q2) 
                                                    << 0x10U) 
                                                   | (((IData)(vlSelf->x68030_l2__DOT__q1) 
                                                       << 8U) 
                                                      | (IData)(vlSelf->x68030_l2__DOT__q0))));
    vlSelf->x68030_l2__DOT__hit = ((IData)(vlSelf->x68030_l2__DOT__r_cache) 
                                   & ((IData)(vlSelf->x68030_l2__DOT__tag_q) 
                                      == (0x3ffU & 
                                          (vlSelf->x68030_l2__DOT__r_addr 
                                           >> 0xcU))));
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

VL_ATTR_COLD void Vx68030_l2___024root___eval_stl(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_stl\n"); );
    // Body
    if ((1ULL & vlSelf->__VstlTriggered.word(0U))) {
        Vx68030_l2___024root___stl_sequent__TOP__0(vlSelf);
    }
}

VL_ATTR_COLD void Vx68030_l2___024root___eval_triggers__stl(Vx68030_l2___024root* vlSelf);

VL_ATTR_COLD bool Vx68030_l2___024root___eval_phase__stl(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_phase__stl\n"); );
    // Init
    CData/*0:0*/ __VstlExecute;
    // Body
    Vx68030_l2___024root___eval_triggers__stl(vlSelf);
    __VstlExecute = vlSelf->__VstlTriggered.any();
    if (__VstlExecute) {
        Vx68030_l2___024root___eval_stl(vlSelf);
    }
    return (__VstlExecute);
}

#ifdef VL_DEBUG
VL_ATTR_COLD void Vx68030_l2___024root___dump_triggers__ico(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___dump_triggers__ico\n"); );
    // Body
    if ((1U & (~ (IData)(vlSelf->__VicoTriggered.any())))) {
        VL_DBG_MSGF("         No triggers active\n");
    }
    if ((1ULL & vlSelf->__VicoTriggered.word(0U))) {
        VL_DBG_MSGF("         'ico' region trigger index 0 is active: Internal 'ico' trigger - first iteration\n");
    }
}
#endif  // VL_DEBUG

#ifdef VL_DEBUG
VL_ATTR_COLD void Vx68030_l2___024root___dump_triggers__act(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___dump_triggers__act\n"); );
    // Body
    if ((1U & (~ (IData)(vlSelf->__VactTriggered.any())))) {
        VL_DBG_MSGF("         No triggers active\n");
    }
    if ((1ULL & vlSelf->__VactTriggered.word(0U))) {
        VL_DBG_MSGF("         'act' region trigger index 0 is active: @(posedge clk)\n");
    }
}
#endif  // VL_DEBUG

#ifdef VL_DEBUG
VL_ATTR_COLD void Vx68030_l2___024root___dump_triggers__nba(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___dump_triggers__nba\n"); );
    // Body
    if ((1U & (~ (IData)(vlSelf->__VnbaTriggered.any())))) {
        VL_DBG_MSGF("         No triggers active\n");
    }
    if ((1ULL & vlSelf->__VnbaTriggered.word(0U))) {
        VL_DBG_MSGF("         'nba' region trigger index 0 is active: @(posedge clk)\n");
    }
}
#endif  // VL_DEBUG

VL_ATTR_COLD void Vx68030_l2___024root___ctor_var_reset(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___ctor_var_reset\n"); );
    // Body
    vlSelf->clk = VL_RAND_RESET_I(1);
    vlSelf->reset_n = VL_RAND_RESET_I(1);
    vlSelf->cpu_ce = VL_RAND_RESET_I(1);
    vlSelf->u_req = VL_RAND_RESET_I(1);
    vlSelf->u_rw = VL_RAND_RESET_I(1);
    vlSelf->u_burst = VL_RAND_RESET_I(1);
    vlSelf->u_addr = VL_RAND_RESET_I(24);
    vlSelf->u_be = VL_RAND_RESET_I(4);
    vlSelf->u_wdata = VL_RAND_RESET_I(32);
    vlSelf->u_ready = VL_RAND_RESET_I(1);
    vlSelf->u_valid = VL_RAND_RESET_I(1);
    vlSelf->u_last = VL_RAND_RESET_I(1);
    vlSelf->u_word = VL_RAND_RESET_I(2);
    vlSelf->u_rdata = VL_RAND_RESET_I(32);
    vlSelf->d_req = VL_RAND_RESET_I(1);
    vlSelf->d_rw = VL_RAND_RESET_I(1);
    vlSelf->d_burst = VL_RAND_RESET_I(1);
    vlSelf->d_addr = VL_RAND_RESET_I(24);
    vlSelf->d_be = VL_RAND_RESET_I(4);
    vlSelf->d_wdata = VL_RAND_RESET_I(32);
    vlSelf->d_ce = VL_RAND_RESET_I(1);
    vlSelf->d_ready = VL_RAND_RESET_I(1);
    vlSelf->d_valid = VL_RAND_RESET_I(1);
    vlSelf->d_last = VL_RAND_RESET_I(1);
    vlSelf->d_word = VL_RAND_RESET_I(2);
    vlSelf->d_rdata = VL_RAND_RESET_I(32);
    vlSelf->inv_a = VL_RAND_RESET_I(1);
    vlSelf->inv_a_addr = VL_RAND_RESET_I(20);
    vlSelf->inv_b = VL_RAND_RESET_I(1);
    vlSelf->inv_b_addr = VL_RAND_RESET_I(20);
    vlSelf->x68030_l2__DOT__st = VL_RAND_RESET_I(3);
    vlSelf->x68030_l2__DOT__clr_n = VL_RAND_RESET_I(10);
    vlSelf->x68030_l2__DOT__r_addr = VL_RAND_RESET_I(22);
    vlSelf->x68030_l2__DOT__r_burst = VL_RAND_RESET_I(1);
    vlSelf->x68030_l2__DOT__r_cache = VL_RAND_RESET_I(1);
    vlSelf->x68030_l2__DOT__r_first = VL_RAND_RESET_I(1);
    vlSelf->x68030_l2__DOT__r_kill = VL_RAND_RESET_I(1);
    vlSelf->x68030_l2__DOT__r_be = VL_RAND_RESET_I(4);
    vlSelf->x68030_l2__DOT__r_wd = VL_RAND_RESET_I(32);
    vlSelf->x68030_l2__DOT__n = VL_RAND_RESET_I(2);
    vlSelf->x68030_l2__DOT__left = VL_RAND_RESET_I(2);
    vlSelf->x68030_l2__DOT__d_wbusy = VL_RAND_RESET_I(1);
    vlSelf->x68030_l2__DOT__d_rbusy = VL_RAND_RESET_I(1);
    vlSelf->x68030_l2__DOT__tag_we = VL_RAND_RESET_I(1);
    vlSelf->x68030_l2__DOT__tag_wa = VL_RAND_RESET_I(10);
    vlSelf->x68030_l2__DOT__tag_wd = VL_RAND_RESET_I(10);
    vlSelf->x68030_l2__DOT__tag_q = VL_RAND_RESET_I(10);
    for (int __Vi0 = 0; __Vi0 < 1024; ++__Vi0) {
        vlSelf->x68030_l2__DOT__tag[__Vi0] = VL_RAND_RESET_I(10);
    }
    vlSelf->x68030_l2__DOT__dat_we = VL_RAND_RESET_I(4);
    vlSelf->x68030_l2__DOT__dat_wa = VL_RAND_RESET_I(12);
    vlSelf->x68030_l2__DOT__dat_ra = VL_RAND_RESET_I(12);
    vlSelf->x68030_l2__DOT__dat_wd = VL_RAND_RESET_I(32);
    vlSelf->x68030_l2__DOT__q3 = VL_RAND_RESET_I(8);
    vlSelf->x68030_l2__DOT__q2 = VL_RAND_RESET_I(8);
    vlSelf->x68030_l2__DOT__q1 = VL_RAND_RESET_I(8);
    vlSelf->x68030_l2__DOT__q0 = VL_RAND_RESET_I(8);
    for (int __Vi0 = 0; __Vi0 < 4096; ++__Vi0) {
        vlSelf->x68030_l2__DOT__dat3[__Vi0] = VL_RAND_RESET_I(8);
    }
    for (int __Vi0 = 0; __Vi0 < 4096; ++__Vi0) {
        vlSelf->x68030_l2__DOT__dat2[__Vi0] = VL_RAND_RESET_I(8);
    }
    for (int __Vi0 = 0; __Vi0 < 4096; ++__Vi0) {
        vlSelf->x68030_l2__DOT__dat1[__Vi0] = VL_RAND_RESET_I(8);
    }
    for (int __Vi0 = 0; __Vi0 < 4096; ++__Vi0) {
        vlSelf->x68030_l2__DOT__dat0[__Vi0] = VL_RAND_RESET_I(8);
    }
    vlSelf->x68030_l2__DOT__dat_q = VL_RAND_RESET_I(32);
    vlSelf->x68030_l2__DOT__hit = VL_RAND_RESET_I(1);
    vlSelf->x68030_l2__DOT__n_next = VL_RAND_RESET_I(2);
    vlSelf->x68030_l2__DOT__fill_beat = VL_RAND_RESET_I(1);
    vlSelf->x68030_l2__DOT__b_pend = VL_RAND_RESET_I(1);
    vlSelf->x68030_l2__DOT__b_addr = VL_RAND_RESET_I(20);
    vlSelf->x68030_l2__DOT__inv = VL_RAND_RESET_I(1);
    vlSelf->x68030_l2__DOT__inv_i = VL_RAND_RESET_I(10);
    vlSelf->x68030_l2__DOT__miss_go = VL_RAND_RESET_I(1);
    vlSelf->__Vtrigprevexpr___TOP__clk__0 = VL_RAND_RESET_I(1);
}
