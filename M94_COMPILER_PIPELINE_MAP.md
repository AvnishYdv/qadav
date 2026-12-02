# M94 Compiler Pipeline Map

```
Source (.ydv)
  │
  ▼  [--incremental] qyn_inc_check_cache (.qcache FNV-1a key) ──[HIT]──► Cached PE32+ (.exe) (49.72 ms med)
  │ [MISS / Cold]
  ▼
1. Lexer & Preprocessor (UTF-8, BOM/import resolution, 524,287 token capacity)
  │
  ▼
2. Parser, Typechecker & Borrow/Safety Pass
   - Generics + monomorphization + numeric/comparable bounds
   - Exhaustive match (code=21/22), stack-frame cap (code=18), mutable alias / borrow-lock (code=19)
   - --budget diagnostic output (locals, stack_B, loop_depth)
  │
  ▼
3. Unified Typed IR Pipeline (qyn_fn_ir_reset / alloc_vreg / emit / run_pipeline)
   - Per-function Typed IR lowering & --emit-ir
   - IR Verifier (code=23 on invalid IR; standalone ir_verify returns 0..6)
   - Constant Folding & 8-Pass Optimizer (qyn_ir.ydv: ConstFold, ConstProp, CopyProp, StrengthRed, CSE, CFG-Simp, DCE)
  │
  ▼
4. Linear-Scan Register Allocator (compiler/qyn_regalloc.ydv)
   - Physical GPRs 0..4 -> x86-64 hardware RBX, RSI, RDI, R12, R13
   - Spill slots reg >= 100 -> [rbp - (sp+1)*8]
  │
  ▼
5. Native x86-64 Codegen & PE32+ / COFF Serialization
   - Direct PE32+ executable emission (pe_write_standalone_exe / qyn_compile_source_to_pe_buf_ex)
   - Optional Multi-Object COFF .obj emission & linking (compiler/qyn_linker.ydv: coff_write_obj, coff_link_objects_to_pe)
   - Writes .qcache entry when --incremental is active
```
