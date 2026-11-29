# scripts/test_direct_x86_emitter.ps1
# Qadav M84 Direct x86_64 Machine Code Emitter
# Generates a standalone, fully compliant PE32+ (AMD64) Windows executable
# DIRECTLY FROM RAW BYTES — ZERO Clang, ZERO LLD, ZERO LLVM, ZERO external toolchain!

$ErrorActionPreference = "Stop"
$rootDir = (Get-Item $PSScriptRoot).Parent.FullName
$tmpDir = Join-Path $rootDir "TMP"
$directDir = Join-Path $tmpDir "direct_x86"

if (-not (Test-Path $directDir)) {
    New-Item -ItemType Directory -Path $directDir -Force | Out-Null
}

Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host "  QADAV DIRECT x86_64 MACHINE CODE PE32+ EMITTER (M84)" -ForegroundColor Cyan
Write-Host "================================================================================" -ForegroundColor Cyan

function Emit-DirectPE32Plus([string]$outExePath, [int]$exitCode, [int[]]$customInstructions) {
    # File alignment: 512 bytes (0x200), Section alignment: 4096 bytes (0x1000)
    # File layout:
    # 0x000 - 0x1FF: Headers (DOS header, PE header, Optional header, Section headers)
    # 0x200 - 0x3FF: .text section (Machine code) -> RVA 0x1000
    # 0x400 - 0x5FF: .idata section (Import Table for KERNEL32.dll!ExitProcess) -> RVA 0x2000

    $fileBytes = [System.Collections.Generic.List[byte]]::new()

    # 1. DOS Header (64 bytes)
    $dos = [byte[]]::new(64)
    $dos[0] = 0x4D  # 'M'
    $dos[1] = 0x5A  # 'Z'
    # e_lfanew at 0x3C points to PE header at offset 0x40
    $dos[0x3C] = 0x40
    $dos[0x3D] = 0x00
    $dos[0x3E] = 0x00
    $dos[0x3F] = 0x00
    $fileBytes.AddRange($dos)

    # 2. PE Signature (4 bytes) at 0x40
    $fileBytes.AddRange([byte[]]@(0x50, 0x45, 0x00, 0x00)) # "PE\0\0"

    # 3. COFF File Header (20 bytes)
    $fileBytes.AddRange([byte[]]@(
        0x64, 0x86,             # Machine: AMD64 (0x8664)
        0x02, 0x00,             # NumberOfSections: 2 (.text, .idata)
        0x00, 0x00, 0x00, 0x00, # TimeDateStamp: 0
        0x00, 0x00, 0x00, 0x00, # PointerToSymbolTable: 0
        0x00, 0x00, 0x00, 0x00, # NumberOfSymbols: 0
        0xF0, 0x00,             # SizeOfOptionalHeader: 240 bytes (0xF0)
        0x22, 0x00              # Characteristics: EXECUTABLE_IMAGE | LARGE_ADDRESS_AWARE (0x0022)
    ))

    # 4. Optional Header (PE32+, 240 bytes)
    $opt = [byte[]]::new(240)
    $opt[0] = 0x0B; $opt[1] = 0x02  # Magic: PE32+ (0x020B)
    $opt[2] = 0x01; $opt[3] = 0x00  # MajorLinkerVersion: 1, MinorLinkerVersion: 0
    
    # SizeOfCode = 0x200
    $opt[4] = 0x00; $opt[5] = 0x02; $opt[6] = 0x00; $opt[7] = 0x00
    # SizeOfInitializedData = 0x200
    $opt[8] = 0x00; $opt[9] = 0x02; $opt[10] = 0x00; $opt[11] = 0x00
    # AddressOfEntryPoint = RVA 0x1000
    $opt[16] = 0x00; $opt[17] = 0x10; $opt[18] = 0x00; $opt[19] = 0x00
    # BaseOfCode = RVA 0x1000
    $opt[20] = 0x00; $opt[21] = 0x10; $opt[22] = 0x00; $opt[23] = 0x00

    # ImageBase = 0x0000000140000000
    $opt[24] = 0x00; $opt[25] = 0x00; $opt[26] = 0x00; $opt[27] = 0x40
    $opt[28] = 0x01; $opt[29] = 0x00; $opt[30] = 0x00; $opt[31] = 0x00

    # SectionAlignment = 0x1000 (4096)
    $opt[32] = 0x00; $opt[33] = 0x10; $opt[34] = 0x00; $opt[35] = 0x00
    # FileAlignment = 0x200 (512)
    $opt[36] = 0x00; $opt[37] = 0x02; $opt[38] = 0x00; $opt[39] = 0x00

    # MajorOSVersion = 6, MinorOSVersion = 0
    $opt[40] = 0x06; $opt[41] = 0x00; $opt[42] = 0x00; $opt[43] = 0x00
    # MajorSubsystemVersion = 6, MinorSubsystemVersion = 0
    $opt[48] = 0x06; $opt[49] = 0x00; $opt[50] = 0x00; $opt[51] = 0x00

    # SizeOfImage = 0x3000
    $opt[56] = 0x00; $opt[57] = 0x30; $opt[58] = 0x00; $opt[59] = 0x00
    # SizeOfHeaders = 0x200
    $opt[60] = 0x00; $opt[61] = 0x02; $opt[62] = 0x00; $opt[63] = 0x00

    # Subsystem = 3 (Windows CUI / Console)
    $opt[68] = 0x03; $opt[69] = 0x00
    # DllCharacteristics = 0x8160 (NX_COMPAT | DYNAMIC_BASE | TERMINAL_SERVER_AWARE)
    $opt[70] = 0x60; $opt[71] = 0x81

    # StackReserve = 0x100000, StackCommit = 0x1000
    $opt[72] = 0x00; $opt[73] = 0x00; $opt[74] = 0x10; $opt[75] = 0x00
    $opt[80] = 0x00; $opt[81] = 0x10; $opt[82] = 0x00; $opt[83] = 0x00
    # HeapReserve = 0x100000, HeapCommit = 0x1000
    $opt[88] = 0x00; $opt[89] = 0x00; $opt[90] = 0x10; $opt[91] = 0x00
    $opt[96] = 0x00; $opt[97] = 0x10; $opt[98] = 0x00; $opt[99] = 0x00

    # NumberOfRvaAndSizes = 16
    $opt[108] = 0x10; $opt[109] = 0x00; $opt[110] = 0x00; $opt[111] = 0x00

    # Data Directory Entry 1: Import Table (at offset 120 in Optional Header)
    # RVA = 0x2000, Size = 0x64 (100 bytes)
    $opt[120] = 0x00; $opt[121] = 0x20; $opt[122] = 0x00; $opt[123] = 0x00
    $opt[124] = 0x80; $opt[125] = 0x00; $opt[126] = 0x00; $opt[127] = 0x00

    # Data Directory Entry 12: IAT Table (at offset 208 in Optional Header)
    # RVA = 0x2048, Size = 0x10 (16 bytes)
    $opt[208] = 0x48; $opt[209] = 0x20; $opt[210] = 0x00; $opt[211] = 0x00
    $opt[212] = 0x10; $opt[213] = 0x00; $opt[214] = 0x00; $opt[215] = 0x00

    $fileBytes.AddRange($opt)

    # 5. Section Header 1: .text (40 bytes)
    $secText = [byte[]]::new(40)
    [System.Text.Encoding]::ASCII.GetBytes(".text").CopyTo($secText, 0)
    $secText[8] = 0x60; $secText[9] = 0x00; $secText[10] = 0x00; $secText[11] = 0x00  # VirtualSize: 0x60
    $secText[12] = 0x00; $secText[13] = 0x10; $secText[14] = 0x00; $secText[15] = 0x00 # VirtualAddress: 0x1000
    $secText[16] = 0x00; $secText[17] = 0x02; $secText[18] = 0x00; $secText[19] = 0x00 # SizeOfRawData: 0x200
    $secText[20] = 0x00; $secText[21] = 0x02; $secText[22] = 0x00; $secText[23] = 0x00 # PointerToRawData: 0x200
    $secText[36] = 0x20; $secText[37] = 0x00; $secText[38] = 0x00; $secText[39] = 0x60 # SCN_CNT_CODE | SCN_MEM_EXECUTE | SCN_MEM_READ (0x60000020)
    $fileBytes.AddRange($secText)

    # 6. Section Header 2: .idata (40 bytes)
    $secIdata = [byte[]]::new(40)
    [System.Text.Encoding]::ASCII.GetBytes(".idata").CopyTo($secIdata, 0)
    $secIdata[8] = 0x80; $secIdata[9] = 0x00; $secIdata[10] = 0x00; $secIdata[11] = 0x00 # VirtualSize: 0x80
    $secIdata[12] = 0x00; $secIdata[13] = 0x20; $secIdata[14] = 0x00; $secIdata[15] = 0x00 # VirtualAddress: 0x2000
    $secIdata[16] = 0x00; $secIdata[17] = 0x02; $secIdata[18] = 0x00; $secIdata[19] = 0x00 # SizeOfRawData: 0x200
    $secIdata[20] = 0x00; $secIdata[21] = 0x04; $secIdata[22] = 0x00; $secIdata[23] = 0x00 # PointerToRawData: 0x400
    $secIdata[36] = 0x40; $secIdata[37] = 0x00; $secIdata[38] = 0x00; $secIdata[39] = 0xC0 # SCN_CNT_INITIALIZED_DATA | SCN_MEM_READ | SCN_MEM_WRITE (0xC0000040)
    $fileBytes.AddRange($secIdata)

    # Pad Headers to 0x200 (512 bytes)
    while ($fileBytes.Count -lt 0x200) {
        $fileBytes.Add(0x00)
    }

    # 7. Section 1 Data: .text (Machine code at file offset 0x200, RVA 0x1000)
    $textData = [byte[]]::new(0x200)
    $code = [System.Collections.Generic.List[byte]]::new()

    # Machine Instructions:
    # sub rsp, 40 (0x28)  -> 48 83 ec 28  (Win64 shadow space)
    $code.AddRange([byte[]]@(0x48, 0x83, 0xEC, 0x28))

    # Custom machine instructions (e.g. arithmetic, registers):
    if ($customInstructions -and $customInstructions.Count -gt 0) {
        foreach ($b in $customInstructions) {
            $code.Add([byte]$b)
        }
    } else {
        # Default: mov rcx, exitCode
        # 48 c7 c1 <exitCode:4>
        $code.AddRange([byte[]]@(0x48, 0xC7, 0xC1))
        $code.AddRange([System.BitConverter]::GetBytes([int32]$exitCode))
    }

    # call [rip + disp32] -> call KERNEL32!ExitProcess
    # Opcode: FF 15 <disp32>
    # Current RVA of instruction = 0x1000 + $code.Count
    # Next instruction RVA = current RVA + 6
    # Target RVA = 0x2048 (IAT slot for ExitProcess)
    # disp32 = 0x2048 - next instruction RVA
    $callInstrRva = 0x1000 + $code.Count
    $nextRva = $callInstrRva + 6
    $disp32 = [int32](0x2048 - $nextRva)
    $code.AddRange([byte[]]@(0xFF, 0x15))
    $code.AddRange([System.BitConverter]::GetBytes($disp32))

    # add rsp, 40 (0x28)  -> 48 83 c4 28
    # ret                 -> c3
    $code.AddRange([byte[]]@(0x48, 0x83, 0xC4, 0x28, 0xC3))

    $code.CopyTo($textData, 0)
    $fileBytes.AddRange($textData)

    # 8. Section 2 Data: .idata (Import Directory at file offset 0x400, RVA 0x2000)
    $idataData = [byte[]]::new(0x200)

    # Descriptor 1 (offset 0x00)
    # OriginalFirstThunk = RVA 0x2030 (ILT)
    $idataData[0x00] = 0x30; $idataData[0x01] = 0x20; $idataData[0x02] = 0x00; $idataData[0x03] = 0x00
    # Name = RVA 0x2060 ("KERNEL32.dll")
    $idataData[0x0C] = 0x60; $idataData[0x0D] = 0x20; $idataData[0x0E] = 0x00; $idataData[0x0F] = 0x00
    # FirstThunk = RVA 0x2048 (IAT)
    $idataData[0x10] = 0x48; $idataData[0x11] = 0x20; $idataData[0x12] = 0x00; $idataData[0x13] = 0x00

    # ILT at offset 0x30 (RVA 0x2030) -> QWORD pointing to RVA 0x2070 (Hint/Name)
    # ILT[0] = 0x0000000000002070
    $idataData[0x30] = 0x70; $idataData[0x31] = 0x20; $idataData[0x32] = 0x00; $idataData[0x33] = 0x00
    # ILT[1] (offset 0x38) = 0x0000000000000000 (NULL terminator already 0)

    # IAT at offset 0x48 (RVA 0x2048) -> QWORD pointing to RVA 0x2070 (Hint/Name)
    # IAT[0] = 0x0000000000002070
    $idataData[0x48] = 0x70; $idataData[0x49] = 0x20; $idataData[0x4A] = 0x00; $idataData[0x4B] = 0x00
    # IAT[1] (offset 0x50) = 0x0000000000000000 (NULL terminator already 0)

    # "KERNEL32.dll\0" at offset 0x60
    [System.Text.Encoding]::ASCII.GetBytes("KERNEL32.dll`0").CopyTo($idataData, 0x60)

    # Hint/Name at offset 0x70: Word 0, then "ExitProcess\0"
    $idataData[0x70] = 0x00; $idataData[0x71] = 0x00
    [System.Text.Encoding]::ASCII.GetBytes("ExitProcess`0").CopyTo($idataData, 0x72)

    $fileBytes.AddRange($idataData)

    # Write complete binary to disk
    [System.IO.File]::WriteAllBytes($outExePath, $fileBytes.ToArray())
    Write-Host "  [OK] Generated Direct PE32+ Binary: $outExePath ($($fileBytes.Count) bytes)"
}

