# compiler/pe_serializer.psm1
# Qadav Native Compiler Backend: Reusable Dynamic PE32+ Executable Serializer
# Constructs structurally valid AMD64 Windows PE binaries directly from byte arrays.

class PESerializer {
    static [void] SerializeStandalonePE([string]$outExePath, [byte[]]$machineCode) {
        $fileBytes = [System.Collections.Generic.List[byte]]::new()

        # Section Alignment: 4096 (0x1000)
        # File Alignment: 512 (0x200)
        $fileAlign = 512
        $secAlign = 4096

        # Calculate .text sizes
        $codeLen = $machineCode.Length
        $textRawSize = [int]([Math]::Ceiling($codeLen / [double]$fileAlign) * $fileAlign)
        if ($textRawSize -eq 0) { $textRawSize = $fileAlign }
        $textVirtSize = $codeLen

        # Section 1 (.text) RVA = 0x1000
        $textRva = 0x1000
        $textRawOffset = 0x200 # Headers take 0x200

        # Section 2 (.idata) RVA = 0x1000 + ceil(textVirtSize / 4096) * 4096
        $textSecSpan = [int]([Math]::Ceiling($textVirtSize / [double]$secAlign) * $secAlign)
        if ($textSecSpan -eq 0) { $textSecSpan = $secAlign }
        $idataRva = $textRva + $textSecSpan
        $idataRawOffset = $textRawOffset + $textRawSize
        $idataRawSize = 0x200
        $idataVirtSize = 0x80

        # Image size = idataRva + secAlign
        $imageSize = $idataRva + $secAlign

        # 1. DOS Header (64 bytes)
        $dos = [byte[]]::new(64)
        $dos[0] = 0x4D # 'M'
        $dos[1] = 0x5A # 'Z'
        $dos[0x3C] = 0x40 # e_lfanew = 0x40
        $fileBytes.AddRange($dos)

        # 2. PE Signature (4 bytes at 0x40)
        $fileBytes.AddRange([byte[]]@(0x50, 0x45, 0x00, 0x00)) # "PE\0\0"

        # 3. COFF File Header (20 bytes)
        $fileBytes.AddRange([byte[]]@(
            0x64, 0x86,             # Machine: AMD64 (0x8664)
            0x02, 0x00,             # NumberOfSections: 2 (.text, .idata)
            0x00, 0x00, 0x00, 0x00, # TimeDateStamp
            0x00, 0x00, 0x00, 0x00, # PointerToSymbolTable
            0x00, 0x00, 0x00, 0x00, # NumberOfSymbols
            0xF0, 0x00,             # SizeOfOptionalHeader = 240 bytes
            0x22, 0x00              # Characteristics = EXECUTABLE_IMAGE | LARGE_ADDRESS_AWARE
        ))

        # 4. Optional Header (PE32+, 240 bytes)
        $opt = [byte[]]::new(240)
        $opt[0] = 0x0B; $opt[1] = 0x02 # PE32+ (0x020B)
        $opt[2] = 0x01; $opt[3] = 0x00 # Linker version
        
        # SizeOfCode
        [System.BitConverter]::GetBytes([int32]$textRawSize).CopyTo($opt, 4)
        # SizeOfInitializedData
        [System.BitConverter]::GetBytes([int32]$idataRawSize).CopyTo($opt, 8)
        # AddressOfEntryPoint = textRva
        [System.BitConverter]::GetBytes([int32]$textRva).CopyTo($opt, 16)
        # BaseOfCode = textRva
        [System.BitConverter]::GetBytes([int32]$textRva).CopyTo($opt, 20)

        # ImageBase = 0x0000000140000000
        $opt[27] = 0x40; $opt[28] = 0x01

        # SectionAlignment = 0x1000
        [System.BitConverter]::GetBytes([int32]$secAlign).CopyTo($opt, 32)
        # FileAlignment = 0x200
        [System.BitConverter]::GetBytes([int32]$fileAlign).CopyTo($opt, 36)

        # OS Version = 6.0, Subsystem Version = 6.0
        $opt[40] = 0x06; $opt[48] = 0x06

        # SizeOfImage
        [System.BitConverter]::GetBytes([int32]$imageSize).CopyTo($opt, 56)
        # SizeOfHeaders = 0x200
        $opt[60] = 0x00; $opt[61] = 0x02

        # Subsystem = 3 (Windows CUI / Console)
        $opt[68] = 0x03
        # DllCharacteristics = 0x8160 (NX_COMPAT | DYNAMIC_BASE | TERMINAL_SERVER_AWARE)
        $opt[70] = 0x60; $opt[71] = 0x81

        # Stack/Heap reservations (1MB reserve, 4KB commit)
        $opt[74] = 0x10; $opt[82] = 0x10; $opt[90] = 0x10; $opt[98] = 0x10
        # NumberOfRvaAndSizes = 16
        $opt[108] = 0x10

        # Data Directory Entry 1: Import Table at RVA idataRva
        [System.BitConverter]::GetBytes([int32]$idataRva).CopyTo($opt, 120)
        [System.BitConverter]::GetBytes([int32]$idataVirtSize).CopyTo($opt, 124)

        # Data Directory Entry 12: IAT Table at RVA (idataRva + 0x48)
        $iatRva = $idataRva + 0x48
        [System.BitConverter]::GetBytes([int32]$iatRva).CopyTo($opt, 208)
        [System.BitConverter]::GetBytes([int32]0x10).CopyTo($opt, 212)

        $fileBytes.AddRange($opt)

        # 5. Section Header 1: .text (40 bytes)
        $secText = [byte[]]::new(40)
        [System.Text.Encoding]::ASCII.GetBytes(".text").CopyTo($secText, 0)
        [System.BitConverter]::GetBytes([int32]$textVirtSize).CopyTo($secText, 8)
        [System.BitConverter]::GetBytes([int32]$textRva).CopyTo($secText, 12)
        [System.BitConverter]::GetBytes([int32]$textRawSize).CopyTo($secText, 16)
        [System.BitConverter]::GetBytes([int32]$textRawOffset).CopyTo($secText, 20)
        # SCN_CNT_CODE | SCN_MEM_EXECUTE | SCN_MEM_READ (0x60000020)
        $secText[36] = 0x20; $secText[39] = 0x60
        $fileBytes.AddRange($secText)

        # 6. Section Header 2: .idata (40 bytes)
        $secIdata = [byte[]]::new(40)
        [System.Text.Encoding]::ASCII.GetBytes(".idata").CopyTo($secIdata, 0)
        [System.BitConverter]::GetBytes([int32]$idataVirtSize).CopyTo($secIdata, 8)
        [System.BitConverter]::GetBytes([int32]$idataRva).CopyTo($secIdata, 12)
        [System.BitConverter]::GetBytes([int32]$idataRawSize).CopyTo($secIdata, 16)
        [System.BitConverter]::GetBytes([int32]$idataRawOffset).CopyTo($secIdata, 20)
        # SCN_CNT_INITIALIZED_DATA | SCN_MEM_READ | SCN_MEM_WRITE (0xC0000040)
        $secIdata[36] = 0x40; $secIdata[39] = 0xC0
        $fileBytes.AddRange($secIdata)

        # Pad Headers to 0x200 (512 bytes)
        while ($fileBytes.Count -lt 0x200) {
            $fileBytes.Add(0x00)
        }

        # 7. Section 1 Data: .text
        $paddedCode = [byte[]]::new($textRawSize)
        $machineCode.CopyTo($paddedCode, 0)
        $fileBytes.AddRange($paddedCode)

        # 8. Section 2 Data: .idata
        $idataData = [byte[]]::new($idataRawSize)
        # Descriptor 1: OriginalFirstThunk at offset 0x30, Name at 0x60, FirstThunk at 0x48
        $iltRva = $idataRva + 0x30
        $nameRva = $idataRva + 0x60
        $hintRva = $idataRva + 0x70

        [System.BitConverter]::GetBytes([int32]$iltRva).CopyTo($idataData, 0x00)
        [System.BitConverter]::GetBytes([int32]$nameRva).CopyTo($idataData, 0x0C)
        [System.BitConverter]::GetBytes([int32]$iatRva).CopyTo($idataData, 0x10)

        # ILT[0] and IAT[0] point to hint/name table
        [System.BitConverter]::GetBytes([int64]$hintRva).CopyTo($idataData, 0x30)
        [System.BitConverter]::GetBytes([int64]$hintRva).CopyTo($idataData, 0x48)

        # "KERNEL32.dll\0" at offset 0x60
        [System.Text.Encoding]::ASCII.GetBytes("KERNEL32.dll`0").CopyTo($idataData, 0x60)
        # Hint/Name at offset 0x70: Word 0, then "ExitProcess\0"
        $idataData[0x70] = 0x00; $idataData[0x71] = 0x00
        [System.Text.Encoding]::ASCII.GetBytes("ExitProcess`0").CopyTo($idataData, 0x72)

        $fileBytes.AddRange($idataData)

        # Write output file
        [System.IO.File]::WriteAllBytes($outExePath, $fileBytes.ToArray())
    }
}
