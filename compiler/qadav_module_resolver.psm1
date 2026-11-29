# compiler/qadav_module_resolver.psm1
# Qadav Native Compiler: In-Compiler Module, Import & Namespace Resolver
# Implements topological dependency sorting, cycle detection, symbol visibility,
# and qualified namespace mangling without external dependencies.

class QadavModuleInfo {
    [string]$Name
    [string]$FilePath
    [string[]]$Imports = @()
    [hashtable]$ImportAliases = @{}
    [hashtable]$ExportedSymbols = @{}
    [hashtable]$PrivateSymbols = @{}
    [string[]]$Dependencies = @()
    [string]$NormalizedSource = ""
}

class QadavModuleResolver {
    [hashtable]$Modules = @{}
    [System.Collections.Generic.List[string]]$TopologicalOrder = [System.Collections.Generic.List[string]]::new()

    [void]Reset() {
        $this.Modules.Clear()
        $this.TopologicalOrder.Clear()
    }

    [QadavModuleInfo]ParseModule([string]$filePath) {
        if (-not (Test-Path $filePath)) {
            throw "Module Resolver Error: File '$filePath' does not exist"
        }

        $content = [System.IO.File]::ReadAllText($filePath, [System.Text.Encoding]::UTF8)
        $modName = [System.IO.Path]::GetFileNameWithoutExtension($filePath)

        if ($content -match '(?m)^\s*module\s+([a-zA-Z0-9_]+)') {
            $modName = $Matches[1]
        }

        $mod = [QadavModuleInfo]::new()
        $mod.Name = $modName
        $mod.FilePath = $filePath

        # Parse imports: import TargetMod or import TargetMod as Alias
        $importMatches = [regex]::Matches($content, '(?m)^\s*import\s+([a-zA-Z0-9_:]+)(?:\s+as\s+([a-zA-Z0-9_]+))?')
        foreach ($m in $importMatches) {
            $impTarget = $m.Groups[1].Value
            $alias = if ($m.Groups[2].Success) { $m.Groups[2].Value } else { $impTarget }
            if ($mod.ImportAliases.ContainsKey($alias) -and $mod.ImportAliases[$alias] -ne $impTarget) {
                throw "Module Resolver Error: Import alias collision: Alias '$alias' in module '$modName' is already bound to '$($mod.ImportAliases[$alias])'"
            }
            $mod.Imports += $impTarget
            $mod.ImportAliases[$alias] = $impTarget
            $rootDep = ($impTarget -split '::')[0]
            if ($rootDep -ne $modName -and (-not ($mod.Dependencies -contains $rootDep))) {
                $mod.Dependencies += $rootDep
            }
        }

        # Parse exported processes
        $exportMatches = [regex]::Matches($content, '(?m)^\s*export\s+process\s+([a-zA-Z0-9_]+)')
        foreach ($m in $exportMatches) {
            $symName = $m.Groups[1].Value
            if ($mod.ExportedSymbols.ContainsKey($symName)) {
                throw "Module Resolver Error: Duplicate export symbol '$symName' in module '$modName'"
            }
            $mod.ExportedSymbols[$symName] = @{
                Name    = $symName
                Params  = ""
                RetType = ""
            }
        }

        # Parse private processes
        $procMatches = [regex]::Matches($content, '(?m)^\s*(?!export\s+)process\s+([a-zA-Z0-9_]+)')
        foreach ($m in $procMatches) {
            $symName = $m.Groups[1].Value
            if (-not $mod.ExportedSymbols.ContainsKey($symName)) {
                $mod.PrivateSymbols[$symName] = @{
                    Name    = $symName
                    Params  = ""
                    RetType = ""
                }
            }
        }

        $mod.NormalizedSource = $content
        return $mod
    }

    [void]AddModule([string]$filePath) {
        $mod = $this.ParseModule($filePath)
        if ($this.Modules.ContainsKey($mod.Name)) {
            throw "Module Resolver Error: Duplicate module name '$($mod.Name)'"
        }
        $this.Modules[$mod.Name] = $mod
    }

