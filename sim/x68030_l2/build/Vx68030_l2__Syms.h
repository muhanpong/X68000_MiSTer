// Verilated -*- C++ -*-
// DESCRIPTION: Verilator output: Symbol table internal header
//
// Internal details; most calling programs do not need this header,
// unless using verilator public meta comments.

#ifndef VERILATED_VX68030_L2__SYMS_H_
#define VERILATED_VX68030_L2__SYMS_H_  // guard

#include "verilated.h"

// INCLUDE MODEL CLASS

#include "Vx68030_l2.h"

// INCLUDE MODULE CLASSES
#include "Vx68030_l2___024root.h"

// SYMS CLASS (contains all model state)
class alignas(VL_CACHE_LINE_BYTES)Vx68030_l2__Syms final : public VerilatedSyms {
  public:
    // INTERNAL STATE
    Vx68030_l2* const __Vm_modelp;
    VlDeleter __Vm_deleter;
    bool __Vm_didInit = false;

    // MODULE INSTANCE STATE
    Vx68030_l2___024root           TOP;

    // CONSTRUCTORS
    Vx68030_l2__Syms(VerilatedContext* contextp, const char* namep, Vx68030_l2* modelp);
    ~Vx68030_l2__Syms();

    // METHODS
    const char* name() { return TOP.name(); }
};

#endif  // guard
