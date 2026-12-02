# M92 Next Milestone Recommendation (M93)

1. **Dynamic PE `.text` Section Sizing (>512 KB):** `compiler/qyn_native.ydv` currently uses a fixed `524,288`-byte `.text` section (`530,944`-byte PE). Supporting dynamic `.text` section sizing (`1 MB` / `2 MB`) will ensure unlimited headroom for larger self-hosted compiler modules and applications.
2. **Generic Trait / Interface Dispatch & Closures:** Extend M92's monomorphized generics with user-defined trait contracts and first-class closures/lambdas (`|x| -> ...`) for functional `map`/`filter`/`fold` over `Vec<T>` and `Option<T>`.
3. **Iterated Collection Mutation Guard:** Add a compile-time borrow-lock check preventing `arr_push`/`vec_push` on a collection while it is actively borrowed by an enclosing `for ... in ...` loop.
