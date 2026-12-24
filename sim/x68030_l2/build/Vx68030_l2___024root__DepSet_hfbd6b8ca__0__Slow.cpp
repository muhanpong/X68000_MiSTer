// Verilated -*- C++ -*-
// DESCRIPTION: Verilator output: Design implementation internals
// See Vx68030_l2.h for the primary calling header

#include "Vx68030_l2__pch.h"
#include "Vx68030_l2__Syms.h"
#include "Vx68030_l2___024root.h"

#ifdef VL_DEBUG
VL_ATTR_COLD void Vx68030_l2___024root___dump_triggers__stl(Vx68030_l2___024root* vlSelf);
#endif  // VL_DEBUG

VL_ATTR_COLD void Vx68030_l2___024root___eval_triggers__stl(Vx68030_l2___024root* vlSelf) {
    if (false && vlSelf) {}  // Prevent unused
    Vx68030_l2__Syms* const __restrict vlSymsp VL_ATTR_UNUSED = vlSelf->vlSymsp;
    VL_DEBUG_IF(VL_DBG_MSGF("+    Vx68030_l2___024root___eval_triggers__stl\n"); );
    // Body
    vlSelf->__VstlTriggered.set(0U, (IData)(vlSelf->__VstlFirstIteration));
#ifdef VL_DEBUG
    if (VL_UNLIKELY(vlSymsp->_vm_contextp__->debug())) {
        Vx68030_l2___024root___dump_triggers__stl(vlSelf);
    }
#endif
}
