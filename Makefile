# Makefile for Qadav (.ydv) — Native-First Self-Hosting Build & Test
# Compatible with GNU make and PowerShell on Windows (no mandatory Go/LLVM)

NATIVE_BIN  = bin/qyn_native.exe
NATIVE_SRC  = compiler/qyn_native.ydv
SHELL       = powershell.exe
.SHELLFLAGS = -NoProfile -Command

# Legacy Go toolchain variables (optional legacy-* targets only)
LEGACY_BINARY     = bin/qyn.exe
LEGACY_LSP_BINARY = bin/qyn-lsp.exe
GOFLAGS           =

.PHONY: all build bootstrap test test-m116 test-m115 test-m110 test-m109 test-m108 test-m107 test-m106 test-m105 test-m104 test-m103 test-m102 test-m101 test-m100 test-m99 test-m98 test-m97 test-m96 test-m95 test-m94 test-m92 test-qnmf ci clean clean-all \
        legacy-go-build legacy-go-lsp legacy-go-test legacy-go-fmt legacy-go-lint

all: build

build: bootstrap

bootstrap:
	powershell -ExecutionPolicy Bypass -File scripts/bootstrap.ps1

test-m116:
	powershell -ExecutionPolicy Bypass -File scripts/test_m116_phase0a.ps1

test-m115:
	powershell -ExecutionPolicy Bypass -File scripts/test_m115_v1_release_audit.ps1

test-m110:
	powershell -ExecutionPolicy Bypass -File scripts/test_m110_dll_gc_ckpt_avx2.ps1

test-m109:
	powershell -ExecutionPolicy Bypass -File scripts/test_m109_selfhost_gc_qnmf.ps1

test-m108:
	powershell -ExecutionPolicy Bypass -File scripts/test_m108_advancements.ps1

test-m107:
	powershell -ExecutionPolicy Bypass -File scripts/test_m107_completion.ps1

test-m106:
	powershell -ExecutionPolicy Bypass -File scripts/test_m106_low_cost_ai.ps1

test-m105:
	powershell -ExecutionPolicy Bypass -File scripts/test_m105_innovations.ps1

test-m104:
	powershell -ExecutionPolicy Bypass -File scripts/test_m104_ai_native_and_qnmf.ps1

test-m103:
	powershell -ExecutionPolicy Bypass -File scripts/test_m103_ecosystem.ps1

test-m102:
	powershell -ExecutionPolicy Bypass -File scripts/test_m102_runtime_and_stdlib.ps1

test-m101:
	powershell -ExecutionPolicy Bypass -File scripts/test_m101_optimizations_and_spec.ps1

test-m100:
	powershell -ExecutionPolicy Bypass -File scripts/test_m100_unified_completion.ps1

test-m99:
	powershell -ExecutionPolicy Bypass -File scripts/test_m99_variant_match_and_fixes.ps1

test-m98:
	powershell -ExecutionPolicy Bypass -File scripts/test_m98_for_in_parity.ps1

test-m97:
	powershell -ExecutionPolicy Bypass -File scripts/test_m97_unified_parity.ps1

test-m96:
	powershell -ExecutionPolicy Bypass -File scripts/test_m96_unified_compiler.ps1

test-m95:
	powershell -ExecutionPolicy Bypass -File scripts/test_m95_production_backend.ps1

test-m94:
	powershell -ExecutionPolicy Bypass -File scripts/test_m94_native_backend.ps1

test-m92:
	powershell -ExecutionPolicy Bypass -File scripts/test_m92_language.ps1

test-qnmf:
	powershell -ExecutionPolicy Bypass -File scripts/verify_qnmf_finite_difference.ps1
	powershell -ExecutionPolicy Bypass -File scripts/test_p13_qnmf_dynamic_slots.ps1
	powershell -ExecutionPolicy Bypass -File scripts/test_p14_qnmf_advanced.ps1
	powershell -ExecutionPolicy Bypass -File scripts/benchmark_qnmf_fair_controlled.ps1

test: test-m108 test-m107 test-m106 test-m105 test-m104 test-m103 test-m102 test-m101 test-m100 test-m99 test-m98 test-m97 test-m96 test-m95 test-m94 test-m92

ci: bootstrap test

clean:
	Remove-Item 'bin/qyn_native_stage*.exe','*.qcache','coverage.out' -Force -ErrorAction SilentlyContinue
	Write-Host "Clean complete (preserved $(NATIVE_BIN))."

clean-all: clean
	if (Test-Path '$(LEGACY_BINARY)') { Remove-Item -Force '$(LEGACY_BINARY)' }
	if (Test-Path '$(LEGACY_LSP_BINARY)') { Remove-Item -Force '$(LEGACY_LSP_BINARY)' }

# ---------------------------------------------------------------------------
# Optional Legacy Go Targets (NOT part of native build/test/ci)
# ---------------------------------------------------------------------------
legacy-go-build:
	if (-not (Test-Path 'bin')) { New-Item -ItemType Directory -Path 'bin' | Out-Null }
	go build $(GOFLAGS) -o $(LEGACY_BINARY) ./cmd/qyn

legacy-go-lsp:
	if (-not (Test-Path 'bin')) { New-Item -ItemType Directory -Path 'bin' | Out-Null }
	go build $(GOFLAGS) -o $(LEGACY_LSP_BINARY) ./cmd/qyn-lsp

legacy-go-test:
	go test ./... -v

legacy-go-fmt:
	go fmt ./...

legacy-go-lint:
	golangci-lint run
