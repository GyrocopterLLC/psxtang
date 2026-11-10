// FreeRTOS support for the psxtang firmware: hooks, fatal error reports, thread-safe malloc, the
// machine timer rate, and the "tasks" console report.

#include <stdio.h>
#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>
#include <errno.h>
#include "FreeRTOS.h"
#include "task.h"
#include "platform.h"
#include "delay_util.h"
#include "rtos_glue.h"

// ---------------------------------------------------------------------------------------------
// Fatal errors: print what happened and stop (interrupts off, so nothing else runs)

static void halt(void)
{
    clear_csr(NDS_MSTATUS, MSTATUS_MIE);
    for (;;) { }
}

void vAssertCalled(const char* file, unsigned long line)
{
    clear_csr(NDS_MSTATUS, MSTATUS_MIE);
    printf("\nFreeRTOS assert failed: %s line %lu\n", file, line);
    halt();
}

void vApplicationStackOverflowHook(TaskHandle_t task, char* name)
{
    (void)task;
    clear_csr(NDS_MSTATUS, MSTATUS_MIE);
    printf("\nFreeRTOS: task \"%s\" overflowed its stack\n", name);
    halt();
}

void vApplicationMallocFailedHook(void)
{
    clear_csr(NDS_MSTATUS, MSTATUS_MIE);
    printf("\nFreeRTOS: out of heap (configTOTAL_HEAP_SIZE)\n");
    halt();
}

// Called by portasm.S for an exception (or an interrupt it does not handle) once the scheduler
// runs; before that the BSP's trap_entry reports traps.
void vPortTrapPanic(uint32_t mcause, uint32_t mepc, uint32_t mtval)
{
    static const char* const names[] = {
        "instruction address misaligned", "instruction access fault", "illegal instruction",
        "breakpoint", "load address misaligned", "load access fault", "store address misaligned",
        "store access fault", "ecall from U-mode", "ecall from S-mode", "?", "ecall from M-mode",
        "instruction page fault", "load page fault", "?", "store page fault" };
    const char* task = (xTaskGetSchedulerState() != taskSCHEDULER_NOT_STARTED)
                       ? pcTaskGetName(NULL) : "(none)";
    unsigned code = mcause & 0xFFFu;
    printf("\n*** trap in task \"%s\": mcause %08X (%s), mepc %08X, mtval %08X\n", task,
           (unsigned)mcause, (mcause & 0x80000000u) ? "interrupt" : (code < 16 ? names[code] : "?"),
           (unsigned)mepc, (unsigned)mtval);
    halt();
}

// ---------------------------------------------------------------------------------------------
// newlib's malloc from several tasks. This newlib-nano never calls __malloc_lock, so the linker
// wraps the allocator entry points (Makefile LIBS: -Wl,--wrap=malloc,...) and these hold the
// scheduler while newlib's allocator runs. Not for use in interrupt handlers.

// newlib's heap grows from _end. libgloss's _sbrk refuses to pass the stack pointer, which in a
// task is inside its stack in .bss (below _end), so every malloc from a task would fail. This one
// stops at a fixed address instead: the main stack (top 0x0400_0000, used only before the
// scheduler starts) and the DATA_RESTORE_ADDR copy (0x03F0_0000) sit above it.
#define SBRK_LIMIT  0x03E00000u

void* _sbrk(ptrdiff_t incr)
{
    extern char _end;
    static char* heap_end;
    if (!heap_end) heap_end = &_end;
    if ((uintptr_t)(heap_end + incr) > SBRK_LIMIT) {
        errno = ENOMEM;
        return (void*)-1;
    }
    char* prev = heap_end;
    heap_end += incr;
    return prev;
}

void* __real_malloc(size_t size);
void  __real_free(void* p);
void* __real_calloc(size_t n, size_t size);
void* __real_realloc(void* p, size_t size);

static inline bool sched_started(void)
{
    return xTaskGetSchedulerState() != taskSCHEDULER_NOT_STARTED;
}

void* __wrap_malloc(size_t size)
{
    bool s = sched_started();
    if (s) vTaskSuspendAll();
    void* p = __real_malloc(size);
    if (s) (void)xTaskResumeAll();
    return p;
}

void __wrap_free(void* p)
{
    bool s = sched_started();
    if (s) vTaskSuspendAll();
    __real_free(p);
    if (s) (void)xTaskResumeAll();
}

void* __wrap_calloc(size_t n, size_t size)
{
    bool s = sched_started();
    if (s) vTaskSuspendAll();
    void* p = __real_calloc(n, size);
    if (s) (void)xTaskResumeAll();
    return p;
}

void* __wrap_realloc(void* p, size_t size)
{
    bool s = sched_started();
    if (s) vTaskSuspendAll();
    void* q = __real_realloc(p, size);
    if (s) (void)xTaskResumeAll();
    return q;
}

// ---------------------------------------------------------------------------------------------
// Machine timer (PLMT mtime) rate: count it against the CPU cycle counter (CPUFREQ) for 20 ms.
// It is not the CPU clock: on hardware it runs at 50 MHz (the bus clock, not top.sv's RTC_CLK).

static uint64_t read_mtime(void)
{
    uint32_t hi, lo;
    do {
        hi = AE350_PLMT->MTIME[1];
        lo = AE350_PLMT->MTIME[0];
    } while (hi != AE350_PLMT->MTIME[1]);
    return ((uint64_t)hi << 32) | lo;
}

uint32_t rtos_measure_timer_hz(void)
{
    uint64_t t0 = read_mtime(), c0 = rdmcycle();
    mcycle_delay(CPUFREQ / 50u);    // 20 ms
    uint64_t t1 = read_mtime(), c1 = rdmcycle();
    uint64_t ticks = t1 - t0, cycles = c1 - c0;
    if (cycles == 0) return 0;
    uint32_t hz = (uint32_t)((ticks * (uint64_t)CPUFREQ) / cycles);
    // round to 100 kHz: the clock comes from a PLL (50 MHz measured on hardware, 2026-11-09), and
    // a 20 ms window is only good to a few kHz
    return ((hz + 50000u) / 100000u) * 100000u;
}

// ---------------------------------------------------------------------------------------------

void rtos_print_tasks(void)
{
    static char list[64 * 12];
    vTaskList(list);
    printf("name          state  prio  stack free (words)  #\n%s", list);
    printf("(state: X running, R ready, B blocked, S suspended, D deleted)\n");
    printf("FreeRTOS heap: %u bytes free, lowest ever %u of %u\n", (unsigned)xPortGetFreeHeapSize(),
           (unsigned)xPortGetMinimumEverFreeHeapSize(), (unsigned)configTOTAL_HEAP_SIZE);
}