# -----------------------------------------------------------------------------
# TEST 1: Direct Exit Code Generation (Exit 42)
# -----------------------------------------------------------------------------
Write-Host "`n--- Test 1: Direct x86-64 Machine Code PE32+ (Return Exit 42) ---" -ForegroundColor Cyan
$directExe1 = Join-Path $directDir "direct_exit42.exe"
Emit-DirectPE32Plus -outExePath $directExe1 -exitCode 42
& $directExe1
$exit1 = $LASTEXITCODE
Write-Host "  Directly Executed Binary Result: $exit1 (Expected: 42)"
if ($exit1 -eq 42) {
    Write-Host "  [PASS] Test 1: Direct x86-64 PE32+ Executed Cleanly (Exit: 42) Without Clang/LLD" -ForegroundColor Green
} else {
    throw "Test 1 failed with exit code $exit1"
}

# -----------------------------------------------------------------------------
# TEST 2: Direct In-Register x86_64 Arithmetic (15 * 7 = 105)
# -----------------------------------------------------------------------------
Write-Host "`n--- Test 2: Direct In-Register Arithmetic (15 * 7 = 105) ---" -ForegroundColor Cyan
$directExe2 = Join-Path $directDir "direct_arithmetic.exe"
# x86-64 Instructions:
# mov rax, 15        -> 48 c7 c0 0f 00 00 00
# mov rcx, 7         -> 48 c7 c1 07 00 00 00
# imul rax, rcx      -> 48 0f af c1
# mov rcx, rax       -> 48 89 c1 (put result in rcx for ExitProcess)
$arithInstrs = @(
    0x48, 0xC7, 0xC0, 0x0F, 0x00, 0x00, 0x00,
    0x48, 0xC7, 0xC1, 0x07, 0x00, 0x00, 0x00,
    0x48, 0x0F, 0xAF, 0xC1,
    0x48, 0x89, 0xC1
)
Emit-DirectPE32Plus -outExePath $directExe2 -exitCode 0 -customInstructions $arithInstrs
& $directExe2
$exit2 = $LASTEXITCODE
Write-Host "  Direct Arithmetic Binary Result: $exit2 (Expected: 105)"
if ($exit2 -eq 105) {
    Write-Host "  [PASS] Test 2: Direct x86-64 In-Register Math (15 * 7 = 105) Verified" -ForegroundColor Green
} else {
    throw "Test 2 failed with exit code $exit2"
}

