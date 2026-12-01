# Qadav (.ydv) Programming Language Exercises — M88-P17

## Beginner Exercises
1. **Sum & Factorial:** Write a `process fact(int64 n) -> int64` using `cycle` and verify `fact(6) == 720`.
2. **Const Safety:** Declare `const int64 cap ↦ 100 ·` and verify that attempting `cap ← 200 ·` fails at compile time with `code=17`.

## Intermediate Exercises
3. **Record Geometry:** Define `record Pt ⟦ x ↦ int64 · y ↦ int64 · ⟧` and compute squared Euclidean distance `dx*dx + dy*dy`.
4. **Move Ownership:** Transfer a binding via `move buf` and verify that a subsequent read is rejected at compile time (`code=16`).

## Advanced Exercises
5. **FNV-1a Integrity:** Implement a 64-bit FNV-1a checksum over a byte buffer using `pe_get_byte` and verify 1-byte tamper detection.
6. **Native DLL Export:** Mark two functions with `export process` and compile with `bin/qyn_native.exe <src.ydv> --dll -o lib.dll`, then call them from Python `ctypes`.

## Compiler & Runtime Exercises
7. **Compile-Time Budget Audit:** Compile a multi-function program with `--budget` (`.\bin\qyn_native.exe src.ydv --budget -o out.exe`) and inspect `locals`, `stack_B`, and `loop_depth` for each `process`.
8. **Four-Stage Bootstrap:** Run `Stage 1 -> Stage 2 -> Stage 3 -> Stage 4` on `compiler/qyn_native.ydv` and verify `SHA256(Stage3) == SHA256(Stage4)`.

## AI & QNMF Exercises
9. **Multi-Seed Ablation:** Run `examples/p16_qnmf_ablation.ydv` across seeds `{42, 123, 999, 2026, 7777}` and explain why `C1_classic == C2_H16` (`44/80`) while `C3_QISA == 80/80`.
10. **Held-Out Generalization:** Run `examples/p17/p17_qnmf_generalization.ydv` and analyze why high shared bias (`0.70`) + noise (`0.55`) collapses cosine routing (`60/160`).

---

## Solutions (Selected Reference Snippets)
- **Ex 1:** `int64 r ↦ 1 · int64 i ↦ 2 · cycle i ≼ n ⟦ r ← r ⊗ i · i ← i ⊕ 1 · ⟧ yield r ·`
- **Ex 6:** `.\bin\qyn_native.exe examples\p16_qadav_lib.ydv --dll -o TMP\p16_interop\qadav_math.dll`
- **Ex 7:** `.\bin\qyn_native.exe examples\p17\p17_hello_calc.ydv --budget -o TMP\calc.exe`
