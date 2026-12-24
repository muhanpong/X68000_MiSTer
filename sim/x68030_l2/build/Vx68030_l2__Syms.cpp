// Verilated -*- C++ -*-
// DESCRIPTION: Verilator output: Symbol table implementation internals

#include "Vx68030_l2__pch.h"
#include "Vx68030_l2.h"
#include "Vx68030_l2___024root.h"

// FUNCTIONS
Vx68030_l2__Syms::~Vx68030_l2__Syms()
{
}

Vx68030_l2__Syms::Vx68030_l2__Syms(VerilatedContext* contextp, const char* namep, Vx68030_l2* modelp)
    : VerilatedSyms{contextp}
    // Setup internal state of the Syms class
    , __Vm_modelp{modelp}
    // Setup module instances
    , TOP{this, namep}
{
    // Configure time unit / time precision
    _vm_contextp__->timeunit(-12);
    _vm_contextp__->timeprecision(-12);
    // Setup each module's pointers to their submodules
    // Setup each module's pointer back to symbol table (for public functions)
    TOP.__Vconfigure(true);
}
