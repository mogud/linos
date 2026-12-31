# Lin Compiler Issues & Gaps Log

> Tracks compiler bugs, missing bare-metal runtime stubs, inline-asm gaps, and ergonomics limits discovered while building **LinOS** (100% pure Lin).
> Intended to be handed back to the Lin compiler repository for clean upstream fixes — LinOS avoids modifying Lin compiler source directly.
> Keep all paths **repo-relative** (no local absolute paths).

**Baseline compiler**: Lin `0.23.0-dev` (pre-`0.23.0-beta.2`)

---

## Summary Table

| ID | Severity | Category | Status | Summary |
|---|---|---|---|---|
| `LIN-001` | High | Bug (Codegen/Lowering) | Open | Bare `if let f = cb` on `?CFunc[...]` compiles cleanly but silently skips body |
| `LIN-002` | High | Bare Runtime Gap | Open | `--bare` emits calls to missing `lin_list_check_bounds` and `lin_str_byte_at` |
| `LIN-003` | Medium | Inline Asm Gap | Open | `x86_64` `asm { ... }` lacks `call reg`, `jmp reg`, and `lea reg, [rip + disp]` |
| `LIN-004` | Low | Frontend / Ergonomics | Open | `&s.arrField[i]` fails with `SEM010: target is not an addressable lvalue` |
| `LIN-005` | Medium | Inline Asm Gap | Open | `x86_64` `asm { ... }` lacks `fxsave64` / `fxrstor64` mnemonics |

---

## `LIN-001` — Bare `if let f = cb` on `?CFunc[...]` compiles without error but silently skips body

- **Severity**: High (silent wrong control flow — compiles cleanly instead of rejecting or unwrapping!)
- **Found in**: M1 (`kernel/loader/loader.lin`, `LoaderLoadEtRel`)
- **Affected targets**: All targets (reproduced with `lin run` on `x86_64-windows` and `lin test` on `kernel/loader`)
- **Symptom**:
  - For `?I64`, bare `if let x = opt { return x }` is properly rejected with `error[SEM011]: return type mismatch: expected I64, got Option__I64`.
  - For `?CFunc[...]`, **bare `if let f = cb { res = f(v) }` (without `.Some(...)`)** compiles with 0 errors and accepts `f(v)` as a call, **yet silently skips the body at runtime** (returns `-1` instead of `42`).
  - Explicit `if let .Some(f) = cb` and `match cb { .Some(f) => ... .None => {} }` both work correctly (`42`).
- **Minimal repro (verified: prints `bare_cfunc=-1` and `some_cfunc=42`)**:
  ```lin
  import core.ffi { CFunc }

  fun Helper(x: I64) -> I64 { x + 1 }

  fun WithBareIfLet(cb: ?CFunc[(I64) -> I64], v: I64) -> I64 {
      var res: I64 = -1
      if let f = cb {
          res = f(v) // BUG: compiles cleanly, silently skipped at runtime!
      }
      res
  }

  fun WithSomeIfLet(cb: ?CFunc[(I64) -> I64], v: I64) -> I64 {
      var res: I64 = -1
      if let .Some(f) = cb {
          res = f(v) // OK: executes and returns 42
      }
      res
  }

  pub fun Main() {
      let cb: ?CFunc[(I64) -> I64] = .Some(CFunc.Of(Helper))
      Println("bare_cfunc=" + WithBareIfLet(cb, 41).ToString()) // -1
      Println("some_cfunc=" + WithSomeIfLet(cb, 41).ToString()) // 42
  }
  ```
- **Current workaround in LinOS**: Always write explicit `if let .Some(f) = cb` or `match cb { .Some(f) => ... .None => {} }` (`kernel/loader/loader.lin`).
- **Suggested upstream fix**: In `if let` semantic checking & lowering, either reject bare `if let f = cb` on `?CFunc[...]` consistently with `?I64` (`SEM011` / diagnostic suggesting `.Some(f)`), or fix the runtime tag check if bare `if let` is intended to unwrap `?CFunc` (currently typechecker unwraps it while codegen checks a non-matching tag!).

---

## `LIN-002` — `--bare` emits unresolved `lin_list_check_bounds` and `lin_str_byte_at`

- **Severity**: High (blocks idiomatic bare-metal and `--bare --static` code)
- **Found in**: M1 (`kernel/boot/serial.lin`, `kernel/boot/uefi.lin`, `kernel/main.lin`, `user/pal/src/pal.lin`)
- **Affected targets**: `x86_64-uefi --bare`, `x86_64-none --bare --static` (likely other `--bare` targets too)
- **Symptom**:
  1. Dynamic indexing on `Array[T, N]` or `Slice[T]` emits `call lin_list_check_bounds` (e.g. `compiler/backend/x64/x64_lower.lin`), which is absent in `--bare` builds → `error[BE001]: native_x64: unresolved symbol lin_list_check_bounds`.
  2. Calling `String.ByteAt(i)` in `--bare` mode emits `call lin_str_byte_at` → `error[BE001]: native_x64: unresolved symbol lin_str_byte_at`.
