/* M0 Linux-toolchain smoke only. Not part of the kernel or BusyBox. */
#include <unistd.h>

int main(void) {
  static const char msg[] = "linux hello\n";
  (void)write(1, msg, sizeof(msg) - 1);
  return 0;
}
