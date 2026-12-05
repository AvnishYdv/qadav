# Makefile for Qadav (.ydv) — Pure-Qadav Self-Hosting Build & Test (Zero PowerShell / Zero LLVM)

NATIVE_BIN  = bin/qyn_native.exe
NATIVE_SRC  = compiler/qyn_native.ydv
SEED_BIN    = bootstrap/stage0/qyn_stage0_seed.exe
SHELL       = cmd.exe

.PHONY: all build bootstrap test ci clean

all: build

build: bootstrap

bootstrap:
	if not exist bin mkdir bin
	$(SEED_BIN) tools/qadav_boot.ydv -I internal/qadav_native --ir-backend -o bin/qadav_boot.exe
	bin\qadav_boot.exe

test:
	$(NATIVE_BIN) tests/qadav_ci_runner.ydv --ir-backend -o bin/qadav_ci_runner.exe
	bin\qadav_ci_runner.exe

ci: bootstrap test

clean:
	if exist bin\qyn_stage*.exe del /Q bin\qyn_stage*.exe
	if exist bin\_ci_tmp* del /Q bin\_ci_tmp*
