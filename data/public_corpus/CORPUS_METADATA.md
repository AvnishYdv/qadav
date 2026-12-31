# Public-Domain Corpus Metadata (`Alice's Adventures in Wonderland`)

- **Dataset Name:** *Alice's Adventures in Wonderland* (Project Gutenberg eBook #11)
- **Author:** Lewis Carroll
- **Source URL:** https://www.gutenberg.org/cache/epub/11/pg11.txt
- **License:** Project Gutenberg License / Public Domain in the United States
- **Language & Encoding:** English, UTF-8 (LF-normalized after stripping Gutenberg header/footer)
- **Raw Downloaded File:** `data/public_corpus/alice_pg11.txt` (`174,311` bytes)
- **Raw SHA-256:** `01B38EA4C710A84BC18D0BD41271A5A1A92B94E97B2812F4DECE97D4A694725E`
- **Preprocessing Rules:**
  1. Strip Project Gutenberg header (`*** START OF THE PROJECT GUTENBERG EBOOK...`) and footer (`*** END OF THE PROJECT GUTENBERG EBOOK...`).
  2. Normalize CRLF (`\r\n`) to LF (`\n`).
  3. Split strictly into **12 chapter-level documents** (`CHAPTER I.` through `CHAPTER XII.`) **before** any window creation.
  4. Build tokenizer/byte vocabulary from `train.txt` **only** (`val.txt` and `test.txt` map unseen bytes to `0 = <UNK>`).
  5. Keep `test.txt` completely untouched until final evaluation.

## Disjoint Document-Level Splits

| Split | Chapters | Bytes | Words | SHA-256 |
|---|---|---:|---:|---|
| `data/public_corpus/splits/train.txt` | `CH01`–`CH08` | `101,867` | `18,156` | `93D820AB6C03B38854448E18A645C09CA3F91ABD2D086232E2C2EFAB17EAFA9A` |
| `data/public_corpus/splits/val.txt` | `CH09`–`CH10` | `25,521` | `4,302` | `61C533444B9C0D6BD2B3E7EB602EC517794C09C72AB4164CA0B504D61A6EF9C9` |
| `data/public_corpus/splits/test.txt` | `CH11`–`CH12` | `23,080` | `3,983` | `60300C323A9CDC410F5257F0B3035DA25C0D4A20B0F0D6C757A8E2D47C49FFF9` |

- **Unique Bytes in `train.txt`:** `73` (min `0x0A`, max `0xE2`); `val.txt` has `3` unseen bytes, `test.txt` has `1` unseen byte (mapped to `0 = <UNK>`).
- **Leakage Verification:** `LEAKAGE_CHECK=PASS` (zero chapter overlap across splits).
