# Qadav (.ydv) — Existing 25-Patent Implementation Matrix

**Honest Audit Status:** **14 Verified (dedicated `.ydv` impl + pos/neg test)**, **11 Partial (documented specs in `docs/`; implemented via shared/proxy primitives, stubbed KAT, or compiler/CI invariants rather than full standalone feature/crypto tests)**, **0 Docs-Only**.  
Every row below reflects the actual `.ydv` source and test evidence in this repository (note: `tests/test_25_patents_full.ydv` prints `25/25`, where the 11 Partial rows exercise proxy/witness/stub checks as disclosed below).

**Note:** This matrix tracks the **25 existing defensive/patent-pending inventions** in [docs/PATENTS.md](PATENTS.md). They are strictly separate from M105's computational innovations ([M105_IMPLEMENTATION_MATRIX.md](../M105_IMPLEMENTATION_MATRIX.md)).

| # | Patent Title (`docs/PATENTS.md`) | Primary Location | Current Status (Verified Audit) |
|---:|---|---|---|
| 1 | Zero-Libc Neural Network & Tensor Runtime | `stdlib/nn_native.ydv`, `stdlib/ai_ir.ydv`, `stdlib/tensor_ir.ydv` | **Verified** (`test_25_patents_full.ydv` P1: `ai_fused_linear_relu_into` pos + bad-dim neg) |
| 2 | Prime-Symbolic Knowledge Engine | `docs/PATENTS.md` (design spec; `0` dedicated syntax tokens in `compiler/`) | **Partial** (P2 in `test_25_patents_full.ydv` checks `2*3*5 == 30` arithmetic only; no compiler `concept`/`decompose` parser) |
| 3 | Quasinary Computing & Topological Energy Minimization | `docs/PATENTS.md` (design spec; `0` dedicated syntax tokens in `compiler/`) | **Partial** (P3 checks `-1+1==0` ternary identity only; no compiler `quasi` keyword or energy-min solver test) |
| 4 | Full Cognitive Intermediate Representation (CIR) & AGI Native Types | `docs/CIR_SPEC.md`, `stdlib/qnmf_v8.ydv` | **Partial** (runtime model tested in P4 `qv8_new`; full CIR type-level verification not standalone-tested) |
| 5 | Self-Validating Post-Quantum Binary Integrity & Code Nullification | `internal/qadav_native/sha3.ydv`, `stdlib/patents_ext.ydv` | **Partial** (`sha3_256_bytes` uses real `@keccak_f1600_hw`, but `sha3_test_entry()` in `sha3.ydv:286-289` used by `test_25_patents_full.ydv:56` and `qadav_ci_runner.ydv:300` is a print-and-return-0 stub with no NIST FIPS-202 KAT vector, and binary code nullification is not tested) |
| 6 | Quantum-Entangled Ethical Hamiltonian (QEEH) | `docs/QEEH_SPEC.md`, `stdlib/patents_ext.ydv` | **Partial** (P6 delegates to `eea_clamp_envelope` #21; no standalone Hamiltonian solver) |
| 7 | Quantum-Entangled Model Weight Vault (QEMWV) | `stdlib/patents_ext.ydv` (`qemwv_seal_weights`, `qemwv_verify_weights`) | **Verified** (`test_25_patents_full.ydv` P7: SHA3-256 keyed seal + tamper reject) |
| 8 | Merkle-Certified Training Provenance (MCTP) | `stdlib/patents_ext.ydv` (`mctp_merkle_root`, `mctp_verify_step`) | **Verified** (`test_25_patents_full.ydv` P8: SHA3-256 Merkle root + tampered leaf reject) |
| 9 | Quantum-Entangled Memory Provenance (QEMP) | `stdlib/memory.ydv` (`QSlab`) | **Verified** (`test_25_patents_full.ydv` P9: `slab_alloc`/`slab_free` + double-free `-2` trap) |
| 10 | Quantum-Entangled Cross-Model Transfer (QECMT) | `stdlib/patents_ext.ydv` (`qecmt_project_transfer`) | **Verified** (`test_25_patents_full.ydv` P10: norm-preserving projection + zero-norm `-3` reject) |
| 11 | Quantum-Entangled Reasoning Attestation (QERA) | `docs/QERA_SPEC.md`, `stdlib/qnmf_agent.ydv` | **Partial** (rolling SHA3-256 attestation in `test_qnmf_agent_e2e.ydv`; P11 delegates to `ttpcr_mint_witness` #15) |
| 12 | Quantum-Entangled Cross-Modal Attestation (QECMA) | `stdlib/patents_ext.ydv` (`qecma_attest_cross_modal`) | **Verified** (`test_25_patents_full.ydv` P12: aligned cosine pass + orthogonal reject) |
| 13 | Quantum Error-Corrected Memory Provenance (QEC-QEMP) | `stdlib/patents_ext.ydv` (`qec_qemp_recover_word`) | **Verified** (`test_25_patents_full.ydv` P13: TMR 1-flip recovery + 2-copy mismatch reject) |
| 14 | Cross-Boundary Semantic Recall with Cryptographic Privacy Preservation (CB-SRCPP) | `compiler/qyn_native.ydv`, `stdlib/patents_ext.ydv` | **Partial** (P14 delegates to `qesi_mint_cap` #16; no standalone cross-boundary recall test) |
| 15 | Type-Tagged Proof-Carrying Reasoning (TTPCR) | `stdlib/patents_ext.ydv` (`ttpcr_mint_witness`, `ttpcr_verify_witness`) | **Verified** (`test_25_patents_full.ydv` P15: valid witness + `type_tag=0`/tampered reject) |
| 16 | Quantum-Entangled Sandbox Isolation (QESI) | `stdlib/patents_ext.ydv` (`qesi_mint_cap`, `qesi_check_cap`) | **Verified** (`test_25_patents_full.ydv` P16: SHA3-256 perm token + forged/ungranted reject) |
| 17 | Attested GPU Kernel Execution (AGKE) | `internal/qadav_native/vulkan_gpu.ydv`, `internal/qadav_native/agke.ydv` | **Partial** (`test_25_patents_full.ydv:124-131` only tests SPIR-V 1.5 header emit/validate in `vulkan_gpu.ydv:27,100`, not cryptographic GPU kernel attestation; `agke.ydv:61` uses FNV-1a and is not tested in P17) |
| 18 | Cross-Device Attested Gradient Aggregation (CDAGA) | `stdlib/patents_ext.ydv` (`cdaga_aggregate_attested`) | **Verified** (`test_25_patents_full.ydv` P18: SHA3-256 attested avg + tampered `-2` reject) |
| 19 | Byzantine-Attested Robust Aggregation with Transparent Selection (BARAT) | `stdlib/patents_ext.ydv` (`barat_median3`) | **Verified** (`test_25_patents_full.ydv` P19: median-3 outlier trim + `d<=0` reject) |
| 20 | Self-Evolution Attestation (SEA) | `stdlib/patents_ext.ydv` (`sea_attest_evolution`) | **Verified** (`test_25_patents_full.ydv` P20: L2 delta bound pass + breach reject) |
| 21 | Evolution Envelope Attestation (EEA) | `stdlib/patents_ext.ydv` (`eea_clamp_envelope`) | **Verified** (`test_25_patents_full.ydv` P21: in-bounds pass + clamp breach flag) |
| 22 | Attested Adaptive Decoder (AAD) | `stdlib/patents_ext.ydv` (`aad_adaptive_decode`) | **Verified** (`test_25_patents_full.ydv` P22: high-margin decode + low-margin abstain `-1`) |
| 23 | Recursive Self-Compilation Attestation (RSCA) | `tools/qadav_boot.ydv`, `docs/RSCA_SPEC.md` | **Partial** (real `Stage1==Stage2==Stage3` verified by `bin/qadav_boot.exe`; P23 only calls `ttpcr_mint_witness`) |
| 24 | Compile-Time Type Safety Attestation (CTSA) | `compiler/qyn_ir.ydv` (`ir_verify`), `docs/CTSA_SPEC.md` | **Partial** (enforced by `ir_verify` + `bin/qadav_ci_runner.exe`; P24 only calls `ttpcr_mint_witness`) |
| 25 | Proof-Carrying Codegen (PCC) | `compiler/qyn_ir.ydv` (`ir_opt_pcre`), `compiler/qyn_native.ydv` | **Partial** (enforced by `ir_opt_pcre` + `bin/qadav_ci_runner.exe`; P25 only calls `ttpcr_mint_witness`) |
