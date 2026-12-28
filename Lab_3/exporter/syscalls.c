#include <uapi/linux/ptrace.h>

// Индекс 0 — execve, индекс 1 — openat. Карта хранится в ядре.
BPF_ARRAY(syscall_counts, u64, 2);

static __always_inline int count(u32 key)
{
    u64 *value = syscall_counts.lookup(&key);
    if (value)
        __sync_fetch_and_add(value, 1);
    return 0;
}

int on_execve(void *ctx)
{
    return count(0);
}

int on_openat(void *ctx)
{
    return count(1);
}