- **Current workaround in LinOS**:
  1. `kernel/main.lin:46-51` manually provides `@Export("lin_list_check_bounds") pub fun LinListCheckBounds(idx: I64, len: I64)` forwarding to `KernelPanic`.
  2. `user/pal` (`--bare --static`) avoids dynamic slice/array indexing altogether to keep 0 undefined symbols.
  3. All bare code uses `s.Bytes()[i]` instead of `s.ByteAt(i)`.
- **Suggested upstream fix**:
  1. Emit a built-in `lin_list_check_bounds` trap stub in bare/bare-static mode (matching `__lin_nat_panic_div0` / `__lin_nat_panic_mod0`: call `@PanicHandler` if present, then `ud2` / trap).
  2. Lower `String.ByteAt(i)` in `--bare` mode inline (bounds check + byte load) or unify with `s.Bytes()[i]` without requiring an external `lin_str_byte_at` symbol.

---

## `LIN-003` — `x86_64` inline `asm` lacks `call reg`, `jmp reg`, and `lea reg, [rip + disp]`

- **Severity**: Medium (forces raw `.byte` sequences for low-level trampolines)
- **Found in**: M1 (`kernel/arch/syscall.lin:423`, `kernel/arch/gdt.lin:44`)
- **Affected targets**: `x86_64-none`, `x86_64-uefi`
- **Symptom**: In over 9,000 lines of pure-Lin OS code, only 2 places had to fall back to raw `.byte`:
  1. `call rax` inside `@Naked SyscallEntry` → currently `.byte 0xFF, 0xD0` (`kernel/arch/syscall.lin:423`).
  2. `lea rax, [rip + 3]` for `retfq` CS reload after `lgdt` → currently `.byte 0x48, 0x8D, 0x05, 0x03, 0x00, 0x00, 0x00` (`kernel/arch/gdt.lin:44`).
- **Current workaround in LinOS**: Two raw `.byte` instructions inside `unsafe { asm { ... } }`.
- **Suggested upstream fix**: Add `call reg` (`FF /2`), `jmp reg` (`FF /4`), and optionally `lea reg, [rip ± disp32]` (`48 8D /r`) to the `x86_64` inline assembler table (with unit tests).

---

## `LIN-004` — `&s.arrField[i]` rejected with `SEM010`

- **Severity**: Low (ergonomics)
- **Found in**: M1 (`kernel/main.lin:132`)
- **Affected targets**: All targets
- **Symptom**: Taking the address of an element inside a fixed `Array[T, N]` field of a struct (e.g., `&gBootInfo.apps[i]` or `&gBootInfo.apps[0]`) produces `error[SEM010]: target is not an addressable lvalue`.
- **Current workaround in LinOS**: Compute the base pointer manually with `((&gBootInfo as *U8) + OffsetOf[abi.BootInfo]("apps")) as *abi.BootAppBlob` (`kernel/main.lin:132`).
- **Suggested upstream fix**: Allow taking `&` on addressable fixed-array field elements (`&s.arr[i]` and `&(*ptr).arr[i]`) inside `unsafe` contexts.

---

## `LIN-005` — `x86_64` inline `asm` lacks `fxsave64` / `fxrstor64`

- **Severity**: Medium (forces raw `.byte` sequences for Ring 3 SSE context switching)
- **Found in**: M3 (`kernel/proc/proc.lin` thread context switch planning)
- **Affected targets**: `x86_64-none`, `x86_64-uefi`
- **Symptom**: `fxsave64 [rax]` and `fxrstor64 [rax]` are not in the `x86_64` inline assembler mnemonic table (even though `mfence`/`sfence`/`lfence` under `0x0F 0xAE` are supported).
- **Current workaround in LinOS**: Emit raw `.byte 0x48, 0x0F, 0xAE, 0x00` (`fxsave64 [rax]`) and `.byte 0x48, 0x0F, 0xAE, 0x08` (`fxrstor64 [rax]`) on 16-byte-aligned 512-byte FXSAVE buffers.
- **Suggested upstream fix**: Add `fxsave [base ± imm]`, `fxrstor [base ± imm]`, `fxsave64 [base ± imm]`, and `fxrstor64 [base ± imm]` to `x86_64` inline asm.

---

## Template for Future Issues (`LIN-006+`)

```markdown
## `LIN-00X` — <Short Title>

- **Severity**: High | Medium | Low
- **Found in**: M<n> (`relative/path/to/file.lin:<line>`)
- **Affected targets**: `<target flags>`
- **Symptom**: <Exact error code / observed behavior>
- **Minimal repro**:
  ```lin
  // smallest reproducing snippet
  ```
- **Current workaround in LinOS**: <How we worked around it without modifying Lin>
- **Suggested upstream fix**: <Actionable direction for the Lin compiler>
```
