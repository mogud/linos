# LinOS ABI & Cross-Module Contract (v0.1 / M1)

> **Single Source of Truth** for all LinOS kernel modules, userland PAL (`PAL.A`), and Ring 3 apps (`HELLO.A`, `FAULT.A`).
> Shared `@ReprC` definitions live in [`kernel/abi/types.lin`](../kernel/abi/types.lin).

---

## 1. Directory Ownership Boundaries

| Owner | Exclusive Directories / Files |
|---|---|
| **Coordinator** | `kernel/main.lin`, `kernel/lin.toml`, `kernel/abi/`, `kernel/boot/`, `docs/`, `justfile`, `.gitignore` |
| **`arch-mm`** | `kernel/arch/`, `kernel/mm/`, `kernel/proc/` |
| **`gfx-wm`** | M1: `kernel/gfx/`, `kernel/wm/`, `kernel/drivers/input/`, `kernel/drivers/timer/`; M2: `kernel/drivers/pci/`, `kernel/drivers/virtio/`, `kernel/fs/` |
| **`loader-pal`** | M1: `kernel/loader/`, `user/pal/`, `apps/hello/`, `apps/fault_test/`; M2: `tools/mkfat32/`, `apps/fs_test/`, `apps/proc_test/` |
| **`verifier`** | Read-only across all paths |

**Hard rule**: No worker may edit files outside its assigned directories. Cross-subsystem calls go through `kernel/abi/types.lin` (`KernelHooks` function pointers) wired in `kernel/main.lin`.

### Wave 2 (M2) Extensions
- **FS / Process ABI constants** (`kernel/abi/types.lin`): `LIN_PAL_FS_{READ,WRITE,CREATE,TRUNC,APPEND}`, `LIN_PAL_FS_KIND_{FILE,DIR,SYMLINK,OTHER}`, `LIN_PAL_SEEK_{SET,CUR,END}`, `LIN_PAL_STDIO_{INHERIT,PIPED,NULL}` + shift/mask constants.
- **`DiskBlockOps`**: `{ ctx, totalSectors, readSectors, writeSectors }` bridges `kernel/drivers/virtio` and `kernel/fs/fat32.lin` with zero cross-dependency.
- **`KernelHooks` Wave 2 fields**: `fsOpen`, `fsRead`, `fsWrite`, `fsClose`, `fsStat`, `fsReaddir`, `fsMkdir`, `fsRemove`, `fsRename`, `fsSeek`, `fsSync`, and `loadAppFromPath(path, pathLen, outPhys, outPages, outInitRip, outEntryRip, outShutdownRip) -> I32`.
- **Virtual pipe handles**: handles `>= 10000` are reserved by `kernel/proc` for anonymous stdio pipes; FAT32 handles are strictly `< 10000`.
- **PAL coverage**: M2 lights up `pal_fs` (11 syscalls: `10..20`) and `pal_process` (9 syscalls: `21..29`), reaching **30 / 47** `lin_pal_*` + **6** `os_win_*` syscalls.

### Wave 3 (M3) Extensions
- **Main user stack** expanded to **4 MiB** (`USER_STACK_LOW = 0x0000_0080_7FC0_0000`, `USER_STACK_TOP = 0x0000_0080_8000_0000`, guard page `0x0000_0080_7FBF_F000`) to accommodate `lin` compiler recursion.
- **Worker thread stacks**: `USER_THREAD_STACK_TOP = 0x0000_0080_7F00_0000`, `USER_THREAD_STACK_STRIDE = 0x0020_0000` (1 MiB mapped + 1 MiB guard per worker thread, up to 64 threads).
- **PAL coverage**: M3 lights up `pal_threads` (7 syscalls: `30..36` — `thread_spawn`, `thread_join`, `cpu_count`, `futex_wait`, `futex_wake`, `tls_get`, `tls_set`), reaching **37 / 47** `lin_pal_*` + **6** `os_win_*` syscalls.
- **Wave 3 ownership**:
  - `arch-mm`: `kernel/arch/`, `kernel/mm/`, `kernel/proc/`
  - `loader-pal`: `kernel/loader/`, `apps/thread_test/`, `tools/mkfat32/`
  - `rv32-scope`: in-place changes in `rv32` and `scope` repositories
  - `gfx-wm` (Wave 3 integrator): merges approved branches, wires `kernel/main.lin` & `justfile`, runs QEMU M3 acceptance verification.