# -----------------------------------------------------------------------------
# TEST 3: Direct Loop & Register Accumulator (Sum of 1..10 = 55)
# -----------------------------------------------------------------------------
Write-Host "`n--- Test 3: Direct Loop & Register Accumulation (Sum 1..10 = 55) ---" -ForegroundColor Cyan
$directExe3 = Join-Path $directDir "direct_loop.exe"
# x86-64 Instructions:
# xor rax, rax       -> 48 31 c0 (accumulator = 0)
# mov rdx, 1         -> 48 c7 c2 01 00 00 00 (i = 1)
# loop_start:
# add rax, rdx       -> 48 01 d0 (acc += i)
# inc rdx            -> 48 ff c2 (i++)
# cmp rdx, 10        -> 48 83 fa 0a (cmp i, 10)
# jle loop_start     -> 7e f4 (-12 bytes back to add rax, rdx)
# mov rcx, rax       -> 48 89 c1 (put result in rcx for ExitProcess)
$loopInstrs = @(
    0x48, 0x31, 0xC0,
    0x48, 0xC7, 0xC2, 0x01, 0x00, 0x00, 0x00,
    0x48, 0x01, 0xD0,
    0x48, 0xFF, 0xC2,
    0x48, 0x83, 0xFA, 0x0A,
    0x7E, 0xF4,
    0x48, 0x89, 0xC1
)
Emit-DirectPE32Plus -outExePath $directExe3 -exitCode 0 -customInstructions $loopInstrs
& $directExe3
$exit3 = $LASTEXITCODE
Write-Host "  Direct Loop Binary Result: $exit3 (Expected: 55)"
if ($exit3 -eq 55) {
    Write-Host "  [PASS] Test 3: Direct x86-64 Loop & Accumulator (Sum 1..10 = 55) Verified" -ForegroundColor Green
} else {
    throw "Test 3 failed with exit code $exit3"
}

Write-Host "`n================================================================================" -ForegroundColor Cyan
Write-Host "  ALL M84 DIRECT x86_64 MACHINE CODE EMITTER TESTS (1-3) PASSED [100% VERIFIED]" -ForegroundColor Green
Write-Host "  INDEPENDENT PE32+ EXECUTABLE GENERATION WITHOUT CLANG/LLD PROVEN!" -ForegroundColor Green
Write-Host "================================================================================" -ForegroundColor Cyan
