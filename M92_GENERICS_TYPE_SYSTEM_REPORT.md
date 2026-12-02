# M92 Generics Type System Report

## Implemented Capabilities (`compiler/qyn_native.ydv`)
- **Generic Functions:** `process name<T1 [: bound], T2 [: bound]>(...) -> RetType`
- **Generic Records & Variants:** `record Box<T> { ... }`, `record Pair<K, V> { ... }`, `variant Option<T> { ... }`, `variant Result<T, E> { ... }`
- **Type Inference & Explicit Instantiation:** Both `id<int64>(42)` and inferred `id(42)` / `add_num(10, 20)` resolve and monomorphize to specialized x86-64 machine code.
- **Constraints:** `numeric` (`int64`, `float64`), `comparable` (`int64`, `float64`, `text`), `any`.
- **Compile-Time Rejections Verified:**
  - Wrong generic arity (`id<int64, text>(1)`) -> `code=5`
  - Numeric constraint violation (`add_num<text>("a", "b")`) -> `code=10`
  - Inferred type mismatch (`same(10, "hi")`) -> `code=10`
  - Explicit type arg mismatch (`id<int64>("hello")`) -> `code=10`
  - Duplicate generic type parameter (`<T, T>`) -> `code=2`
- **Nested Generic Records:** Fixed contiguous field allocation in `qyn_parse_record_body_at` so `Set<T> { inner -> Map<T, int64> }` and `Box<Box<int64>>` allocate fields cleanly without interleaving.