### Wave 4 (M4) Extensions — Full 47/47 PAL
- **PAL Net types & constants** (`kernel/abi/types.lin`): `LIN_PAL_AF_*`, `LIN_PAL_NET_*`, `LIN_PAL_SOCKOPT_*`, `LIN_PAL_POLL_*`, `LinPalAddr` (20B), `LinPalPollItem` (16B), `NetDeviceOps`.
- **`KernelHooks` Wave 4 fields**: `netOpen`, `netBindListen`, `netAccept`, `netConnect`, `netRecv`, `netSend`, `netSetopt`, `netGetaddr`, `netClose`, `netPoll`, `netTick`.
- **PAL coverage**: M4 lights up `pal_net` (10 syscalls: `37..46`), completing **47 / 47** `lin_pal_*` + **6** `os_win_*` syscalls.
- **Wave 4 ownership**:
  - `loader-pal` (`wt/net-stack`): `kernel/drivers/pci/`, `kernel/drivers/virtio/`, `kernel/net/`
  - `arch-mm` (`wt/arch-mm`): `kernel/arch/`, `kernel/mm/`, `kernel/proc/`
  - `browser-cli` (`wt/browser-cli`): `apps/net_test/`, `apps/browser/`, `apps/fetch/`
  - `gfx-wm` (Wave 4 integrator): merges approved branches, wires `kernel/main.lin` & `justfile`, runs QEMU M4 HTTPS/browser verification.

---

## 2. Virtual Memory Layout (4-Level x86_64 Paging)

| Virtual Range | PML4 Index | Flags | Purpose |
|---|---:|---|---|
| `0x0000_0000_0000_0000 .. 0x0000_0000_0000_0FFF` | 0 | `P=0` | Unmapped NULL guard page (Ring 0 & Ring 3 `#PF` on null deref) |
| `0x0000_0000_0000_1000 .. max(4 GiB, fbEnd)` | 0 | `P|W`, `U=0` | Kernel identity map (4 KiB pages for `0..2 MiB`, 2 MiB huge pages above `2 MiB`). Shared into every process `CR3`. Supervisor-only! |
| `0x0000_0080_0040_0000` (`USER_APP_BASE`) | 1 | `P|U|[W]` | Per-process loaded `ET_REL` app (`.text`, `.rodata`, `.data`) |
| `0x0000_0080_1000_0000` (`USER_HEAP_BASE`) | 1 | `P|U|W` | Per-process heap growing upward via `lin_pal_alloc_pages` |
| `0x0000_0080_7000_0000` (`USER_PAL_BASE`) | 1 | `P|U|[W]` | Shared `PAL.A` syscall trampoline image mapped in every process `CR3` |
| `0x0000_0080_7FBF_F000 .. 0x0000_0080_7FBF_FFFF` | 1 | `P=0` | Unmapped main user stack guard page |
| `0x0000_0080_7FC0_0000 .. 0x0000_0080_8000_0000` | 1 | `P|U|W` | 4 MiB main user stack (`USER_STACK_LOW` .. `USER_STACK_TOP`). Entry `RSP = USER_STACK_TOP - 8` (or 16B-aligned frame). |

- Page size: `4096` bytes (`PAGE_SIZE = 4096u64`).
- `fbEnd` must be rounded up to at least 2 MiB boundary and mapped into `PML4[0]` (supervisor-only).
- Note: Kernel code runs in `x86_64-uefi` (Win64 ABI) and is identity-mapped in `PML4[0]`. User code runs in `x86_64-custom` / `x86_64-none` (SysV64 ABI) in `PML4[1]`.

---

## 3. GDT, TSS, Interrupts & SYSCALL MSRs

### GDT Layout (64-bit, 8-byte descriptors except TSS = 16 bytes)
| Offset | Selector | Entry |
|---|---|---|
| `0x00` | `0x00` | Null descriptor |
| `0x08` | `0x08` (`KERNEL_CS`) | 64-bit Code, DPL=0 (`0x00AF9A000000FFFF`) |
| `0x10` | `0x10` (`KERNEL_DS`) | Data, DPL=0 (`0x00CF92000000FFFF`) |
| `0x18` | `0x1B` (`USER_DS`) | Data, DPL=3 (`0x00CFF2000000FFFF`) |
| `0x20` | `0x23` (`USER_CS`) | 64-bit Code, DPL=3 (`0x00AFFA000000FFFF`) |
| `0x28` | `0x28` (`TSS_SEL`) | 64-bit TSS descriptor (16 bytes, spans `0x28..0x37`) |

