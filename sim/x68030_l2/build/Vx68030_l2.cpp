// Verilated -*- C++ -*-
// DESCRIPTION: Verilator output: Model implementation (design independent parts)

#include "Vx68030_l2__pch.h"

//============================================================
// Constructors

Vx68030_l2::Vx68030_l2(VerilatedContext* _vcontextp__, const char* _vcname__)
    : VerilatedModel{*_vcontextp__}
    , vlSymsp{new Vx68030_l2__Syms(contextp(), _vcname__, this)}
    , clk{vlSymsp->TOP.clk}
    , reset_n{vlSymsp->TOP.reset_n}
    , cpu_ce{vlSymsp->TOP.cpu_ce}
    , u_req{vlSymsp->TOP.u_req}
    , u_rw{vlSymsp->TOP.u_rw}
    , u_burst{vlSymsp->TOP.u_burst}
    , u_be{vlSymsp->TOP.u_be}
    , u_ready{vlSymsp->TOP.u_ready}
    , u_valid{vlSymsp->TOP.u_valid}
    , u_last{vlSymsp->TOP.u_last}
    , u_word{vlSymsp->TOP.u_word}
    , d_req{vlSymsp->TOP.d_req}
    , d_rw{vlSymsp->TOP.d_rw}
    , d_burst{vlSymsp->TOP.d_burst}
    , d_be{vlSymsp->TOP.d_be}
    , d_ce{vlSymsp->TOP.d_ce}
    , d_ready{vlSymsp->TOP.d_ready}
    , d_valid{vlSymsp->TOP.d_valid}
    , d_last{vlSymsp->TOP.d_last}
    , d_word{vlSymsp->TOP.d_word}
    , inv_a{vlSymsp->TOP.inv_a}
    , inv_b{vlSymsp->TOP.inv_b}
    , u_addr{vlSymsp->TOP.u_addr}
    , u_wdata{vlSymsp->TOP.u_wdata}
    , u_rdata{vlSymsp->TOP.u_rdata}
    , d_addr{vlSymsp->TOP.d_addr}
    , d_wdata{vlSymsp->TOP.d_wdata}
    , d_rdata{vlSymsp->TOP.d_rdata}
    , inv_a_addr{vlSymsp->TOP.inv_a_addr}
    , inv_b_addr{vlSymsp->TOP.inv_b_addr}
    , rootp{&(vlSymsp->TOP)}
{
    // Register model with the context
    contextp()->addModel(this);
}

Vx68030_l2::Vx68030_l2(const char* _vcname__)
    : Vx68030_l2(Verilated::threadContextp(), _vcname__)
{
}

//============================================================
// Destructor

Vx68030_l2::~Vx68030_l2() {
    delete vlSymsp;
}

//============================================================
// Evaluation function

#ifdef VL_DEBUG
void Vx68030_l2___024root___eval_debug_assertions(Vx68030_l2___024root* vlSelf);
#endif  // VL_DEBUG
void Vx68030_l2___024root___eval_static(Vx68030_l2___024root* vlSelf);
void Vx68030_l2___024root___eval_initial(Vx68030_l2___024root* vlSelf);
void Vx68030_l2___024root___eval_settle(Vx68030_l2___024root* vlSelf);
void Vx68030_l2___024root___eval(Vx68030_l2___024root* vlSelf);

void Vx68030_l2::eval_step() {
    VL_DEBUG_IF(VL_DBG_MSGF("+++++TOP Evaluate Vx68030_l2::eval_step\n"); );
#ifdef VL_DEBUG
    // Debug assertions
    Vx68030_l2___024root___eval_debug_assertions(&(vlSymsp->TOP));
#endif  // VL_DEBUG
    vlSymsp->__Vm_deleter.deleteAll();
    if (VL_UNLIKELY(!vlSymsp->__Vm_didInit)) {
        vlSymsp->__Vm_didInit = true;
        VL_DEBUG_IF(VL_DBG_MSGF("+ Initial\n"););
        Vx68030_l2___024root___eval_static(&(vlSymsp->TOP));
        Vx68030_l2___024root___eval_initial(&(vlSymsp->TOP));
        Vx68030_l2___024root___eval_settle(&(vlSymsp->TOP));
    }
    VL_DEBUG_IF(VL_DBG_MSGF("+ Eval\n"););
    Vx68030_l2___024root___eval(&(vlSymsp->TOP));
    // Evaluate cleanup
    Verilated::endOfEval(vlSymsp->__Vm_evalMsgQp);
}

//============================================================
// Events and timing
bool Vx68030_l2::eventsPending() { return false; }

uint64_t Vx68030_l2::nextTimeSlot() {
    VL_FATAL_MT(__FILE__, __LINE__, "", "%Error: No delays in the design");
    return 0;
}

//============================================================
// Utilities

const char* Vx68030_l2::name() const {
    return vlSymsp->name();
}

//============================================================
// Invoke final blocks

void Vx68030_l2___024root___eval_final(Vx68030_l2___024root* vlSelf);

VL_ATTR_COLD void Vx68030_l2::final() {
    Vx68030_l2___024root___eval_final(&(vlSymsp->TOP));
}

//============================================================
// Implementations of abstract methods from VerilatedModel

const char* Vx68030_l2::hierName() const { return vlSymsp->name(); }
const char* Vx68030_l2::modelName() const { return "Vx68030_l2"; }
unsigned Vx68030_l2::threads() const { return 1; }
void Vx68030_l2::prepareClone() const { contextp()->prepareClone(); }
void Vx68030_l2::atClone() const {
    contextp()->threadPoolpOnClone();
}

//============================================================
// Trace configuration

VL_ATTR_COLD void Vx68030_l2::trace(VerilatedVcdC* tfp, int levels, int options) {
    vl_fatal(__FILE__, __LINE__, __FILE__,"'Vx68030_l2::trace()' called on model that was Verilated without --trace option");
}
