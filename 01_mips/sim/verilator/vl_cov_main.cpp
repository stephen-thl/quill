// C++ main for coverage builds (make ... COV=1).
//
// The --binary main that some Verilator versions generate does not write the
// coverage database, so coverage builds use this main instead. It runs the
// model like --binary does and, at the end, writes coverage to the file given
// by +cov_file=<name> (default coverage.dat).
//
// The Makefile passes -DVL_TOP=V<top>; the model header V<top>.h is
// included from that name.

#include <memory>
#include <string>

#include "verilated.h"
#include "verilated_cov.h"
#define VL_STR_(x) #x
#define VL_STR(x) VL_STR_(x)
#include VL_STR(VL_TOP.h)

int main(int argc, char** argv) {
    const std::unique_ptr<VerilatedContext> contextp{new VerilatedContext};
    contextp->commandArgs(argc, argv);
    contextp->traceEverOn(true);

    const std::unique_ptr<VL_TOP> topp{new VL_TOP{contextp.get(), ""}};

    // same scheduling loop as the generated --binary main
    while (!contextp->gotFinish()) {
        topp->eval();
        if (!topp->eventsPending()) break;
        contextp->time(topp->nextTimeSlot());
    }
    if (!contextp->gotFinish()) {
        VL_PRINTF("%%Warning: simulation ended with no events pending and no $finish\n");
    }
    topp->final();

    std::string cov_file = "coverage.dat";
    const char* arg = contextp->commandArgsPlusMatch("cov_file=");
    if (arg && arg[0]) cov_file = std::string(arg).substr(std::string("+cov_file=").size());
    contextp->coveragep()->write(cov_file.c_str());

    return 0;
}