### SYSCALL / SYSRET MSRs
- `IA32_EFER` (`0xC0000080`): set `SCE` (bit 0).
- `IA32_STAR` (`0xC0000081`): `((0x0010u64) << 48) | ((0x0008u64) << 32)` -> `SYSCALL` loads `CS=0x08, SS=0x10`; `SYSRETQ` loads `SS=0x1B (0x10+8|3), CS=0x23 (0x10+16|3)`.
- `IA32_LSTAR` (`0xC0000082`): virtual address of `@Naked SyscallEntry`.
- `IA32_FMASK` (`0xC0000084`): `0x700` (clears `IF`, `DF`, `TF` on `SYSCALL` entry).
- `IA32_KERNEL_GS_BASE` (`0xC0000102`): points to `PerCpu` struct (swapped into `GS` by `swapgs` on entry/exit):
  - `gs:[0]` (`+0`): `kernelRsp: U64` (top of current task's kernel syscall stack)
  - `gs:[8]` (`+8`): `userRspScratch: U64` (saved user `RSP` during syscall)
  - `gs:[16]` (`+16`): `syscallDispatchAddr: U64` (address of `@Export("linos_syscall_dispatch", abi: "sysv64")`)
  - `gs:[24]` (`+24`): `currentPid: U64`

### PIC8259 Remapping
- Master PIC remapped to vectors `0x20..0x27` (IRQ0 timer = `32`, IRQ1 keyboard = `33`, IRQ2 cascade = `34`).
- Slave PIC remapped to vectors `0x28..0x2F` (IRQ12 mouse = `44`).

### CPU Exception Vectors
- `0..31`: CPU exceptions; specifically `13` (`#GP`, error code) and `14` (`#PF`, error code) use `@Interrupt("GP")` and `@Interrupt("PF")`.
- On Ring 3 fault (`(frame[1] & 3) == 3`), the handler records `faultVec`, `faultErr`, `faultRip`, `faultCr2` on the current process, terminates the faulting process, and resumes the saved kernel context cleanly without crashing or rebooting the kernel.

---

## 4. SYSCALL Calling Convention & Number Table

### Register Convention (User `syscall` -> `SyscallEntry` -> `linos_syscall_dispatch`)
- `RAX` = syscall number
- Arguments: `RDI=a0`, `RSI=a1`, `RDX=a2`, `R10=a3`, `R8=a4`, `R9=a5`
- Return value: `RAX` (signed `I64` or pointer/handle; negative values are `LIN_PAL_ERR_*`)
- Clobbered by `syscall` hardware: `RCX` (saved `RIP`), `R11` (saved `RFLAGS`)

### Syscall Frame Layout passed as `rdi = *SyscallFrame` to `linos_syscall_dispatch`
```lin
@ReprC
pub struct SyscallFrame {
    pub r15: U64         // +0
    pub r14: U64         // +8
    pub r13: U64         // +16
    pub r12: U64         // +24
    pub rbp: U64         // +32
    pub rbx: U64         // +40
    pub r9: U64          // +48  (a5)
    pub r8: U64          // +56  (a4)
    pub r10: U64         // +64  (a3)
    pub rdx: U64         // +72  (a2)
    pub rsi: U64         // +80  (a1)
    pub rdi: U64         // +88  (a0)
    pub rax: U64         // +96  (syscall nr / return value)
    pub userRip: U64     // +104 (saved RCX)
    pub userRflags: U64  // +112 (saved R11)
    pub userRsp: U64     // +120 (saved gs:[8])
}
```

### Syscall Numbers (47 `lin_pal_*` + 6 `os_win_*`)

#### Tier 0 PAL (`0..9` — Implemented in M1)
| Nr | Symbol | Signature |
|---:|---|---|
| 0 | `lin_pal_alloc_pages` | `(bytes: USize, align: USize) -> *CVoid` |
| 1 | `lin_pal_free_pages` | `(ptr: *CVoid, bytes: USize) -> Unit` |
| 2 | `lin_pal_write` | `(stream: I32, data: *U8, len: USize) -> I64` |
| 3 | `lin_pal_exit` | `(code: I32) -> Unit` (noreturn) |
| 4 | `lin_pal_abort` | `() -> Unit` (noreturn) |
| 5 | `lin_pal_clock_ns` | `(kind: I32) -> I64` |
| 6 | `lin_pal_random_bytes` | `(dst: *U8, len: USize) -> I32` |
| 7 | `lin_pal_stack_bounds` | `(outLow: *U64, outHigh: *U64) -> I32` |
| 8 | `lin_pal_yield` | `() -> Unit` |
| 9 | `lin_pal_sleep_ns` | `(ns: I64) -> Unit` |

#### Tier 1 FS PAL (`10..20` — Returns `LIN_PAL_ERR_UNSUPPORTED` in M1)
| Nr | Symbol |
|---:|---|
| 10 | `lin_pal_fs_open(path, path_len, flags)` |
| 11 | `lin_pal_fs_read(handle, dst, cap)` |
| 12 | `lin_pal_fs_write(handle, src, len)` |
| 13 | `lin_pal_fs_close(handle)` |
| 14 | `lin_pal_fs_stat(path, path_len, follow_links, out_size, out_kind)` |
| 15 | `lin_pal_fs_readdir(path, path_len, buf, buf_cap)` |
| 16 | `lin_pal_fs_mkdir(path, path_len)` |
| 17 | `lin_pal_fs_remove(path, path_len)` |
| 18 | `lin_pal_fs_rename(from, from_len, to, to_len)` |
| 19 | `lin_pal_fs_seek(handle, offset, whence)` |
| 20 | `lin_pal_fs_sync(handle)` |

#### Tier 1 Process PAL (`21..29` — Returns `LIN_PAL_ERR_UNSUPPORTED` in M1)
| Nr | Symbol |
|---:|---|
| 21 | `lin_pal_proc_args(buf, cap)` |
| 22 | `lin_pal_proc_env(key, key_len, dst, cap)` |
| 23 | `lin_pal_proc_getcwd(dst, cap)` |
| 24 | `lin_pal_proc_chdir(path, path_len)` |
| 25 | `lin_pal_proc_setenv(key, key_len, val, val_len)` |
| 26 | `lin_pal_proc_read_stdin(dst, cap)` |
| 27 | `lin_pal_proc_spawn(args: *ProcSpawnArgs)` (packs the 8 C args into `ProcSpawnArgs`) |
| 28 | `lin_pal_proc_wait(handle, nonblock, out_exit_code)` |
| 29 | `lin_pal_proc_kill(handle)` |

#### Tier 1 Threads PAL (`30..36` — `cpu_count` returns `1`; others `LIN_PAL_ERR_UNSUPPORTED` in M1)
| Nr | Symbol |
|---:|---|
| 30 | `lin_pal_thread_spawn(entry, arg, stack_bytes)` |
| 31 | `lin_pal_thread_join(handle)` |
| 32 | `lin_pal_cpu_count()` |
| 33 | `lin_pal_futex_wait(addr, expected, timeout_ns)` |
| 34 | `lin_pal_futex_wake(addr, count)` |
| 35 | `lin_pal_tls_get(slot)` |
| 36 | `lin_pal_tls_set(slot, val)` |

#### Tier 1 Net PAL (`37..46` — Returns `LIN_PAL_ERR_UNSUPPORTED` in M1)
| Nr | Symbol |
|---:|---|
| 37 | `lin_pal_net_open(proto_flags)` |
| 38 | `lin_pal_net_bind_listen(sock, addr, backlog)` |
| 39 | `lin_pal_net_accept(listener, out_peer, timeout_ns)` |
| 40 | `lin_pal_net_connect(sock, addr, timeout_ns)` |
| 41 | `lin_pal_net_recv(sock, dst, cap, out_from, timeout_ns)` |
| 42 | `lin_pal_net_send(sock, src, len, to, timeout_ns)` |
| 43 | `lin_pal_net_setopt(sock, opt, val)` |
| 44 | `lin_pal_net_getaddr(sock, peer, out_addr)` |
| 45 | `lin_pal_net_close(sock)` |
| 46 | `lin_pal_net_poll(items, count, timeout_ns)` |

#### OS Window ABI (`64..69` — Implemented in M1)
| Nr | Symbol | Signature |
|---:|---|---|
| 64 | `os_win_create` | `(title: *U8, titleLen: USize, width: I32, height: I32) -> I64` (returns window handle `>= 1` or `< 0` on error) |
| 65 | `os_win_present_xrgb` | `(winId: I64, pixels: *U32, width: I32, height: I32, stridePixels: I32) -> I32` |
| 66 | `os_win_poll_event` | `(winId: I64, outEvent: *WinEvent) -> I32` (`1` if event dequeued, `0` if empty, `< 0` on error) |
| 67 | `os_win_set_title` | `(winId: I64, title: *U8, titleLen: USize) -> I32` |
| 68 | `os_win_destroy` | `(winId: I64) -> I32` |
| 69 | `os_win_get_screen_info` | `(outInfo: *ScreenInfo) -> I32` |

---

## 5. PAL Error Codes (Lin `runtime/pal/lin_pal.h`)

| Constant | Value |
|---|---:|
| `LIN_PAL_ERR_NOT_FOUND` | `-1` |
| `LIN_PAL_ERR_PERM` | `-2` |
| `LIN_PAL_ERR_EXISTS` | `-3` |
| `LIN_PAL_ERR_IS_DIR` | `-4` |
| `LIN_PAL_ERR_NOT_DIR` | `-5` |
| `LIN_PAL_ERR_NOT_EMPTY` | `-6` |
| `LIN_PAL_ERR_INVALID` | `-7` |
| `LIN_PAL_ERR_INTR` | `-8` |
| `LIN_PAL_ERR_OTHER` | `-9` |
| `LIN_PAL_ERR_PIPE` | `-10` |
| `LIN_PAL_ERR_UNSUPPORTED` | `-11` |
| `LIN_PAL_ERR_TIMED_OUT` | `-12` |
| `LIN_PAL_ERR_WOULD_BLOCK` | `-13` |
| `LIN_PAL_ERR_CONN_RESET` | `-14` |
| `LIN_PAL_ERR_CONN_REFUSED` | `-15` |
| `LIN_PAL_ERR_ADDR_IN_USE` | `-16` |

## 6. Event & Pixel Formats
- `fbFormat`: `0 = RGBX8888` (UEFI `PixelRedGreenBlueReserved8BitPerColor`), `1 = BGRX8888` (UEFI `PixelBlueGreenRedReserved8BitPerColor`, most common on QEMU/OVMF).
- `os_win_present_xrgb` source pixels are standard `0x00RRGGBB` (`XRGB8888`); compositor converts to `RGBX` or `BGRX` according to `fbFormat`.
- `WinEvent.kind`: `0 = None`, `1 = KeyDown`, `2 = KeyUp`, `3 = MouseMove`, `4 = MouseDown`, `5 = MouseUp`, `6 = Close`.

## 7. Pure-Lin Bare-Metal Conventions (Verified on `0.23.0-dev`)
- **Compiler**: Lin `0.23.0-beta.2+` (override with `LIN_BIN` / `LIN_SYSROOT` env vars when using a local dev build).
- **String byte iteration**: Use `s.Bytes()` (`Slice[U8]`) instead of `s.ByteAt(i)` (avoids `lin_str_byte_at` in `--bare` mode).
- **Bounds checks**: `kernel/main.lin` exports `@Export("lin_list_check_bounds")` for the kernel `.efi`. In `user/pal` (`--bare --static`), prefer raw pointer math or avoid dynamic slice/array indexing so `PAL.A` has zero external undefined symbols.
- **No `[val; N]` repeat syntax**: Use `Array.Zero()`, explicit literals, or `core.mem.Uninit[Array[T, N]]()`.
- **Global vars**: `unsafe var g: T = ...` always requires an initializer (`= mem.Uninit[T]()` or literal).
- **Inline asm**: Segment syntax MUST be canonical Intel `gs:[0]`, `gs:[8]`, `gs:[16]` (never `[gs:0]`). Indirect calls/jumps use `.byte 0xFF, 0xD0` (`call rax`) or `.byte 0xFF, 0xE0` (`jmp rax`).
- **ABI**: Kernel (`x86_64-uefi`) uses Win64 ABI by default; userland (`x86_64-custom` / `x86_64-none`) uses SysV64 ABI. Annotate `SYSCALL` dispatchers called from `@Naked SyscallEntry` with `@Export("...", abi: "sysv64")`.
- **Module tests in bare packages**: Put `*_test.lin` with `@file:When(BuildTarget.IS_TEST)` so `lin test` can import `std.testing` while `--bare` builds skip it.
- **Compiler issues log**: Record any Lin compiler bug, missing bare stub, or inline-asm gap in [`docs/lin-issues.md`](lin-issues.md) (repo-relative paths only) so it can be handed back upstream cleanly.

