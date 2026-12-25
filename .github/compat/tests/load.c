#include <dispatch/dispatch.h>

void notchone_run_tests(void);
static void run(void *unused) { notchone_run_tests(); }

// Once the app's run loop turns, so it's as far along as when Xcode starts the tests.
__attribute__((constructor)) static void load(void) {
    dispatch_async_f(dispatch_get_main_queue(), 0, run);
}
