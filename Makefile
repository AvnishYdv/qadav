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

.PHONY: all build bootstrap test test-m96 test-m95 test-m94 test-m92 test-qnmf ci clean clean-all \
        legacy-go-build legacy-go-lsp legacy-go-test legacy-go-fmt legacy-go-lint

all: build

build:
	if (-not (Test-Path 'bin')) { New-Item -ItemType Directory -Path 'bin' | Out-Null }
	if (-not (Test-Path '$(NATIVE_BIN)')) { Write-Error "Missing seed compiler $(NATIVE_BIN)"; exit 1 }
	& .\$(NATIVE_BIN) $(NATIVE_SRC) -o bin/qyn_native_stage1.exe
	if ($$LASTEXITCODE -ne 0) { exit $$LASTEXITCODE }
	& .\bin\qyn_native_stage1.exe $(NATIVE_SRC) -o bin/qyn_native_stage2.exe
	if ($$LASTEXITCODE -ne 0) { exit $$LASTEXITCODE }
	$$h1 = (Get-FileHash 'bin/qyn_native_stage1.exe' -Algorithm SHA256).Hash
	$$h2 = (Get-FileHash 'bin/qyn_native_stage2.exe' -Algorithm SHA256).Hash
	if ($$h1 -ne $$h2) { Write-Error "Bootstrap mismatch: Stage1=$$h1 Stage2=$$h2"; exit 1 }
	Copy-Item 'bin/qyn_native_stage2.exe' '$(NATIVE_BIN)' -Force
	Remove-Item 'bin/qyn_native_stage1.exe','bin/qyn_native_stage2.exe' -Force -ErrorAction SilentlyContinue
	Write-Host "Native build complete: $(NATIVE_BIN) (SHA256=$$h2)"

bootstrap:
	& .\$(NATIVE_BIN) $(NATIVE_SRC) -o bin/qyn_native_stage1.exe
	if ($$LASTEXITCODE -ne 0) { exit $$LASTEXITCODE }
	& .\bin\qyn_native_stage1.exe $(NATIVE_SRC) -o bin/qyn_native_stage2.exe
	if ($$LASTEXITCODE -ne 0) { exit $$LASTEXITCODE }
	& .\bin\qyn_native_stage2.exe $(NATIVE_SRC) -o bin/qyn_native_stage3.exe
	if ($$LASTEXITCODE -ne 0) { exit $$LASTEXITCODE }
	$$h1 = (Get-FileHash 'bin/qyn_native_stage1.exe' -Algorithm SHA256).Hash
	$$h2 = (Get-FileHash 'bin/qyn_native_stage2.exe' -Algorithm SHA256).Hash
	$$h3 = (Get-FileHash 'bin/qyn_native_stage3.exe' -Algorithm SHA256).Hash
	Write-Host "Stage1=$$h1"
	Write-Host "Stage2=$$h2"
	Write-Host "Stage3=$$h3"
	if (($$h1 -ne $$h2) -or ($$h2 -ne $$h3)) { Write-Error "Bootstrap fixed-point failed"; exit 1 }
	Remove-Item 'bin/qyn_native_stage1.exe','bin/qyn_native_stage2.exe','bin/qyn_native_stage3.exe' -Force -ErrorAction SilentlyContinue
	Write-Host "Bootstrap fixed-point VERIFIED (Stage1 == Stage2 == Stage3)."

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

test: test-m96 test-m95 test-m94 test-m92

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