    # Tarjan / DFS Topological Sort with cycle detection
    [void]ComputeTopologicalOrder() {
        $visited = @{}
        $visiting = @{}
        $this.TopologicalOrder.Clear()

        foreach ($modName in $this.Modules.Keys) {
            if (-not $visited.ContainsKey($modName)) {
                $this.DfsTopoSort($modName, $visited, $visiting)
            }
        }
    }

    [void]DfsTopoSort([string]$modName, [hashtable]$visited, [hashtable]$visiting) {
        if ($visiting.ContainsKey($modName)) {
            throw "Module Resolver Error: Circular module dependency detected involving '$modName'"
        }
        if ($visited.ContainsKey($modName)) {
            return
        }

        $visiting[$modName] = $true

        if ($this.Modules.ContainsKey($modName)) {
            $mod = $this.Modules[$modName]
            foreach ($dep in $mod.Dependencies) {
                if (-not $this.Modules.ContainsKey($dep)) {
                    throw "Module Resolver Error: Unresolved module dependency '$dep' required by '$modName'"
                }
                $this.DfsTopoSort($dep, $visited, $visiting)
            }
        }

        $visiting.Remove($modName)
        $visited[$modName] = $true
        $this.TopologicalOrder.Add($modName)
    }

    # Resolves and combines modules into a single compilation unit
    [string]BundleCompilationUnit([string]$entryModuleName) {
        if (-not $this.Modules.ContainsKey($entryModuleName)) {
            throw "Module Resolver Error: Entry module '$entryModuleName' not found in module registry"
        }

        $this.ComputeTopologicalOrder()

        $bundledLines = [System.Collections.Generic.List[string]]::new()
        $bundledLines.Add("// Bundled Qadav Compilation Unit: Entry = $entryModuleName")
        $bundledLines.Add("// Topological Order: " + ($this.TopologicalOrder -join " -> "))

        foreach ($modName in $this.TopologicalOrder) {
            $mod = $this.Modules[$modName]
            $bundledLines.Add("// ===========================================================================")
            $bundledLines.Add("// Module: $modName ($($mod.FilePath))")
            $bundledLines.Add("// ===========================================================================")

            $lines = $mod.NormalizedSource -split "`r?`n"
            foreach ($line in $lines) {
                $t = $line.Trim()
                # Skip module and import declarations in bundled source
                if ($t -match '^\s*module\s+' -or $t -match '^\s*import\s+') {
                    continue
                }

                # Rewrite export process into standard process with module prefix if not entry
                if ($t -match '^\s*export\s+process\s+([a-zA-Z0-9_]+)') {
                    $sym = $Matches[1]
                    if ($modName -ne $entryModuleName) {
                        $rewritten = $line -replace ('export\s+process\s+' + $sym), ("process " + $modName + "_" + $sym)
                        $bundledLines.Add($rewritten)
                        continue
                    } else {
                        $rewritten = $line -replace 'export\s+process', 'process'
                        $bundledLines.Add($rewritten)
                        continue
                    }
                }

                # Rewrite calls to imported symbols: Alias::func(...) -> TargetMod_func(...)
                $rewrittenLine = $line
                foreach ($alias in $mod.ImportAliases.Keys) {
                    $targetMod = $mod.ImportAliases[$alias]
                    $pattern = [regex]::Escape($alias) + '::([a-zA-Z0-9_]+)'
                    $symMatches = [regex]::Matches($rewrittenLine, $pattern)
                    foreach ($sm in $symMatches) {
                        $symName = $sm.Groups[1].Value
                        if ($this.Modules.ContainsKey($targetMod)) {
                            $targetModObj = $this.Modules[$targetMod]
                            if ($targetModObj.PrivateSymbols.ContainsKey($symName) -and (-not $targetModObj.ExportedSymbols.ContainsKey($symName))) {
                                throw "Module Resolver Error: Visibility violation: Symbol '$symName' in module '$targetMod' is private and cannot be accessed from module '$modName'"
                            }
                        }
                    }
                    $replacement = $targetMod + '_$1'
                    $rewrittenLine = [regex]::Replace($rewrittenLine, $pattern, $replacement)
                }

                $bundledLines.Add($rewrittenLine)
            }
        }

        return ($bundledLines -join "`n")
    }
}
