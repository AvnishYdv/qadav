# M92 Native Collections & Memory Report

## Implemented Native Generic Collections
- **`Vec<T>` (`stdlib/vec.ydv`):** Dynamic growable vector backed by native `array<T>` with `vec_new`, `vec_push`, `vec_len`, `vec_get`, `vec_get_opt`, `vec_set`, `vec_pop -> Option<T>`, `vec_clear`.
- **`Map<K, V>` & `TextMap<V>` (`stdlib/map.ydv`):** Open-addressing hash map with linear probing, tombstone deletion (`state=2`), load-factor >70% automatic rehashing, and FNV-1a byte hashing + content equality for `TextMap<V>`.
- **`Set<T>` (`stdlib/set.ydv`):** Generic set built on `Map<T, int64>` with `set_new`, `set_add`, `set_has`, `set_remove`, `set_len`.
- **`Option<T>` & `Result<T, E>` (`stdlib/option.ydv`, `stdlib/result.ydv`):** Algebraic sum types with `opt_is_some`, `opt_is_none`, `opt_unwrap_or`, `res_is_ok`, `res_is_err`, `res_unwrap_or`.

## Stress Verification
- `M92-3` in `scripts/test_m92_language.ps1` verified `500`-element `Vec<int64>` push + `for-in` break/continue + `200`-entry `Map<int64, int64>` multi-rehash + tombstone removal (`compile=0`, `run=0`).
