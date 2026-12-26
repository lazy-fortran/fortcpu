// What the official instruction tests need, for a machine without control registers:
// the number of the failed test, or 165, goes to the serial interface. A processor that
// loses values would send 0.
#define RVTEST_RV64U
#define RVTEST_CODE_BEGIN .globl _start; _start: li gp, 0;
#define RVTEST_CODE_END finish: li t0, 0x10000000; sb gp, 0(t0); ecall;
#define TESTNUM gp
#define RVTEST_PASS li gp, 165; j finish;
#define RVTEST_FAIL j finish;
#define RVTEST_DATA_BEGIN .align 4;
#define RVTEST_DATA_END
