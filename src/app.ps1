
#   WinBoot Studio - bootable USB for Windows Setup, WinPE and Windows To Go (multilingual)
#   https://github.com/abdullah-erturk/
#   https://erturk-dev.netlify.app
#   Çalışmalarından faydalanılan kişiler / Based on the work of: @rpo, @freddie-o, @BAU, @abbodi1406, @mustafa-gotr (bensuslu11)
#   auto.cmd: AveYo / lzw29107 (MediaCreationTool.bat)
#   UEFI:NTFS boot image: (c) Pete Batard, GPLv2 or later - https://github.com/pbatard/uefi-ntfs
#                         (from https://github.com/pbatard/rufus/tree/master/res/uefi; only the FAT volume label is changed at write time)
#   NOTE: WinBoot-Studio.bat is a GENERATED file. Edit the parts in src\ and run src\build.ps1
#         (src\app.ps1, src\ui.cs, src\lang\*.ini, src\data\). It is UTF-8 (the launcher above reads it as UTF-8).

$AppName    = 'WinBoot Studio'
$AppVersion = '5.1'
# shown in the window: 5.0 -> v5, 5.1 -> v5.1
$AppVerText = 'v' + ($AppVersion -replace '\.0$', '')

Add-Type -AssemblyName System.Windows.Forms, System.Drawing

# Turkish and Azerbaijani casing (I <-> ı, İ <-> i) breaks case-insensitive -match / -like with ASCII patterns:
# under tr-TR 'EFI' -match 'efi' is false. The user's number and date formats are kept, with invariant casing.
# Set before any function runs (patterns are built when a function is first called); worker runspaces inherit it.
try {
    $uc = [Threading.Thread]::CurrentThread.CurrentCulture
    if ($uc.TextInfo.ToLower('I') -ne 'i') {
        $ic = [Globalization.CultureInfo]::InvariantCulture.Clone()
        $ic.NumberFormat = $uc.NumberFormat.Clone()
        try { $ic.DateTimeFormat = $uc.DateTimeFormat.Clone() } catch {}
        [Threading.Thread]::CurrentThread.CurrentCulture = $ic
        [Globalization.CultureInfo]::DefaultThreadCurrentCulture = $ic
    }
} catch {}
try { [System.Windows.Forms.Application]::EnableVisualStyles() } catch {}
try { [System.Windows.Forms.Application]::SetCompatibleTextRenderingDefault($false) } catch {}

#region ---------------------------------------------------------------- Language
# texts: src\lang\*.ini, inserted by build.ps1
$Lang = @{}
@@LANGUAGES@@
$RegPath    = 'HKCU:\Software\abdullah-erturk\WinBootStudio'
$RegPathOld = 'HKCU:\Software\abdullah-erturk\Win10SetupDisk'     # settings of the old "Win10+ Setup Disk" are still read
function Get-Setting([string]$Name, $Default) {
    foreach ($rp in $RegPath, $RegPathOld) {
        try { $v = (Get-ItemProperty -Path $rp -Name $Name -ErrorAction Stop).$Name; if ($null -ne $v) { return $v } } catch {}
    }
    return $Default
}
function Set-Setting([string]$Name, $Value) {
    try {
        if (!(Test-Path $RegPath)) { New-Item -Path $RegPath -Force | Out-Null }
        Set-ItemProperty -Path $RegPath -Name $Name -Value $Value
    } catch {}
}

# default language: the Windows display language when a matching lang\<code>.ini was built in (e.g. pt-BR, then pt), else English
$defLang = 'en'
$uic = Get-UICulture
foreach ($c in $uic.Name.ToLowerInvariant(), $uic.TwoLetterISOLanguageName.ToLowerInvariant()) {
    if ($Lang.ContainsKey($c)) { $defLang = $c; break }
}
$savedLang = [string](Get-Setting 'Language' $defLang)
if (-not $Lang.ContainsKey($savedLang)) { $savedLang = $defLang }

$App = @{
    Lang       = $savedLang
    Busy       = $false
    ImagePath  = $null
    IsIso      = $false
    IsWim      = $false
    Scan       = $null
    Extras     = @()          # extra WinPE ISOs for the boot menu (Get-XpInfo results)
    XpDefault  = $null        # path of the extra ISO that boots by default ($null: the main image)
    XpTimeout  = 30           # boot menu wait in seconds (0: no menu)
    XpMainName = $null        # boot menu name of the main image ($null: Get-XpMainDefault)
    LastFolder = $null        # where the folder dialog opens next time
    Devices    = @()
    Worker     = $null
    OnDone     = $null
    JobStart   = Get-Date
    CloseAfter = $false
    DevPending = $null
    LogShown   = $false
    UX         = @{ Req = $true; MSA = $true; Local = $false; LocalName = $env:USERNAME; Regional = $false
                    Privacy = $false; BitLocker = $false; San = $false; Custom = $false; CustomPath = ''
                    Drivers = $false; DrvPath = ''; DrvHost = $false }
    UB         = $null        # last settings of the AutoUnattend.xml builder
    DropTo     = $null        # the open dialog that takes dropped files: @{ Form; Add = { param($paths) } }
}

function T([string]$Key) {
    $s = $Lang[$App.Lang][$Key]
    if ($null -eq $s) { $s = $Lang.en[$Key] }
    if ($null -eq $s) { $s = $Key }
    if ($args.Count) { return ($s -f $args) }
    return $s
}
#endregion

#region ---------------------------------------------------------------- Admin check
$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $IsAdmin) {
    if ($env:WTG_ARGS -match 'UAC_ERROR') {
        [void][System.Windows.Forms.MessageBox]::Show((T 'uacFail'), $AppName, 'OK', 'Error')
        exit
    }
    try {
        if ($env:WTG_SCRIPT) {
            Start-Process -FilePath $env:WTG_SCRIPT -ArgumentList 'UAC_ERROR' -Verb RunAs
        } elseif ($PSCommandPath) {
            Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
        }
    } catch {
        [void][System.Windows.Forms.MessageBox]::Show((T 'uacFail'), $AppName, 'OK', 'Error')
    }
    exit
}
#endregion

#region ---------------------------------------------------------------- User interface library (C#)
$UiSource = @'
@@UI_CS@@
'@

try {
    Add-Type -TypeDefinition $UiSource -ReferencedAssemblies System.Windows.Forms, System.Drawing -Language CSharp -ErrorAction Stop
} catch {
    [void][System.Windows.Forms.MessageBox]::Show(((T 'uiFail') + "`n`n" + $_.Exception.Message), $AppName, 'OK', 'Error')
    exit
}
[W10SD.Theme]::Init(800, 682)
# light or dark colours (the sun / moon button of the main window)
if ([string](Get-Setting 'Theme' 'dark') -eq 'light') { [W10SD.Theme]::SetPalette($true) }
#endregion

#region ---------------------------------------------------------------- Embedded data
# https://github.com/lzw29107/MediaCreationTool.bat/blob/main/bypass11/auto.cmd  (Base64)
$AutoCmdB64 = @"
@@AUTOCMD_BASE64@@
"@ -replace '\s', ''

# UEFI:NTFS boot partition image (FAT12, 1 MiB) - https://github.com/pbatard/uefi-ntfs (GPLv2+)
# unmodified copy of https://github.com/pbatard/rufus/raw/master/res/uefi/uefi-ntfs.img, GZip + Base64
$UefiNtfsSha256 = '@@UEFINTFS_SHA256@@'
$UefiNtfsB64 = @"
@@UEFINTFS_BASE64@@
"@
#endregion

#region ---------------------------------------------------------------- Background worker (runs in its own runspace)
$sync = [hashtable]::Synchronized(@{
    Log = New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
})

# The BCD store the BIOS bootmgr of an image reads, relative to its root ($null: none). Normally \boot\bcd; some
# WinPE builds (Sergei Strelec: \SSTR\BCD, Nasiboot: \Efi\Fonts\BCD) use a patched bootmgr that reads another one.
# Such a store sits next to a copy of the root bootmgr, which backups and other BCD files do not.
$FindBiosBcd = {
    param([string]$Root)
    $Root = $Root.TrimEnd('\')
    if (Test-Path -LiteralPath "$Root\boot\bcd" -PathType Leaf) { return 'boot\bcd' }
    $bm = Get-Item -LiteralPath "$Root\bootmgr" -Force -ErrorAction SilentlyContinue
    if (-not $bm -or $bm.PSIsContainer) { return $null }
    $rel = @(foreach ($f in @(Get-ChildItem -LiteralPath "$Root\" -Recurse -File -Force -Filter 'bcd' -ErrorAction SilentlyContinue)) {
        if ($f.Name -ine 'bcd') { continue }
        $r = $f.FullName.Substring($Root.Length + 1)
        if ($r -match '^efi\\microsoft\\boot\\' -or $r -notmatch '\\') { continue }
        $twin = Get-Item -LiteralPath (Join-Path $f.DirectoryName 'bootmgr') -Force -ErrorAction SilentlyContinue
        if ($twin -and -not $twin.PSIsContainer -and $twin.Length -eq $bm.Length) { $r }
    })
    if ($rel.Count) { return (@($rel | Sort-Object Length))[0] }
    return $null
}
${function:Find-BiosBcd} = $FindBiosBcd

# \WinBoot\extras\<id>.lst on the main partition: one file per extra ISO, written when the ISO is put on the drive, so it
# can be taken off again later. Bcd = its boot menu entries (fw|{id}), File = files it brought (side|path, side = boot or
# main partition), Shared = files it needs that were already there (another ISO's, which keep it when that ISO is removed).
$ReadXpManifest = {
    param([string]$Path)
    $m = [pscustomobject]@{ Path = $Path; Name = ''; Source = ''; IsWin = $false; Added = ''; Order = 999; Dirty = $false
                            Bcd = ([System.Collections.Generic.List[object]]::new()); Files = ([System.Collections.Generic.List[object]]::new())
                            Shared = ([System.Collections.Generic.List[object]]::new()) }
    foreach ($l in [IO.File]::ReadAllLines($Path, [Text.Encoding]::UTF8)) {
        $k = $l.IndexOf('='); if ($k -lt 1) { continue }
        $n = $l.Substring(0, $k).Trim(); $v = $l.Substring($k + 1)
        $a = $v.Split([char[]]'|', 2)
        switch ($n) {
            'Name'   { $m.Name = $v }
            'Source' { $m.Source = $v }
            'IsWin'  { $m.IsWin = $v -eq '1' }
            'Added'  { $m.Added = $v }
            'Order'  { $o = 0; if ([int]::TryParse($v, [ref]$o)) { $m.Order = $o } }
            'Bcd'    { if ($a.Count -eq 2) { $m.Bcd.Add([pscustomobject]@{ Fw = $a[0]; Id = $a[1] }) } }
            'File'   { if ($a.Count -eq 2) { $m.Files.Add([pscustomobject]@{ Side = $a[0]; Rel = $a[1] }) } }
            'Shared' { if ($a.Count -eq 2) { $m.Shared.Add([pscustomobject]@{ Side = $a[0]; Rel = $a[1] }) } }
        }
    }
    return $m
}
${function:Read-XpManifest} = $ReadXpManifest

# the boot menu of another disk (a Windows To Go drive, a VHD with Windows): its UEFI store (\EFI\Microsoft\Boot\BCD) and
# BIOS store (\Boot\BCD), looked for on its partitions. The EFI system / active partition has no letter on a Windows To Go
# drive; it gets one for the time it is used, and Close-PeStores takes it away again.
$OpenPeStores = {
    param([int]$Disk)
    $r = [pscustomobject]@{ Disk = $Disk; Uefi = $null; Bios = $null; Timeout = $null; Opened = ([System.Collections.Generic.List[object]]::new()) }
    $dp = {
        param([string[]]$Lines)
        $f = Join-Path $env:TEMP ('w10sd_dp_{0}.txt' -f [guid]::NewGuid().ToString('N'))
        [IO.File]::WriteAllLines($f, $Lines)
        try { [void](& "$env:windir\System32\diskpart.exe" /s $f 2>&1) } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
    }
    foreach ($p in @(Get-Partition -DiskNumber $Disk -ErrorAction SilentlyContinue | Sort-Object Offset)) {
        if ($r.Uefi -and $r.Bios) { break }
        $new = $false
        if ([int]$p.DriveLetter -eq 0) {
            $sys = ([string]$p.GptType -eq '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}') -or ([int]$p.MbrType -eq 0xEF) -or [bool]$p.IsActive
            if (-not $sys) { continue }
            try { Add-PartitionAccessPath -DiskNumber $Disk -PartitionNumber $p.PartitionNumber -AssignDriveLetter -ErrorAction Stop } catch {
                # an EFI system partition only takes a letter through diskpart
                & $dp @("select disk $Disk", "select partition $($p.PartitionNumber)", 'assign', 'exit')
            }
            for ($i = 0; $i -lt 40; $i++) {
                $p = Get-Partition -DiskNumber $Disk -PartitionNumber $p.PartitionNumber
                if ([int]$p.DriveLetter -ne 0) { break }
                Start-Sleep -Milliseconds 250
            }
            if ([int]$p.DriveLetter -eq 0) { continue }
            $new = $true
        }
        $L = "$($p.DriveLetter):"
        $used = $false
        if (-not $r.Uefi -and (Test-Path -LiteralPath "$L\EFI\Microsoft\Boot\BCD" -PathType Leaf)) { $r.Uefi = "$L\EFI\Microsoft\Boot\BCD"; $used = $true }
        if (-not $r.Bios -and (Test-Path -LiteralPath "$L\Boot\BCD" -PathType Leaf)) { $r.Bios = "$L\Boot\BCD"; $used = $true }
        if ($new) {
            $q = [pscustomobject]@{ Part = [int]$p.PartitionNumber; Letter = $L }
            if ($used) { $r.Opened.Add($q) } else { Close-PeStores ([pscustomobject]@{ Disk = $Disk; Uefi = $null; Bios = $null; Opened = @($q) }) }
        }
    }
    foreach ($s in @($r.Uefi, $r.Bios)) {
        if (-not $s) { continue }
        $out = (& "$env:windir\System32\bcdedit.exe" /store $s /enum '{bootmgr}' /v 2>&1 | Out-String)
        if ($LASTEXITCODE -eq 0 -and $out -match '(?m)^timeout\s+(\d+)') { $r.Timeout = [int]$Matches[1]; break }
    }
    return $r
}
$ClosePeStores = {
    param($S)
    if (-not $S) { return }
    # bcdedit's log files next to the stores
    foreach ($sf in @($S.Uefi, $S.Bios)) { if ($sf) { Remove-Item "$sf.*" -Force -ErrorAction SilentlyContinue } }
    foreach ($q in @($S.Opened)) {
        try { Remove-PartitionAccessPath -DiskNumber $S.Disk -PartitionNumber $q.Part -AccessPath "$($q.Letter)\" -ErrorAction Stop }
        catch {
            $f = Join-Path $env:TEMP ('w10sd_dp_{0}.txt' -f [guid]::NewGuid().ToString('N'))
            [IO.File]::WriteAllLines($f, [string[]]@("select disk $($S.Disk)", "select partition $($q.Part)", "remove letter=$($q.Letter[0])", 'exit'))
            try { [void](& "$env:windir\System32\diskpart.exe" /s $f 2>&1) } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
        }
    }
}
${function:Open-PeStores} = $OpenPeStores
${function:Close-PeStores} = $ClosePeStores

# Strict check for a standalone WinPE .wim (used both as main image and as an extra WinPE).
# Blocks: non-WIMs, non-bootable WIMs (BootIndex 0), WIMs inside an ISO / WinPE package folder tree,
# Windows Setup boot.wim (any language), and known external-folder-dependent WinPE suites (Strelec, Hiren's, etc.).
$TestStandaloneWim = {
    param([string]$Path)
    $r = [pscustomobject]@{
        Ok = $false; ErrKey = $null; ErrArgs = @()
        Index = 0; Arch = ''; Name = ''; Size = 0.0
        HasBios = $false; HasUefi = $false
        BiosPath = '\Windows\System32\winload.exe'; UefiPath = '\Windows\System32\winload.efi'
    }
    try {
        if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { $r.ErrKey = 'errPbWim'; return $r }
        $fs = [IO.File]::OpenRead($Path)
        try { $hd = New-Object byte[] 124; [void]$fs.Read($hd, 0, 124); $r.Size = [double]$fs.Length } finally { $fs.Dispose() }
        if ([Text.Encoding]::ASCII.GetString($hd, 0, 5) -ne 'MSWIM') { $r.ErrKey = 'errPbWim'; return $r }
        $r.Index = [int][BitConverter]::ToUInt32($hd, 0x78)
        if ($r.Index -lt 1) { $r.ErrKey = 'errPbBoot'; return $r }

        # 1. Folder context: block WIMs sitting inside an extracted/mounted ISO or multi-folder WinPE package
        $dir = Split-Path $Path -Parent
        $parent = $null; if ($dir) { $parent = Split-Path $dir -Parent }
        $isOs = { param($p) [bool]($p -and (Test-Path -LiteralPath (Join-Path $p 'Windows\System32\ntoskrnl.exe') -PathType Leaf)) }
        $pkgHit = $null
        if ($dir -and -not (& $isOs $dir)) {
            foreach ($f in 'install.wim', 'install.esd', 'install.swm', 'bootmgr', 'bootmgr.efi', 'BCD', 'menu.lst', 'grldr', 'setup.exe', 'HBCD_PE.ini') {
                if (Test-Path -LiteralPath (Join-Path $dir $f) -PathType Leaf) { $pkgHit = $f; break }
            }
            if (-not $pkgHit) {
                foreach ($d in 'MInst', 'HBCD', 'SSTR', 'DLC1', 'PETools', 'PApps') {
                    if (Test-Path -LiteralPath (Join-Path $dir $d) -PathType Container) { $pkgHit = "$d\"; break }
                }
            }
            if (-not $pkgHit -and (Test-Path -LiteralPath (Join-Path $dir 'efi\boot') -PathType Container) -and
                @(Get-ChildItem -LiteralPath (Join-Path $dir 'efi\boot') -Filter 'boot*.efi' -File -Force -ErrorAction SilentlyContinue).Count) {
                $pkgHit = 'efi\boot\'
            }
        }
        if (-not $pkgHit -and $parent -and -not (& $isOs $parent)) {
            foreach ($f in 'bootmgr', 'bootmgr.efi', 'setup.exe', 'HBCD_PE.ini', 'menu.lst', 'grldr', 'sources\install.wim', 'sources\install.esd') {
                if (Test-Path -LiteralPath (Join-Path $parent $f) -PathType Leaf) { $pkgHit = $f; break }
            }
            if (-not $pkgHit -and (Test-Path -LiteralPath (Join-Path $parent 'efi\boot') -PathType Container) -and
                @(Get-ChildItem -LiteralPath (Join-Path $parent 'efi\boot') -Filter 'boot*.efi' -File -Force -ErrorAction SilentlyContinue).Count) {
                $pkgHit = 'efi\boot\'
            }
        }
        if ($pkgHit) { $r.ErrKey = 'errWimPkg'; $r.ErrArgs = @($pkgHit); return $r }

        # 2. WIM XML metadata (no mount): architecture, Setup detection, known external-folder WinPE suites
        $imgs = @(Get-WindowsImage -ImagePath $Path -ErrorAction Stop)
        $im = Get-WindowsImage -ImagePath $Path -Index $r.Index -ErrorAction Stop
        $r.Arch = switch ([int]$im.Architecture) { 0 { 'x86' } 9 { 'amd64' } 12 { 'arm64' } default { '' } }
        if (-not $r.Arch) { $r.ErrKey = 'errPbBoot'; return $r }
        $r.Name = ([string]$im.ImageName).Trim()
        foreach ($x in $imgs) {
            if (([string]$x.ImageName -match '(?i)\bWindows\s+Setup\b') -or ([string]$x.ImageDescription -match '(?i)\bWindows\s+Setup\b')) {
                $r.ErrKey = 'errWimSetup'; return $r
            }
        }
        if ([string]$im.ImageFlags -eq '2') { $r.ErrKey = 'errWimSetup'; return $r }

        $suiteRx = '(?i)(strelec|sergei|sstr|hiren|hbcd|dlc\s*boot|dlc1|medicat|gandalf|bob\.?omb|nasiboot|nhv\s*boot|ankh\s*tech|kyhi|phoenix\s*pe)'
        $baseName = [IO.Path]::GetFileNameWithoutExtension($Path)
        foreach ($txt in $baseName, $r.Name, ([string]$im.ImageDescription)) {
            if ($txt -and $txt -match $suiteRx) {
                $r.ErrKey = 'errWimExtPkg'; $r.ErrArgs = @($Matches[1]); return $r
            }
        }

        # 3. DISM file listing (no mount): verify winload.exe / winload.efi, catch localized Setup boot.wim and embedded suite markers
        $si = New-Object System.Diagnostics.ProcessStartInfo -Property @{
            FileName = "$env:windir\System32\dism.exe"; Arguments = "/English /List-Image /ImageFile:`"$Path`" /Index:$($r.Index)"
            UseShellExecute = $false; RedirectStandardOutput = $true; RedirectStandardError = $true; CreateNoWindow = $true
        }
        $pr = [System.Diagnostics.Process]::Start($si)
        $errTask = $pr.StandardError.ReadToEndAsync()
        $out = $pr.StandardOutput.ReadToEnd(); $pr.WaitForExit(); [void]$errTask.Result
        if ($pr.ExitCode -ne 0) { $r.ErrKey = 'errPbWim'; return $r }

        $biosBoot = $false; $biosSys = $false; $uefiBoot = $false; $uefiSys = $false
        $fileSuiteRx = '(?i)(^|\\)(SSTR|HBCD[^\\]*|DLC1|MInst|Strelec[^\\]*|Hiren[^\\]*|MediCat[^\\]*|Gandalf[^\\]*|NasiBoot[^\\]*|NHVBoot[^\\]*|AnkhTech[^\\]*|Bob\.?Omb[^\\]*|PhoenixPE[^\\]*)(\\|$)'
        foreach ($line in ($out -split "`r?`n")) {
            $rel = $line.Trim().Trim('\')
            if (-not $rel) { continue }
            if ($rel -ieq 'setup.exe' -or $rel -ieq 'sources\setup.exe') { $r.ErrKey = 'errWimSetup'; return $r }
            if ($rel -match $fileSuiteRx) { $r.ErrKey = 'errWimExtPkg'; $r.ErrArgs = @($Matches[2]); return $r }
            switch ($rel.ToLowerInvariant()) {
                'windows\system32\boot\winload.exe' { $biosBoot = $true }
                'windows\system32\winload.exe'      { $biosSys  = $true }
                'windows\system32\boot\winload.efi' { $uefiBoot = $true }
                'windows\system32\winload.efi'      { $uefiSys  = $true }
            }
        }
        if ($biosBoot) { $r.HasBios = $true; $r.BiosPath = '\Windows\System32\boot\winload.exe' }
        elseif ($biosSys) { $r.HasBios = $true; $r.BiosPath = '\Windows\System32\winload.exe' }
        if ($uefiBoot) { $r.HasUefi = $true; $r.UefiPath = '\Windows\System32\boot\winload.efi' }
        elseif ($uefiSys) { $r.HasUefi = $true; $r.UefiPath = '\Windows\System32\winload.efi' }
        if (-not $r.HasBios -and -not $r.HasUefi) { $r.ErrKey = 'errPbBoot'; return $r }

        $r.Ok = $true
        return $r
    } catch {
        $r.ErrKey = 'errPbWim'; return $r
    }
}
${function:Test-StandaloneWim} = $TestStandaloneWim

$WorkerCommon = {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference    = 'SilentlyContinue'
    if ($sync.Culture) { [Threading.Thread]::CurrentThread.CurrentCulture = $sync.Culture }

    function T([string]$Key) {
        $s = $sync.Str[$Key]; if ($null -eq $s) { $s = $Key }
        if ($args.Count) { return ($s -f $args) }
        return $s
    }
    function Log([string]$Msg) { $sync.Log.Enqueue(('[{0:HH:mm:ss}] {1}' -f (Get-Date), $Msg)) }
    function Set-Step([string]$Text, [double]$Pct = -1) {
        $sync.Status = $Text; $sync.Detail = ''; $sync.Percent = $Pct; Log $Text
    }
    function Check-Cancel { if ($sync.Cancel) { throw 'WTG_CANCELLED' } }
    function Format-Bytes([double]$B) {
        if ($B -ge 1GB) { return ('{0:N2} GB' -f ($B / 1GB)) }
        return ('{0:N0} MB' -f ($B / 1MB))
    }

    function Invoke-Native([string]$Exe, [string]$Arguments) {
        $psi = New-Object System.Diagnostics.ProcessStartInfo $Exe, $Arguments
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
        $proc = [System.Diagnostics.Process]::Start($psi)
        $errTask = $proc.StandardError.ReadToEndAsync()
        $out = $proc.StandardOutput.ReadToEnd()
        $proc.WaitForExit()
        return @{ Code = $proc.ExitCode; Out = ($out + $errTask.Result) }
    }

    function Invoke-Diskpart([string[]]$Lines, [switch]$NoThrow) {
        $f = Join-Path $env:TEMP ('w10sd_dp_{0}.txt' -f [guid]::NewGuid().ToString('N'))
        [IO.File]::WriteAllLines($f, $Lines)
        try { $r = Invoke-Native "$env:windir\System32\diskpart.exe" "/s `"$f`"" }
        finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
        if ($r.Code -ne 0) {
            Log $r.Out
            if (-not $NoThrow) { throw (T 'errDiskpart' $r.Code) }
        }
    }

    function Mount-Source([string]$Path, [bool]$Iso) {
        if (-not $Iso) { return @{ Root = $Path.TrimEnd('\'); Mounted = $false; Path = $Path } }
        $img = Get-DiskImage -ImagePath $Path
        $was = [bool]$img.Attached
        if (-not $was) { Mount-DiskImage -ImagePath $Path -StorageType ISO -Access ReadOnly | Out-Null }
        $letter = $null
        for ($i = 0; $i -lt 40 -and -not $letter; $i++) {
            try { $letter = (Get-DiskImage -ImagePath $Path | Get-Volume).DriveLetter } catch {}
            if (-not $letter) { Start-Sleep -Milliseconds 250 }
        }
        if (-not $letter) {
            if (-not $was) { Dismount-DiskImage -ImagePath $Path -ErrorAction SilentlyContinue | Out-Null }
            throw (T 'errMount')
        }
        return @{ Root = "$($letter):"; Mounted = (-not $was); Path = $Path }
    }

    function Dismount-Source($Src) {
        if ($Src -and $Src.Mounted) {
            try { Dismount-DiskImage -ImagePath $Src.Path -ErrorAction Stop | Out-Null } catch {}
        }
    }

    function Wait-Letter([int]$Disk, [int]$Part) {
        for ($i = 0; $i -lt 40; $i++) {
            $pp = Get-Partition -DiskNumber $Disk -PartitionNumber $Part
            if ([int]$pp.DriveLetter -ne 0) { return [string]$pp.DriveLetter }
            if ($i -eq 8) {
                try { Add-PartitionAccessPath -DiskNumber $Disk -PartitionNumber $Part -AssignDriveLetter -ErrorAction Stop } catch {}
            }
            Start-Sleep -Milliseconds 250
        }
        throw (T 'errNoLetter')
    }

    function Write-Text([string]$Path, [string]$Text) {
        $dir = [IO.Path]::GetDirectoryName($Path)
        if (!(Test-Path -LiteralPath $dir)) { [void][IO.Directory]::CreateDirectory($dir) }
        [IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $false))
    }

    # a partition of a prepared drive opened for reading/writing: its letter, given one for this job when it has none
    # (the hidden boot partition). Close-Parts takes those letters away again.
    $opened = [System.Collections.Generic.List[object]]::new()
    function Open-Part($P) {
        if ([int]$P.DriveLetter -ne 0) { return "$($P.DriveLetter):" }
        try { Add-PartitionAccessPath -DiskNumber $P.DiskNumber -PartitionNumber $P.PartitionNumber -AssignDriveLetter -ErrorAction Stop } catch {
            # an EFI system partition only takes a letter through diskpart
            Invoke-Diskpart -NoThrow @("select disk $($P.DiskNumber)", "select partition $($P.PartitionNumber)", 'assign', 'exit')
        }
        for ($i = 0; $i -lt 40; $i++) {
            $q = Get-Partition -DiskNumber $P.DiskNumber -PartitionNumber $P.PartitionNumber
            if ([int]$q.DriveLetter -ne 0) {
                $opened.Add($q)
                Log (T 'logIsoOpen' $q.PartitionNumber "$($q.DriveLetter):")
                return "$($q.DriveLetter):"
            }
            Start-Sleep -Milliseconds 250
        }
        throw (T 'errNoLetter')
    }
    function Close-Parts {
        foreach ($q in $opened) {
            $l = "$($q.DriveLetter):"
            try { Remove-PartitionAccessPath -DiskNumber $q.DiskNumber -PartitionNumber $q.PartitionNumber -AccessPath "$l\" -ErrorAction Stop }
            catch { Invoke-Diskpart -NoThrow @("select disk $($q.DiskNumber)", "select partition $($q.PartitionNumber)", "remove letter=$($l[0])", 'exit') }
        }
        $opened.Clear()
    }
}

$WorkerScan = {
    $Prm = $sync.Params
    $src = $null
    try {
        Set-Step (T 'stScan')
        if ($Prm.IsWim) {
            $w = Test-StandaloneWim $Prm.ImagePath
            if (-not $w.Ok) { $ea = @($w.ErrArgs); throw (T $w.ErrKey @ea) }
            $hostArch = 'amd64'
            if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { $hostArch = 'arm64' }
            elseif ($env:PROCESSOR_ARCHITECTURE -eq 'x86' -and -not $env:PROCESSOR_ARCHITEW6432) { $hostArch = 'x86' }
            $sdiOk = (Test-Path -LiteralPath "$env:windir\Boot\DVD\EFI\boot.sdi" -PathType Leaf) -or (Test-Path -LiteralPath "$env:windir\Boot\DVD\PCAT\boot.sdi" -PathType Leaf)
            if (-not $sdiOk) { throw (T 'errPbSdi') }
            $canBios = $w.HasBios -and ($w.Arch -in 'x86', 'amd64') -and (Test-Path -LiteralPath "$env:windir\Boot\PCAT\bootmgr" -PathType Leaf)
            $canUefi = $w.HasUefi -and ($w.Arch -eq $hostArch) -and (Test-Path -LiteralPath "$env:windir\Boot\EFI\bootmgfw.efi" -PathType Leaf)
            if (-not $canBios -and -not $canUefi) { throw (T 'errWimNoBoot' $w.Arch $hostArch) }
            $sync.Scan = [pscustomobject]@{
                Kind = 'winpe'; IsWim = $true; InstallRel = $null; Editions = @(); Arch = $w.Arch; Build = 0; Version = ''
                Label = [IO.Path]::GetFileNameWithoutExtension($Prm.ImagePath)
                TotalSize = ($w.Size + 24MB); MaxFile = $w.Size; BootMax = $w.Size; FileCount = 1
                HasBcdBios = $canBios; HasBcdUefi = $canUefi
                WimInfo = [pscustomobject]@{
                    Index = $w.Index; Arch = $w.Arch; Name = $w.Name; HostArch = $hostArch
                    CanBios = $canBios; CanUefi = $canUefi; BiosPath = $w.BiosPath; UefiPath = $w.UefiPath
                }
            }
            $sync.Result = 'ok'
            return
        }
        $src  = Mount-Source $Prm.ImagePath $Prm.IsIso
        $root = $src.Root

        $rel = $null
        foreach ($n in 'install.wim', 'install.esd', 'install.swm') {
            if (Test-Path -LiteralPath "$root\sources\$n") { $rel = "sources\$n"; break }
        }
        if ($rel -like '*.swm') { throw (T 'errSwm') }

        $files   = @(Get-ChildItem -LiteralPath "$root\" -Recurse -File -Force)
        $total   = [double]($files | Measure-Object -Property Length -Sum).Sum
        $maxFile = [double]($files | Measure-Object -Property Length -Maximum).Maximum
        $hasBootWim = Test-Path -LiteralPath "$root\sources\boot.wim"
        $hasBootmgr = Test-Path -LiteralPath "$root\bootmgr"
        $efiLoaders = @(Get-ChildItem -LiteralPath "$root\efi\boot" -Filter 'boot*.efi' -File -Force -ErrorAction SilentlyContinue)
        $bootable = $hasBootmgr -or $efiLoaders.Count -gt 0

        if ($rel -and $hasBootWim -and $bootable) { $kind = 'windows' }
        elseif ($rel) { $kind = 'wimonly' }
        elseif ($bootable) { $kind = 'winpe' }
        else { throw (T 'errNotBootable') }

        $bootMax = 0.0
        if ($kind -eq 'windows') { $bootMax = [double](Get-Item -LiteralPath "$root\sources\boot.wim").Length }

        $arch = 'amd64'; $build = 0; $version = ''; $eds = @()
        if ($rel) {
            $imgs = @(Get-WindowsImage -ImagePath "$root\$rel")
            $info = Get-WindowsImage -ImagePath "$root\$rel" -Index $imgs[0].ImageIndex
            $arch = switch ([int]$info.Architecture) { 0 { 'x86' } 9 { 'amd64' } 12 { 'arm64' } default { 'amd64' } }
            $version = [string]$info.Version
            try { $build = ([version]$info.Version).Build } catch {}
            $eds = @(foreach ($i in $imgs) {
                [pscustomobject]@{ Index = [int]$i.ImageIndex; Name = ([string]$i.ImageName).Trim(); Size = [double]$i.ImageSize }
            })
        } else {
            $names = @($efiLoaders | ForEach-Object { $_.Name.ToLower() })
            if ($names -contains 'bootx64.efi') { $arch = 'amd64' }
            elseif ($names -contains 'bootaa64.efi') { $arch = 'arm64' }
            elseif ($names -contains 'bootia32.efi') { $arch = 'x86' }
        }

        $label = ''
        # an ISO, or a drive root (a mounted ISO or a DVD): the volume label; a folder: its name
        if ($Prm.IsIso -or $root -match '^[A-Za-z]:$') { try { $label = (Get-Volume -DriveLetter $root[0]).FileSystemLabel } catch {} }
        else { $label = Split-Path $root -Leaf }

        $sync.Scan = [pscustomobject]@{
            Kind = $kind; InstallRel = $rel; Editions = $eds; Arch = $arch; Build = $build; Version = $version
            Label = $label; TotalSize = $total; MaxFile = $maxFile; BootMax = $bootMax; FileCount = $files.Count
            HasBcdBios = [bool](Find-BiosBcd $root); HasBcdUefi = (Test-Path -LiteralPath "$root\efi\microsoft\boot\bcd")
        }
        $sync.Result = 'ok'
    } catch {
        $sync.Result = 'error'; $sync.Error = $_.Exception.Message; Log ('ERROR: ' + $_.Exception.Message)
    } finally {
        Dismount-Source $src
        $sync.Done = $true
    }
}

# functions of the jobs that copy to a drive (make it, add / remove extra ISOs)
$WorkerLib = {
    function Copy-WithProgress($Jobs) {
        $total = 0.0
        foreach ($j in $Jobs) { $total += $j.File.Length }
        if ($total -le 0) { $total = 1 }
        $done = 0.0; $last = -1000; $blocked = 0
        $buf = New-Object byte[] (4MB)
        $dirs = @{}
        $tmpRoot = ([IO.Path]::GetFullPath($env:TEMP)).TrimEnd('\') + '\'
        $sw = [Diagnostics.Stopwatch]::StartNew()
        foreach ($j in $Jobs) {
            Check-Cancel
            $dir = [IO.Path]::GetDirectoryName($j.Dest)
            if (!(Test-Path -LiteralPath $dir)) { [void][IO.Directory]::CreateDirectory($dir) }
            $sd = $j.File.DirectoryName
            if ($sd -and -not $sd.StartsWith($tmpRoot, [StringComparison]::OrdinalIgnoreCase)) {
                $dd = $dir
                while ($dd -and $sd -and $dd.Length -gt 3 -and $sd.Length -gt 3 -and -not $dirs.ContainsKey($dd)) {
                    if ([IO.Path]::GetFileName($dd) -ine [IO.Path]::GetFileName($sd)) { break }
                    $dirs[$dd] = $sd
                    $dd = [IO.Path]::GetDirectoryName($dd)
                    $sd = [IO.Path]::GetDirectoryName($sd)
                }
            }
            Log (T 'logCopy' $j.Dest)
            # a file the antivirus does not let us read (ERROR_VIRUS_INFECTED / ERROR_VIRUS_DELETED, e.g. a tool inside
            # a WinPE ISO seen as unwanted software) is left out and logged; the job goes on. Some antivirus programs
            # answer with ERROR_ACCESS_DENIED instead: on a mounted ISO (read-only, no permissions) that can only be
            # them, so there it counts too - elsewhere (e.g. the changed boot.wim in %TEMP%) it stays an error.
            try { $in = [IO.File]::OpenRead($j.File.FullName) }
            catch {
                $av = $false; $denied = $false; $ex = $_.Exception
                while ($ex) {
                    if ($ex.HResult -eq -2147024671 -or $ex.HResult -eq -2147024670) { $av = $true }
                    if ($ex.HResult -eq -2147024891) { $denied = $true }
                    $ex = $ex.InnerException
                }
                if ($denied -and -not $av) {
                    try { $av = ([IO.DriveInfo]([IO.Path]::GetPathRoot($j.File.FullName))).DriveType -eq [IO.DriveType]::CDRom } catch {}
                }
                if (-not $av) { throw }
                Log (T 'logCopyBlocked' $j.File.FullName)
                $blocked++; $done += $j.File.Length
                continue
            }
            try {
                $out = [IO.File]::Create($j.Dest)
                try {
                    while (($n = $in.Read($buf, 0, $buf.Length)) -gt 0) {
                        Check-Cancel
                        $out.Write($buf, 0, $n)
                        $done += $n
                        if ($sw.ElapsedMilliseconds - $last -ge 200) {
                            $last = $sw.ElapsedMilliseconds
                            $eta  = '--:--:--'
                            if ($done -gt 0 -and $sw.Elapsed.TotalSeconds -gt 1) {
                                $rem = ($total - $done) / ($done / $sw.Elapsed.TotalSeconds)
                                $eta = [TimeSpan]::FromSeconds([math]::Round($rem)).ToString('hh\:mm\:ss')
                            }
                            $sync.Percent = $done * 100 / $total
                            $sync.Detail  = T 'dtCopy' $j.File.Name $eta
                        }
                    }
                } finally { $out.Dispose() }
                try {
                    [IO.File]::SetCreationTimeUtc($j.Dest, $j.File.CreationTimeUtc)
                    [IO.File]::SetLastWriteTimeUtc($j.Dest, $j.File.LastWriteTimeUtc)
                } catch {}
            } finally { $in.Dispose() }
        }
        foreach ($dd in @($dirs.Keys | Sort-Object { $_.Length } -Descending)) {
            try {
                $di = [IO.DirectoryInfo]$dirs[$dd]
                [IO.Directory]::SetCreationTimeUtc($dd, $di.CreationTimeUtc)
                [IO.Directory]::SetLastWriteTimeUtc($dd, $di.LastWriteTimeUtc)
            } catch {}
        }
        $sync.Percent = 100
        $sync.Detail = ''
        if ($blocked) { Log (T 'logCopyBlockedSum' $blocked); $sync.DoneText = T 'stDoneBlocked' $blocked; $sync.DoneWarn = $true }
    }

    # Windows 11 requirement bypass written straight into the registry of the Windows Setup image in boot.wim
    # (like Rufus). Works even when Windows Setup does not read AutoUnattend.xml; the unattend entries stay as a
    # fallback. The ISO is never touched: a copy of boot.wim in %TEMP% is changed and that copy goes to the drive.
    # Returns the changed copy (FileInfo), or $null when it could not be done (the copy then uses the original file).
    # With $Tag (a Windows Setup ISO added as an extra): Setup is started through X:\sources\wbs_setup.cmd, which looks
    # for \sources\<Tag>\sources\<Inst> on every drive and runs the setup.exe in that folder (a copy of the ISO's sources
    # folder): so several Windows Setup ISOs can be on one drive, each one installing its own install.wim/esd.
    $BootWim = @{ Dir = $null; Mount = $null; Mounted = $false; Hive = $null; Keep = (New-Object System.Collections.Generic.List[string]) }
    function Edit-BootWim([string]$Wim, [bool]$Bypass = $true, [string]$Tag = '', [string]$Inst = '') {
        $BootWim.Dir = Join-Path $env:TEMP ('wbs_' + [guid]::NewGuid().ToString('N'))
        $BootWim.Mount = Join-Path $BootWim.Dir 'mount'
        try {
            $len = (Get-Item -LiteralPath $Wim).Length
            $free = [double](Get-PSDrive -Name $env:TEMP[0] -ErrorAction Stop).Free
            if ($free -lt ($len * 4 + 1GB)) { Log (T 'logBootWimSpace' ($env:TEMP[0] + ':')); return $null }
            [void][IO.Directory]::CreateDirectory($BootWim.Mount)
            $copy = Join-Path $BootWim.Dir 'boot.wim'
            Copy-Item -LiteralPath $Wim -Destination $copy -Force
            Set-ItemProperty -LiteralPath $copy -Name IsReadOnly -Value $false
            $imgs = @(Get-WindowsImage -ImagePath $copy)
            $idx = $imgs[-1].ImageIndex
            foreach ($i in $imgs) { if ([string]$i.ImageName -match 'Setup') { $idx = $i.ImageIndex } }
            Check-Cancel
            $r = Invoke-Native "$env:windir\System32\Dism.exe" "/English /Mount-Image /ImageFile:`"$copy`" /Index:$idx /MountDir:`"$($BootWim.Mount)`""
            if ($r.Code -ne 0) { Log $r.Out; throw (T 'errDism' $r.Code) }
            $BootWim.Mounted = $true
            Check-Cancel
            $BootWim.Hive = 'HKLM\WBS_BOOTWIM'
            $r = Invoke-Native "$env:windir\System32\reg.exe" "load $($BootWim.Hive) `"$($BootWim.Mount)\Windows\System32\config\SYSTEM`""
            if ($r.Code -ne 0) { $BootWim.Hive = $null; throw $r.Out.Trim() }
            if ($Bypass) {
                foreach ($v in 'BypassTPMCheck', 'BypassSecureBootCheck', 'BypassRAMCheck', 'BypassStorageCheck', 'BypassCPUCheck') {
                    $r = Invoke-Native "$env:windir\System32\reg.exe" "add $($BootWim.Hive)\Setup\LabConfig /v $v /t REG_DWORD /d 1 /f"
                    if ($r.Code -ne 0) { throw $r.Out.Trim() }
                }
            }
            if ($Tag) {
                $setup = 'X:\sources\setup.exe'
                $r = Invoke-Native "$env:windir\System32\reg.exe" "query $($BootWim.Hive)\Setup /v CmdLine"
                if ($r.Code -eq 0 -and $r.Out -match '(?m)CmdLine\s+REG_\w+\s+(\S.*?)\s*$') { $setup = $Matches[1] }
                if ($setup -match 'wbs_setup\.cmd') { $setup = 'X:\sources\setup.exe' }
                # the ISO's whole sources folder is in \sources\<Tag>\sources\: Setup started from there takes the
                # install image next to it (as when Setup is run from a network share)
                $want = "\sources\$Tag\sources\$Inst"
                $cmd = @(
                    '@echo off'
                    'rem WinBoot Studio: runs the Setup of this image from its own folder'
                    'setlocal'
                    'set "WBSD="'
                    'for /l %%n in (1,1,20) do ('
                    "    for %%d in (C D E F G H I J K L M N O P Q R S T U V W Y Z) do if not defined WBSD if exist `"%%d:$want`" set `"WBSD=%%d:\sources\$Tag\sources`""
                    '    if defined WBSD goto run'
                    '    ping -n 2 127.0.0.1 >nul'
                    ')'
                    "echo WinBoot Studio: $want was not found on any drive."
                    'pause'
                    $setup
                    'exit /b'
                    ':run'
                    'cd /d "%WBSD%"'
                    '"%WBSD%\setup.exe"'
                ) -join "`r`n"
                [void][IO.Directory]::CreateDirectory("$($BootWim.Mount)\sources")
                [IO.File]::WriteAllText("$($BootWim.Mount)\sources\wbs_setup.cmd", $cmd + "`r`n", [Text.Encoding]::ASCII)
                $r = Invoke-Native "$env:windir\System32\reg.exe" "add $($BootWim.Hive)\Setup /v CmdLine /t REG_SZ /d `"cmd.exe /c X:\sources\wbs_setup.cmd`" /f"
                if ($r.Code -ne 0) { throw $r.Out.Trim() }
            }
            Close-BootWimHive
            $r = Invoke-Native "$env:windir\System32\Dism.exe" "/English /Unmount-Image /MountDir:`"$($BootWim.Mount)`" /Commit"
            if ($r.Code -ne 0) { Log $r.Out; throw (T 'errDism' $r.Code) }
            $BootWim.Mounted = $false
            if ($Bypass) { Log (T 'logBootWim' $idx) }
            if ($Tag) { Log (T 'logBootWimSetup' $idx $want) }
            # the copy stays until the job ends (it is copied to the drive later); a next call gets a folder of its own
            try {
                $origFi = [IO.FileInfo]$Wim
                [IO.File]::SetCreationTimeUtc($copy, $origFi.CreationTimeUtc)
                [IO.File]::SetLastWriteTimeUtc($copy, $origFi.LastWriteTimeUtc)
            } catch {}
            $BootWim.Keep.Add($BootWim.Dir); $BootWim.Dir = $null
            return (Get-Item -LiteralPath $copy)
        } catch {
            if ($_.Exception.Message -eq 'WTG_CANCELLED') { throw }
            Log (T 'logBootWimFail' $_.Exception.Message)
            Close-BootWim
            return $null
        }
    }
    function Close-BootWimHive {
        if (-not $BootWim.Hive) { return }
        for ($i = 0; $i -lt 10; $i++) {
            [GC]::Collect(); [GC]::WaitForPendingFinalizers()
            $r = Invoke-Native "$env:windir\System32\reg.exe" "unload $($BootWim.Hive)"
            if ($r.Code -eq 0) { $BootWim.Hive = $null; return }
            Start-Sleep -Milliseconds 500
        }
        throw $r.Out.Trim()
    }
    function Close-BootWim([switch]$All) {
        try { Close-BootWimHive } catch { Log $_.Exception.Message }
        if ($BootWim.Mounted) {
            $r = Invoke-Native "$env:windir\System32\Dism.exe" "/English /Unmount-Image /MountDir:`"$($BootWim.Mount)`" /Discard"
            if ($r.Code -ne 0) { Log $r.Out } else { $BootWim.Mounted = $false }
        }
        if ($BootWim.Dir -and -not $BootWim.Mounted) { Remove-Item -LiteralPath $BootWim.Dir -Recurse -Force -ErrorAction SilentlyContinue; $BootWim.Dir = $null }
        if ($All) {
            foreach ($d in $BootWim.Keep) { Remove-Item -LiteralPath $d -Recurse -Force -ErrorAction SilentlyContinue }
            $BootWim.Keep.Clear()
        }
    }

    # Extra WinPE ISOs: one boot menu entry per WIM, added to one BCD store (\boot\bcd = BIOS, \efi\microsoft\boot\bcd = UEFI).
    # Each entry is a copy of the main image's {default} entry (so it keeps the right loader settings for that store),
    # pointed at the extra WIM through the main image's ramdisk options (\boot\boot.sdi).
    function Add-ExtraMenus([string]$Bcd, $Menus, [string]$Fw, [int]$Timeout, [string]$MainName, $Tools) {
        $exe = "$env:windir\System32\bcdedit.exe"
        $st = "/store `"$Bcd`""
        # the main image's entry gets its menu name, unless the image has a menu of its own with several entries
        # (e.g. Sergei Strelec): renaming one of them would only confuse
        $mainLabel = T 'xpDefMain'
        $MainName = ([string]$MainName).Replace('"', '').Trim()
        # the menu entries of the store
        $order = New-Object System.Collections.Generic.List[string]
        $r = Invoke-Native $exe "$st /enum {bootmgr} /v"
        $in = $false
        foreach ($l in ([string]$r.Out -split "`r?`n")) {
            if ($l -match '^displayorder\s+(\{[^}]+\})') { $in = $true; $order.Add($Matches[1]); continue }
            if ($in) { if ($l -match '^\s+(\{[^}]+\})') { $order.Add($Matches[1]) } else { break } }
        }
        # the entry new ones are copied from: {default}, or (some stores have no valid default, e.g. Nasiboot's UEFI one)
        # the first OS loader of the menu; with none, new entries are made from scratch
        $tpl = $null
        $r = Invoke-Native $exe "$st /enum {default} /v"
        if ($r.Code -eq 0 -and $r.Out -match '(?m)^osdevice\s') { $tpl = '{default}' }
        else {
            foreach ($g in $order) {
                $q = Invoke-Native $exe "$st /enum $g /v"
                if ($q.Code -eq 0 -and $q.Out -match '(?m)^osdevice\s') { $tpl = $g; $r = $q; break }
            }
        }
        $tplOut = [string]$r.Out
        if ($MainName -and $tpl) {
            if ($order.Count -gt 1) {
                Log (T 'logXpMainKept' $Fw.ToUpperInvariant() $order.Count)
                if ($tplOut -match '(?m)^description\s+(.+?)\s*$') { $mainLabel = $Matches[1] }
            }
            else {
                $r = Invoke-Native $exe "$st /set $tpl description `"$MainName`""
                if ($r.Code -eq 0) { $mainLabel = $MainName; Log (T 'logXpMainName' $Fw.ToUpperInvariant() $MainName) } else { Log $r.Out }
            }
        }
        $r = [pscustomobject]@{ Out = $tplOut }
        $opt = $null
        if ($r.Out -match 'ramdisk=\[[^\]]*\][^,\r\n]*,(\{[0-9a-fA-F-]{36}\})') { $opt = $Matches[1] }
        if ($opt) { [void](Invoke-Native $exe "$st /deletevalue $opt description") }
        if (-not $opt -and @($Menus).Count) {
            [void](Invoke-Native $exe "$st /create {ramdiskoptions}")
            [void](Invoke-Native $exe "$st /set {ramdiskoptions} ramdisksdidevice boot")
            [void](Invoke-Native $exe "$st /set {ramdiskoptions} ramdisksdipath \boot\boot.sdi")
            $opt = '{ramdiskoptions}'
        }
        $defId = $null; $defName = $null
        # the entries made (X = which extra ISO), so they can be taken off the drive again later
        $made = [System.Collections.Generic.List[object]]::new()
        foreach ($m in $Menus) {
            Check-Cancel
            if ($tpl) { $r = Invoke-Native $exe "$st /copy $tpl /d `"$($m.Menu)`"" }
            else { $r = Invoke-Native $exe "$st /create /d `"$($m.Menu)`" /application osloader" }
            $id = [regex]::Match($r.Out, '\{[0-9a-fA-F-]{36}\}').Value
            if ($r.Code -ne 0 -or -not $id) { Log $r.Out; throw (T 'errXpBcd' $m.Menu) }
            $dev = "ramdisk=[boot]\$($m.Wim),$opt"
            $sets = @("device $dev", "osdevice $dev", 'bootmenupolicy Legacy')
            if (-not $tpl) { $sets += 'winpe yes', 'detecthal yes' }
            if ($m.Path)    { $sets += "path $($m.Path)" }
            if ($m.SysRoot) { $sets += "systemroot $($m.SysRoot)" }
            foreach ($s in $sets) {
                $r = Invoke-Native $exe "$st /set $id $s"
                if ($r.Code -ne 0) { Log $r.Out; throw (T 'errXpBcd' $m.Menu) }
            }
            foreach ($o in @($m.Opts)) {
                if (-not $o -or $o.Name -notmatch '^\w+$') { continue }
                $v = ([string]$o.Value).Replace('"', '')
                $r = Invoke-Native $exe "$st /set $id $($o.Name) `"$v`""
                if ($r.Code -ne 0) { Log "$($m.Menu): $($o.Name) $v - $($r.Out)" }
            }
            $r = Invoke-Native $exe "$st /displayorder $id /addlast"
            if ($r.Code -ne 0) { Log $r.Out; throw (T 'errXpBcd' $m.Menu) }
            Log (T 'logXp' $m.Menu $m.Wim $Fw.ToUpperInvariant())
            $made.Add([pscustomobject]@{ X = $m.X; Fw = $Fw; Id = $id })
            if ($m.Def -and -not $defId) { $defId = $id; $defName = $m.Menu }
        }
        # boot sector tools (BIOS only): made new, their start file on the partition bootmgr runs from.
        # A tool that cannot be added is logged and left out; it never stops the job.
        foreach ($t in @($Tools)) {
            if (-not $t) { continue }
            Check-Cancel
            $nm = ([string]$t.Menu).Replace('"', '').Trim(); if (-not $nm) { $nm = [IO.Path]::GetFileNameWithoutExtension($t.Path) }
            $r = Invoke-Native $exe "$st /create /d `"$nm`" /application bootsector"
            $id = [regex]::Match($r.Out, '\{[0-9a-fA-F-]{36}\}').Value
            if ($r.Code -ne 0 -or -not $id) { Log $r.Out; continue }
            $list = '/displayorder'; if ($t.InTools) { $list = '/toolsdisplayorder' }
            $bad = $false
            foreach ($a in "/set $id device boot", "/set $id path `"\$($t.Path)`"", "$list $id /addlast") {
                $r = Invoke-Native $exe "$st $a"
                if ($r.Code -ne 0) { Log $r.Out; $bad = $true; break }
            }
            if ($bad) { [void](Invoke-Native $exe "$st /delete $id /cleanup"); continue }
            Log (T 'logXpTool' $nm $t.Path)
            $made.Add([pscustomobject]@{ X = $t.X; Fw = $Fw; Id = $id })
        }
        # text menu (works the same on BIOS and UEFI); the main entry gets it before another one may become the default.
        # A wait of 0 boots the default entry at once, without a menu.
        if ($Timeout -lt 0 -or $Timeout -gt 999) { $Timeout = 30 }
        $show = 'yes'; if ($Timeout -eq 0) { $show = 'no' }
        $acts = @()
        if ($tpl) { $acts += "/set $tpl bootmenupolicy Legacy" }
        if ($defId) { $acts += "/default $defId" }
        elseif ($tpl -and $tpl -ne '{default}') { $acts += "/default $tpl" }   # repairs a store whose default was not valid
        $acts += "/set {bootmgr} displaybootmenu $show", "/timeout $Timeout"
        foreach ($a in $acts) {
            $r = Invoke-Native $exe "$st $a"
            if ($r.Code -ne 0) { Log $r.Out; if ($a -like '/default *') { $defName = $null } }
        }
        if (-not $defName) { $defName = $mainLabel }
        Log (T 'logXpBoot' $Fw.ToUpperInvariant() $defName $Timeout)
        return $made.ToArray()
    }

    # Extra ISOs (or extracted ISO folders) -> what is copied where and which boot menu entries are made. WIMs keep their
    # path (renamed to sources\wbs_peN.wim only on a clash), the other files go next to the main image (a file that is
    # already there is kept), the ISO's own boot files are not needed. $C: Layout, Kind (of the main image), Arch,
    # Bypass, BiosRel, HasBcd (bios/uefi), Taken (paths on the drive) and the lists it fills: Src (mounted sources),
    # Plan (File, Side, Rel), Menus, Tools, Shared (files an ISO needs that were already there). X = index of the ISO.
    function Plan-Extras($Extras, $C) {
        $wimSide = 'main'; $fileSide = 'main'
        if ($C.Layout -eq 'dual') { $wimSide = 'boot'; if ($C.Kind -ne 'windows') { $fileSide = 'boot' } }
        $taken = $C.Taken; $biosRel = $C.BiosRel; $hasBcd = $C.HasBcd
        $n = 0; $xi = -1
        foreach ($x in @($Extras)) {
            $xi++
            if (-not $x) { continue }
            Check-Cancel
            $ents = @(foreach ($e in $x.Entries) {
                $why = $null
                if (-not $hasBcd[$e.Fw]) { $why = T 'logXpNoMenu' }
                elseif ($e.Fw -eq 'uefi' -and $e.Arch -ne $C.Arch) { $why = T 'logXpArch' $e.Arch $C.Arch }
                elseif ($e.Fw -eq 'bios' -and $e.Arch -notin 'x86', 'amd64') { $why = T 'logXpArch' $e.Arch 'x86/amd64' }
                if ($why) { Log (T 'logXpSkip' $e.Menu $e.Fw.ToUpperInvariant() $why); continue }
                $e
            })
            # boot sector tools only run from the BIOS menu
            $tls = @(@($x.Tools) | Where-Object { $_ })
            if ($tls.Count -and -not $hasBcd.bios) { Log (T 'logXpSkip' (T 'logXpToolsName' $x.Name $tls.Count) 'BIOS' (T 'logXpNoMenu')); $tls = @() }
            if (-not $ents.Count -and -not $tls.Count) { continue }
            $toolRel = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
            # only the standard boot manager (\boot\bcd) surely shows a tools menu; patched ones (e.g. Nasiboot's)
            # may hide it, so there every tool goes to the main menu
            $toolsMenu = $biosRel -eq 'boot\bcd'
            if ($tls.Count -and -not $toolsMenu) { Log (T 'logXpToolsMain' $x.Name "\$biosRel") }
            foreach ($t in $tls) {
                [void]$toolRel.Add($t.Path)
                $inT = [bool]$t.InTools -and $toolsMenu
                $nm = $t.Desc; if (-not $inT) { $nm = "$($x.Name) - $($t.Desc)" }
                $C.Tools.Add([pscustomobject]@{ Menu = $nm; Path = $t.Path; InTools = $inT; X = $xi })
            }
            if ($x.IsWim) {
                $fn = [IO.Path]::GetFileName($x.Path)
                $rel = "sources\$fn"
                if ($fn -cnotmatch '^[A-Za-z0-9_.-]+\.wim$' -or $taken.Contains($rel)) {
                    do { $n++; $rel = "sources\wbs_pe$n.wim" } while ($taken.Contains($rel))
                }
                [void]$taken.Add($rel)
                $C.Plan.Add([pscustomobject]@{ File = (Get-Item -LiteralPath $x.Path -Force); Side = $wimSide; Rel = $rel; X = $xi })
                foreach ($e in $ents) {
                    $C.Menus.Add([pscustomobject]@{ Fw = $e.Fw; Menu = $e.Menu; Wim = $rel; Path = $e.Path; SysRoot = $e.SysRoot; Def = [bool]$x.IsDefault; Opts = @($e.Opts); X = $xi })
                }
                continue
            }
            # an ISO is mounted; an extracted ISO (folder) is read where it is
            $xs = Mount-Source $x.Path (-not [bool]$x.IsDir)
            $C.Src.Add($xs)
            $xr = $xs.Root.TrimEnd('\'); $xLen = $xr.Length + 1
            $wimMap = @{}
            # a Windows Setup ISO: its sources folder (with install.wim/esd) goes to a folder of its own
            # (\sources\wbs_<id>\sources\) and its boot.wim starts the Setup in that folder (several Windows Setup ISOs, and a main one, can share the drive);
            # the Windows 11 requirement bypass goes into the same boot.wim, like for a main Windows image
            $xBootNew = $null; $xInstRel = $null
            if ($x.IsWin) {
                $instName = $null
                foreach ($nm in 'install.wim', 'install.esd') { if (Test-Path -LiteralPath "$xr\sources\$nm") { $instName = $nm; break } }
                $tag = 'wbs_' + [guid]::NewGuid().ToString('N').Substring(0, 8)
                if ($instName -and (Test-Path -LiteralPath "$xr\sources\boot.wim")) {
                    Set-Step (T 'stBootWim')
                    $xBootNew = Edit-BootWim "$xr\sources\boot.wim" ([bool]$C.Bypass) $tag $instName
                    Check-Cancel
                    Set-Step (T 'stXpPrepare')
                }
                if ($xBootNew) { $xInstRel = "sources\$tag\sources\$instName" }
                elseif ($instName -and -not $taken.Contains('sources\install.wim') -and -not $taken.Contains('sources\install.esd')) {
                    # boot.wim could not be changed, but no other Setup is on the drive: the usual place still works
                    $xInstRel = "sources\$instName"
                }
                else { throw (T 'errXpWinSetup' $x.Name) }
                Log (T 'logXpWinInst' $x.Name "\$xInstRel")
            }
            foreach ($e in $ents) {
                $key = $e.Wim.ToLowerInvariant()
                if (-not $wimMap.ContainsKey($key)) {
                    # a WIM keeps its own path, so the ISO's own menus (its BCD, Grub4Dos) still find it; it is
                    # renamed only when that path is already used, or has characters a bcdedit device can not take
                    $rel = $e.Wim.TrimStart('\')
                    if ($rel -cnotmatch '^[A-Za-z0-9_.\\-]+\.wim$' -or $taken.Contains($rel)) {
                        do { $n++; $rel = "sources\wbs_pe$n.wim" } while ($taken.Contains($rel))
                    }
                    [void]$taken.Add($rel)
                    $wimMap[$key] = $rel
                    $wf = Get-Item -LiteralPath "$xr\$($e.Wim)" -Force
                    if ($xBootNew -and $e.Wim.TrimStart('\') -ieq 'sources\boot.wim') { $wf = $xBootNew }
                    $C.Plan.Add([pscustomobject]@{ File = $wf; Side = $wimSide; Rel = $rel; X = $xi })
                }
                $C.Menus.Add([pscustomobject]@{ Fw = $e.Fw; Menu = $e.Menu; Wim = $wimMap[$key]; Path = $e.Path; SysRoot = $e.SysRoot; Def = [bool]$x.IsDefault; Opts = @($e.Opts); X = $xi })
            }
            # WIMs of the entries that were not chosen are left out
            $allWim = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
            foreach ($w in @($x.AllWims)) { if ($w) { [void]$allWim.Add(([string]$w).TrimStart('\')) } }
            $skip = 0
            foreach ($f in @(Get-ChildItem -LiteralPath "$xr\" -Recurse -File -Force)) {
                $rel = $f.FullName.Substring($xLen)
                if ($wimMap.ContainsKey($rel.ToLowerInvariant()) -or $allWim.Contains($rel)) { continue }
                $side = $fileSide
                # bootmgr reads a tool's start file from its own partition ("device boot")
                if ($toolRel.Contains($rel)) { $side = $wimSide }
                # install.wim/esd of a Windows Setup ISO is often over 4 GB: never on the FAT32 partition
                if ($x.IsWin -and $rel -match '^sources\\install\.(wim|esd)$') { $side = 'main'; $rel = $xInstRel }
                # with its own Setup folder, the whole sources folder goes there: Setup runs from it
                elseif ($xBootNew -and $rel -match '^sources\\') { $side = 'main'; $rel = "sources\$tag\$rel" }
                # only the ISO's own boot files are left out; other folders under efi\ (tools, drivers) are copied
                if ($rel -match '^(boot|efi\\boot|efi\\microsoft\\boot)\\' -or $rel -match '^bootmgr(\.efi)?$') {
                    if ($rel -ne 'boot\boot.sdi') { continue }
                    $side = $wimSide
                    if ($taken.Contains($rel)) { $C.Shared.Add([pscustomobject]@{ X = $xi; Side = $side; Rel = $rel }); continue }
                }
                if (-not $taken.Add($rel)) { $skip++; $C.Shared.Add([pscustomobject]@{ X = $xi; Side = $side; Rel = $rel }); continue }
                $C.Plan.Add([pscustomobject]@{ File = $f; Side = $side; Rel = $rel; X = $xi })
            }
            if ($skip) { Log (T 'logXpKept' $x.Name $skip) }
        }
    }

    # the record of every extra ISO (see Read-XpManifest), in \WinBoot\extras on the main partition
    function Save-XpManifest($M) {
        $l = New-Object System.Collections.Generic.List[string]
        $l.Add('[WinBoot.Extra]')
        $l.Add("Name=$($M.Name)"); $l.Add("Source=$($M.Source)"); $l.Add('IsWin=' + [int][bool]$M.IsWin); $l.Add("Added=$($M.Added)")
        # place in the boot menu among the extra ISOs (Add / remove ISOs shows them in this order)
        if ($null -ne $M.Order -and [int]$M.Order -lt 999) { $l.Add("Order=$([int]$M.Order)") }
        foreach ($b in $M.Bcd) { $l.Add("Bcd=$($b.Fw)|$($b.Id)") }
        foreach ($f in $M.Files) { $l.Add("File=$($f.Side)|$($f.Rel)") }
        foreach ($f in $M.Shared) { $l.Add("Shared=$($f.Side)|$($f.Rel)") }
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($M.Path))
        [IO.File]::WriteAllLines($M.Path, $l, (New-Object System.Text.UTF8Encoding $false))
    }
    # returns the records, one per extra ISO in the order of $Extras ($null where none was written)
    function Write-XpManifests([string]$Main, $Extras, $C, $Ids) {
        $list = @($Extras)
        $out = New-Object object[] $list.Count
        try {
            $dir = Join-Path $Main 'WinBoot\extras'
            for ($i = 0; $i -lt $list.Count; $i++) {
                $x = $list[$i]; if (-not $x) { continue }
                $m = [pscustomobject]@{ Path = (Join-Path $dir ([guid]::NewGuid().ToString('N').Substring(0, 12) + '.lst'))
                                        Name = [string]$x.Name; Source = [IO.Path]::GetFileName(([string]$x.Path).TrimEnd('\'))
                                        IsWin = [bool]$x.IsWin; Added = ('{0:yyyy-MM-dd HH:mm:ss}' -f (Get-Date)); Order = $i; Dirty = $false
                                        Bcd = @($Ids | Where-Object { $_ -and $_.X -eq $i })
                                        Files = @($C.Plan | Where-Object { $_.X -eq $i } | ForEach-Object { [pscustomobject]@{ Side = $_.Side; Rel = $_.Rel } })
                                        Shared = @($C.Shared | Where-Object { $_.X -eq $i }) }
                Save-XpManifest $m
                $out[$i] = $m
            }
        } catch { Log (T 'logWbsIdFail' $_.Exception.Message) }
        return , $out
    }

    # puts the menu entries $Ids (extra ISOs, in the wanted order) in that order in the store's boot menu; they take the
    # places they have now, so the main image's entries and those of ISOs without a record stay where they are
    function Set-BcdOrder([string]$Store, $Ids, [string]$Fw) {
        $exe = "$env:windir\System32\bcdedit.exe"
        $want = @($Ids | Where-Object { $_ })
        if ($want.Count -lt 2 -or -not (Test-Path -LiteralPath $Store)) { return }
        $order = [System.Collections.Generic.List[string]]::new()
        $r = Invoke-Native $exe "/store `"$Store`" /enum {bootmgr} /v"
        $in = $false
        foreach ($l in ([string]$r.Out -split "`r?`n")) {
            if ($l -match '^displayorder\s+(\{[^}]+\})') { $in = $true; $order.Add($Matches[1]); continue }
            if ($in) { if ($l -match '^\s+(\{[^}]+\})') { $order.Add($Matches[1]) } else { break } }
        }
        $set = @{}; foreach ($w in $want) { $set[([string]$w).ToLowerInvariant()] = $true }
        $inMenu = @($want | Where-Object { $order -contains $_ })
        $k = 0
        $new = @(foreach ($g in $order) { if ($set.ContainsKey($g.ToLowerInvariant())) { $inMenu[$k]; $k++ } else { $g } })
        if (($new -join ' ') -eq ($order -join ' ')) { return }
        $r = Invoke-Native $exe "/store `"$Store`" /displayorder $($new -join ' ')"
        if ($r.Code -eq 0) { Log (T 'logMgOrder' $Fw.ToUpperInvariant()) } else { Log $r.Out }
    }

    # boot menu wait of a BCD store (seconds)
    function Get-BcdTimeout([string]$Store) {
        $r = Invoke-Native "$env:windir\System32\bcdedit.exe" "/store `"$Store`" /enum {bootmgr} /v"
        if ($r.Code -eq 0 -and $r.Out -match '(?m)^timeout\s+(\d+)') { return [int]$Matches[1] }
        return 30
    }
    # after entries were deleted: a default entry that is gone is replaced by the first entry of the menu
    function Repair-BcdDefault([string]$Store) {
        $exe = "$env:windir\System32\bcdedit.exe"
        $r = Invoke-Native $exe "/store `"$Store`" /enum {bootmgr} /v"
        $def = $null; $first = $null
        foreach ($l in ([string]$r.Out -split "`r?`n")) {
            if ($l -match '^default\s+(\{[^}]+\})') { $def = $Matches[1] }
            if ($l -match '^displayorder\s+(\{[^}]+\})') { $first = $Matches[1] }
        }
        if ($def) { $q = Invoke-Native $exe "/store `"$Store`" /enum $def"; if ($q.Code -eq 0) { return } }
        if ($first) { $q = Invoke-Native $exe "/store `"$Store`" /default $first"; if ($q.Code -ne 0) { Log $q.Out } }
    }

    # drivers to a folder: the user's folder (with its sub folders), or the drivers of this PC that matter for Windows
    # Setup and the first start (disk controllers such as Intel RST / VMD, network, USB, input, chipset), each one the
    # driver package folder from the driver store. Returns the number of .inf files.
    $DrvClasses = 'SCSIAdapter', 'HDC', 'Net', 'USB', 'HIDClass', 'Keyboard', 'Mouse', 'System'
    function Copy-Drivers([string]$Dest) {
        [void][IO.Directory]::CreateDirectory($Dest)
        if ($Prm.DrvHost) {
            $cls = @{}
            foreach ($d in @(Get-WindowsDriver -Online -ErrorAction Stop | Where-Object { $DrvClasses -contains [string]$_.ClassName })) {
                Check-Cancel
                $from = [IO.Path]::GetDirectoryName([string]$d.OriginalFileName)
                if (-not $from -or -not (Test-Path -LiteralPath $from -PathType Container)) { continue }
                $to = Join-Path $Dest ([IO.Path]::GetFileName($from))
                if (Test-Path -LiteralPath $to) { continue }
                Copy-Item -LiteralPath $from -Destination $to -Recurse -Force
                $cls[[string]$d.ClassName] = 1 + [int]$cls[[string]$d.ClassName]
            }
            $sum = 0; foreach ($v in $cls.Values) { $sum += $v }
            Log (T 'logDrvHost' $sum ((@($cls.Keys | Sort-Object) | ForEach-Object { "$_ $($cls[$_])" }) -join ', '))
        } else {
            foreach ($i in @(Get-ChildItem -LiteralPath $Prm.DrvPath -Force)) {
                Check-Cancel
                Copy-Item -LiteralPath $i.FullName -Destination $Dest -Recurse -Force
            }
        }
        $inf = @(Get-ChildItem -LiteralPath $Dest -Recurse -File -Force -Filter '*.inf' -ErrorAction SilentlyContinue).Count
        Log (T 'logDrvCopy' $inf $Dest)
        return $inf
    }
}

$WorkerProcess = {
    $Prm = $sync.Params
    $src = $null
    $hwStopped = $false
    # extra ISOs (see Plan-Extras)
    $xc = @{ Src = ([System.Collections.Generic.List[object]]::new()); Plan = ([System.Collections.Generic.List[object]]::new())
             Menus = ([System.Collections.Generic.List[object]]::new()); Tools = ([System.Collections.Generic.List[object]]::new())
             Shared = ([System.Collections.Generic.List[object]]::new()) }
    $xSrc = $xc.Src; $xPlan = $xc.Plan; $xMenus = $xc.Menus; $xTools = $xc.Tools
    $xIds = @()

    function Invoke-DismApply([string]$Wim, [int]$Index, [string]$Dir) {
        $psi = New-Object System.Diagnostics.ProcessStartInfo "$env:windir\System32\Dism.exe", "/English /Apply-Image /ImageFile:`"$Wim`" /Index:$Index /ApplyDir:$Dir"
        $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
        $proc = [System.Diagnostics.Process]::Start($psi)
        $sync.Proc = $proc
        $errTask = $proc.StandardError.ReadToEndAsync()
        $line = New-Object System.Text.StringBuilder
        $all  = New-Object System.Text.StringBuilder
        $rd = $proc.StandardOutput
        while (($c = $rd.Read()) -ge 0) {
            $ch = [char]$c
            if ($ch -eq ']' -or $ch -eq "`r" -or $ch -eq "`n") {
                $l = $line.ToString(); [void]$line.Clear()
                if ($l -match '(\d{1,3}(?:\.\d)?)%') { $sync.Percent = [double]$Matches[1] }
                elseif ($l.Trim()) { [void]$all.AppendLine($l.Trim()) }
            } else { [void]$line.Append($ch) }
        }
        $proc.WaitForExit()
        $sync.Proc = $null
        if ($sync.Cancel) { throw 'WTG_CANCELLED' }
        if ($proc.ExitCode -ne 0) {
            Log ($all.ToString() + $errTask.Result)
            throw (T 'errDism' $proc.ExitCode)
        }
    }

    function Get-UefiNtfsImage {
        $raw = [Convert]::FromBase64String($Prm.UefiB64)
        $ms  = New-Object System.IO.MemoryStream(, $raw)
        $gz  = New-Object System.IO.Compression.GZipStream($ms, [System.IO.Compression.CompressionMode]::Decompress)
        $out = New-Object System.IO.MemoryStream
        $gz.CopyTo($out); $gz.Dispose()
        $img = $out.ToArray()
        $h = -join ([Security.Cryptography.SHA256]::Create().ComputeHash($img) | ForEach-Object { $_.ToString('x2') })
        if ($h -ne $Prm.UefiSha) { throw (T 'errUefiImg') }
        # rename the FAT volume label (RUFUS_BOOT -> WINBOOT_EFI): boot sector + root directory entry
        $lbl = [Text.Encoding]::ASCII.GetBytes('WINBOOT_EFI'.PadRight(11).Substring(0, 11))
        if ($img[38] -eq 0x29) { [Array]::Copy($lbl, 0, $img, 43, 11) }
        $bps  = [BitConverter]::ToUInt16($img, 11)
        $root = ([BitConverter]::ToUInt16($img, 14) + $img[16] * [BitConverter]::ToUInt16($img, 22)) * $bps
        $ents = [BitConverter]::ToUInt16($img, 17)
        for ($i = 0; $i -lt $ents; $i++) {
            $o = $root + $i * 32
            if ($img[$o] -eq 0) { break }
            if ($img[$o] -ne 0xE5 -and $img[$o + 11] -eq 0x08) { [Array]::Copy($lbl, 0, $img, $o, 11); break }
        }
        return , $img
    }

    # BIOS boot of an empty drive: Windows wrote the MBR boot code (diskpart convert mbr) and the NTFS/exFAT boot code that
    # loads \bootmgr (Format-Volume); the main partition is the active one. Checked here, so the log tells whether the drive
    # will start bootmgr on BIOS once the user copies it there. GPT drives start on UEFI only.
    function Test-BiosBoot([int]$Disk, $Part) {
        if ($Prm.Scheme -ne 'MBR') { Log (T 'logBiosGpt'); return }
        try {
            $mbr = [W10SD.RawDisk]::Read($Disk, 0, 512)
            $code = $false; for ($i = 0; $i -lt 440; $i++) { if ($mbr[$i] -ne 0) { $code = $true; break } }
            $off = [long](Get-Partition -DiskNumber $Disk -PartitionNumber $Part.PartitionNumber).Offset
            $active = $false
            for ($k = 0; $k -lt 4; $k++) {
                $e = 0x1BE + 16 * $k
                if ([long][BitConverter]::ToUInt32($mbr, $e + 8) * 512 -eq $off) { $active = $mbr[$e] -eq 0x80 }
            }
            $vbr = [W10SD.RawDisk]::Read($Disk, $off, 8192)
            $a = [Text.Encoding]::ASCII.GetString($vbr); $u = [Text.Encoding]::Unicode.GetString($vbr) + [Text.Encoding]::Unicode.GetString($vbr, 1, $vbr.Length - 1)
            $pbr = ($a.Contains('BOOTMGR') -or $u.Contains('BOOTMGR'))
            if ($code -and $active -and $pbr) { Log (T 'logBiosOk' $Prm.FS) }
            else {
                $miss = @(); if (-not $code) { $miss += 'MBR' }; if (-not $active) { $miss += 'active' }; if (-not $pbr) { $miss += "$($Prm.FS) boot code" }
                Log (T 'logBiosNone' ($miss -join ', '))
                $sync.DoneWarn = $true
            }
        } catch { Log (T 'logBiosNone' $_.Exception.Message) }
    }

    function Format-Main([string]$Letter, [string]$Label) {
        $fv = @{ DriveLetter = $Letter; FileSystem = $Prm.FS; NewFileSystemLabel = $Label; Force = $true; Confirm = $false }
        if ($Prm.Cluster -gt 0) { $fv.AllocationUnitSize = $Prm.Cluster }
        if (-not $Prm.Quick) { $fv.Full = $true }
        Format-Volume @fv | Out-Null
    }

    # \WinBoot\WinBoot.id on the main partition: written as the very last step, so only a drive whose preparation
    # finished has it. "USB -> ISO" works only with such a drive. The CD boot images (El Torito) of the source ISO are
    # kept next to it (bios.img, uefi.img), as many WinPE ISOs have no etfsboot.com / efisys.bin among their files.
    function Write-WbsId([string]$Main, $BootPart, $MainPart, [string]$Layout, [string]$Kind) {
        try {
            # only these files go: the WinPE entries of the boot menu are kept in the same folder
            $dir = Join-Path $Main 'WinBoot'
            foreach ($n in 'WinBoot.id', 'bios.img', 'uefi.img', 'extras') {
                if (Test-Path -LiteralPath "$dir\$n") { Remove-Item -LiteralPath "$dir\$n" -Recurse -Force }
            }
            $di = [IO.Directory]::CreateDirectory($dir)
            $dk = Get-Disk -Number ([int]$Prm.Disk)
            $did = '{0:X8}' -f [uint32]$dk.Signature
            if ([string]$dk.PartitionStyle -eq 'GPT') { $did = ([string]$dk.Guid).Trim('{}').ToUpperInvariant() }
            $mode = 'winpe'
            if ($Layout -eq 'wtg') { $mode = 'wtg' } elseif ($Kind -eq 'windows') { $mode = 'setup' }
            $bootOff = ''
            if ($Layout -eq 'dual' -and $BootPart) { $bootOff = [string](Get-Partition -DiskNumber $dk.Number -PartitionNumber $BootPart.PartitionNumber).Offset }
            $mainOff = [string](Get-Partition -DiskNumber $dk.Number -PartitionNumber $MainPart.PartitionNumber).Offset
            $extras = @(@($Prm.Extras) | Where-Object { $_ } | ForEach-Object { ([string]$_.Name).Replace(';', ',') })
            $lines = New-Object System.Collections.Generic.List[string]
            $lines.Add('[WinBoot]')
            $lines.Add("Version=$($Prm.AppVersion)")
            $lines.Add(('Created={0:yyyy-MM-dd HH:mm}' -f (Get-Date)))
            $lines.Add("Mode=$mode")
            $lines.Add("Layout=$Layout")
            $lines.Add("Disk=$did")
            $lines.Add("BootOffset=$bootOff")
            $lines.Add("MainOffset=$mainOff")
            $lines.Add("Label=$($Prm.Label)")
            $lines.Add("Arch=$($Prm.Arch)")
            $lines.Add('Image=' + [IO.Path]::GetFileName([string]$Prm.ImagePath))
            $lines.Add('Extras=' + ($extras -join '; '))
            if ($Prm.IsIso -and $mode -ne 'wtg') {
                foreach ($b in @([W10SD.Iso]::ReadBootImages([string]$Prm.ImagePath))) {
                    $n = 'bios'; if ($b.Platform -eq 0xEF) { $n = 'uefi' }
                    [IO.File]::WriteAllBytes((Join-Path $dir "$n.img"), $b.Data)
                    $lines.Add("$($n)Media=$($b.Media)")
                }
            }
            [IO.File]::WriteAllLines((Join-Path $dir 'WinBoot.id'), $lines, (New-Object System.Text.UTF8Encoding $false))
            $di.Attributes = [IO.FileAttributes]'Directory, Hidden, System'
            Log (T 'logWritten' (Join-Path $dir 'WinBoot.id'))
        } catch { Log (T 'logWbsIdFail' $_.Exception.Message) }
    }

    # Synthesizes \boot and \efi boot files from the host Windows for a standalone WinPE .wim (BIOS and/or UEFI).
    function New-WimBootStage([string]$Stage, $Info, [string]$MenuName, [string]$WimRel) {
        $exe = "$env:windir\System32\bcdedit.exe"
        $nm = ([string]$MenuName).Replace('"', '').Trim(); if (-not $nm) { $nm = 'WinPE' }
        $sdi = $null
        foreach ($cand in "$env:windir\Boot\DVD\EFI\boot.sdi", "$env:windir\Boot\DVD\PCAT\boot.sdi") {
            if (Test-Path -LiteralPath $cand -PathType Leaf) { $sdi = $cand; break }
        }
        if (-not $sdi) { throw (T 'errPbSdi') }
        [void][IO.Directory]::CreateDirectory("$Stage\boot\fonts")
        Copy-Item -LiteralPath $sdi -Destination "$Stage\boot\boot.sdi" -Force
        foreach ($ff in @(Get-ChildItem -LiteralPath "$env:windir\Boot\Fonts" -Filter '*.ttf' -File -ErrorAction SilentlyContinue)) {
            Copy-Item -LiteralPath $ff.FullName -Destination "$Stage\boot\fonts\$($ff.Name)" -Force
        }
        $resDll = "$env:windir\Boot\Resources\bootres.dll"
        if (Test-Path -LiteralPath $resDll -PathType Leaf) {
            [void][IO.Directory]::CreateDirectory("$Stage\boot\resources")
            Copy-Item -LiteralPath $resDll -Destination "$Stage\boot\resources\bootres.dll" -Force
        }
        function New-WinPeBcd([string]$BcdPath, [string]$Winload) {
            $r = Invoke-Native $exe "/createstore `"$BcdPath`""
            if ($r.Code -ne 0) { throw (T 'errPbBcd' ([string]$r.Out).Trim()) }
            $st = "/store `"$BcdPath`""
            foreach ($cmd in @(
                '/create {bootmgr} /d "Windows Boot Manager"',
                '/set {bootmgr} device boot',
                '/set {bootmgr} timeout 30',
                '/set {bootmgr} displaybootmenu no',
                '/create {ramdiskoptions}',
                '/set {ramdiskoptions} ramdisksdidevice boot',
                '/set {ramdiskoptions} ramdisksdipath \boot\boot.sdi'
            )) {
                $r = Invoke-Native $exe "$st $cmd"
                if ($r.Code -ne 0) { throw (T 'errPbBcd' ([string]$r.Out).Trim()) }
            }
            $r = Invoke-Native $exe "$st /create /d `"$nm`" /application osloader"
            $id = [regex]::Match([string]$r.Out, '\{[0-9a-fA-F-]{36}\}').Value
            if ($r.Code -ne 0 -or -not $id) { throw (T 'errPbBcd' ([string]$r.Out).Trim()) }
            foreach ($cmd in @(
                "/set $id device ramdisk=[boot]\$WimRel,{ramdiskoptions}",
                "/set $id osdevice ramdisk=[boot]\$WimRel,{ramdiskoptions}",
                "/set $id path $Winload",
                "/set $id systemroot \Windows",
                "/set $id winpe yes",
                "/set $id detecthal yes",
                "/set $id bootmenupolicy Legacy",
                "/default $id",
                "/displayorder $id /addfirst"
            )) {
                $r = Invoke-Native $exe "$st $cmd"
                if ($r.Code -ne 0) { throw (T 'errPbBcd' ([string]$r.Out).Trim()) }
            }
            Remove-Item "$BcdPath.*" -Force -ErrorAction SilentlyContinue
        }
        $fws = @()
        if ($Info.CanBios) {
            Copy-Item -LiteralPath "$env:windir\Boot\PCAT\bootmgr" -Destination "$Stage\bootmgr" -Force
            $etfs = "$env:windir\Boot\DVD\PCAT\etfsboot.com"
            if (Test-Path -LiteralPath $etfs -PathType Leaf) { Copy-Item -LiteralPath $etfs -Destination "$Stage\boot\etfsboot.com" -Force }
            New-WinPeBcd "$Stage\boot\bcd" $Info.BiosPath
            $fws += 'BIOS'
        }
        if ($Info.CanUefi) {
            $efiName = switch ($Info.Arch) { 'arm64' { 'bootaa64.efi' } 'x86' { 'bootia32.efi' } default { 'bootx64.efi' } }
            [void][IO.Directory]::CreateDirectory("$Stage\efi\boot")
            [void][IO.Directory]::CreateDirectory("$Stage\efi\microsoft\boot\fonts")
            Copy-Item -LiteralPath "$env:windir\Boot\EFI\bootmgfw.efi" -Destination "$Stage\efi\boot\$efiName" -Force
            $bmEfi = "$env:windir\Boot\EFI\bootmgr.efi"; if (-not (Test-Path -LiteralPath $bmEfi -PathType Leaf)) { $bmEfi = "$env:windir\Boot\EFI\bootmgfw.efi" }
            Copy-Item -LiteralPath $bmEfi -Destination "$Stage\bootmgr.efi" -Force
            foreach ($ff in @(Get-ChildItem -LiteralPath "$env:windir\Boot\Fonts" -Filter '*.ttf' -File -ErrorAction SilentlyContinue)) {
                Copy-Item -LiteralPath $ff.FullName -Destination "$Stage\efi\microsoft\boot\fonts\$($ff.Name)" -Force
            }
            if (Test-Path -LiteralPath $resDll -PathType Leaf) {
                [void][IO.Directory]::CreateDirectory("$Stage\efi\microsoft\boot\resources")
                Copy-Item -LiteralPath $resDll -Destination "$Stage\efi\microsoft\boot\resources\bootres.dll" -Force
            }
            foreach ($en in 'efisys_noprompt.bin', 'efisys.bin') {
                $ef = @(Get-ChildItem -LiteralPath "$env:windir\Boot\DVD\EFI" -Filter $en -Recurse -File -ErrorAction SilentlyContinue)[0]
                if ($ef) { Copy-Item -LiteralPath $ef.FullName -Destination "$Stage\efi\microsoft\boot\$en" -Force; break }
            }
            New-WinPeBcd "$Stage\efi\microsoft\boot\bcd" $Info.UefiPath
            $fws += 'UEFI'
        }
        Log (T 'logWimBoot' ($fws -join ' + ') "\$WimRel")
    }

    $wimStage = $null; $fatItems = @(); $mainItems = @()
    try {
        $D = [int]$Prm.Disk
        Set-Step (T 'stPrepare')
        $layout = $Prm.Layout            # dual | uefintfs | wtg
        $kind   = $Prm.Kind              # windows | winpe | wimonly | empty
        # empty: UEFI:NTFS layout with nothing copied; the user fills the NTFS partition later
        $root = $null; $rootLen = 0
        if ($kind -ne 'empty' -and -not $Prm.IsWim) {
            $src  = Mount-Source $Prm.ImagePath $Prm.IsIso
            $root = $src.Root
            $rootLen = $root.TrimEnd('\').Length + 1
        }
        $diskSize = [double](Get-Disk -Number $D).Size

        # --- what goes where, and how much room it needs
        $all = @(); $fatFiles = @(); $mainFiles = @(); $fatSize = [uint64]0
        if ($kind -eq 'empty') {
            Log (T 'logEmpty')
            $need = 256MB
        } elseif ($layout -eq 'wtg') {
            $fatSize = [uint64]350MB
            $need = $fatSize + [double]$Prm.ImageSize + 2GB
        } elseif ($Prm.IsWim) {
            # standalone WinPE WIM: synthesize \boot and \efi from host Windows before erasing the drive
            Set-Step (T 'stWimBoot')
            $fn = [IO.Path]::GetFileName($Prm.ImagePath)
            $wimRel = "sources\$fn"
            if ($fn -cnotmatch '^[A-Za-z0-9_.-]+\.wim$') { $wimRel = 'sources\boot.wim' }
            $wimStage = Join-Path $env:TEMP ('wbs_boot_' + [guid]::NewGuid().ToString('N'))
            New-WimBootStage $wimStage $Prm.WimInfo ([string]$Prm.XpMainName) $wimRel
            Check-Cancel
            $wimItems = New-Object System.Collections.Generic.List[object]
            foreach ($sf in @(Get-ChildItem -LiteralPath "$wimStage\" -Recurse -File -Force)) {
                $wimItems.Add([pscustomobject]@{ File = $sf; Rel = $sf.FullName.Substring($wimStage.Length + 1) })
            }
            $wimItems.Add([pscustomobject]@{ File = (Get-Item -LiteralPath $Prm.ImagePath -Force); Rel = $wimRel })
            $wimArr = $wimItems.ToArray()
            if ($Prm.Extras -and @($Prm.Extras).Count) {
                Set-Step (T 'stXpPrepare')
                $biosRel = $null; if (Test-Path -LiteralPath "$wimStage\boot\bcd" -PathType Leaf) { $biosRel = 'boot\bcd' }
                $taken = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
                foreach ($it in $wimArr) { [void]$taken.Add($it.Rel) }
                $xc.Layout = $layout; $xc.Kind = $kind; $xc.Arch = $Prm.Arch; $xc.Bypass = [bool]$Prm.BootWimBypass
                $xc.BiosRel = $biosRel; $xc.Taken = $taken
                $xc.HasBcd = @{ bios = [bool]$biosRel; uefi = (Test-Path -LiteralPath "$wimStage\efi\microsoft\boot\bcd" -PathType Leaf) }
                Plan-Extras $Prm.Extras $xc
            }
            $xBoot = @($xPlan | Where-Object { $_.Side -eq 'boot' } | ForEach-Object { $_.File })
            $xMain = [double](@($xPlan | Where-Object { $_.Side -eq 'main' } | ForEach-Object { $_.File }) | Measure-Object -Property Length -Sum).Sum
            $wFiles = @($wimArr | ForEach-Object { $_.File })
            if ($layout -eq 'dual') {
                $fatItems = $wimArr
                if (@($wFiles + $xBoot | Where-Object { $_.Length -ge 4GB }).Count) { throw (T 'errFat32Big') }
                $fatBytes = [double]($wFiles + $xBoot | Measure-Object -Property Length -Sum).Sum
                $fatSize  = [uint64]([math]::Max([double]512MB, [math]::Ceiling(($fatBytes * 1.08 + 64MB) / 1MB) * 1MB))
                if ($fatSize -gt 32GB) { throw (T 'errFat32Big') }
                $need = $fatSize + $xMain + 256MB
            } else {
                $mainItems = $wimArr
                $need = [double]($wFiles | Measure-Object -Property Length -Sum).Sum + $xMain + 256MB
            }
        } else {
            $all = @(Get-ChildItem -LiteralPath "$root\" -Recurse -File -Force)
            # done before the drive is erased: if it fails, nothing on the drive has changed yet
            $bootWimOrig = Join-Path $root 'sources\boot.wim'; $bootWimNew = $null
            if ($kind -eq 'windows' -and $Prm.BootWimBypass -and (Test-Path -LiteralPath $bootWimOrig)) {
                Set-Step (T 'stBootWim')
                $bootWimNew = Edit-BootWim $bootWimOrig
                Check-Cancel
            }

            # --- extra ISOs (see Plan-Extras)
            if ($Prm.Extras -and @($Prm.Extras).Count) {
                Set-Step (T 'stXpPrepare')
                $biosRel = Find-BiosBcd $root
                if ($biosRel -and $biosRel -ne 'boot\bcd') { Log "BIOS BCD: \$biosRel" }
                $taken = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
                foreach ($f in $all) { [void]$taken.Add($f.FullName.Substring($rootLen)) }
                $xc.Layout = $layout; $xc.Kind = $kind; $xc.Arch = $Prm.Arch; $xc.Bypass = [bool]$Prm.BootWimBypass
                $xc.BiosRel = $biosRel; $xc.Taken = $taken
                $xc.HasBcd = @{ bios = [bool]$biosRel; uefi = (Test-Path -LiteralPath "$root\efi\microsoft\boot\bcd") }
                Plan-Extras $Prm.Extras $xc
            }
            $xBoot = @($xPlan | Where-Object { $_.Side -eq 'boot' } | ForEach-Object { $_.File })
            $xMain = [double](@($xPlan | Where-Object { $_.Side -eq 'main' } | ForEach-Object { $_.File }) | Measure-Object -Property Length -Sum).Sum

            if ($layout -eq 'dual') {
                if ($kind -eq 'windows') {
                    $fatFiles = @($all | Where-Object {
                        $r = $_.FullName.Substring($rootLen)
                        ($r -match '^(boot|efi)\\') -or ($r -match '^sources\\boot\.wim$') -or ($r -match '^bootmgr(\.efi)?$')
                    })
                    $mainFiles = $all
                    $minFat = 1GB
                } else {
                    $fatFiles = $all
                    $minFat = 512MB
                }
                if (@(@($fatFiles) + $xBoot | Where-Object { $_.Length -ge 4GB }).Count) { throw (T 'errFat32Big') }
                $fatBytes = [double](@($fatFiles) + $xBoot | Measure-Object -Property Length -Sum).Sum
                $fatSize  = [uint64]([math]::Max([double]$minFat, [math]::Ceiling(($fatBytes * 1.08 + 64MB) / 1MB) * 1MB))
                if ($fatSize -gt 32GB) { throw (T 'errFat32Big') }
                $need = $fatSize + [double]($mainFiles | Measure-Object -Property Length -Sum).Sum + $xMain + 256MB
            } else {
                $mainFiles = $all
                $need = [double]($all | Measure-Object -Property Length -Sum).Sum + $xMain + 256MB
            }
        }
        if ($need -gt $diskSize) { throw (T 'errTooSmall' ($need / 1GB) ($diskSize / 1GB)) }

        Check-Cancel
        try { Stop-Service ShellHWDetection -Force -ErrorAction Stop; $hwStopped = $true } catch {}

        # --- clean + convert
        Set-Step (T 'stPartition' $Prm.Scheme)
        Invoke-Diskpart @("select disk $D", 'attributes disk clear readonly noerr', 'online disk noerr', 'clean',
                          "convert $($Prm.Scheme.ToLower())", 'rescan', 'exit')
        Start-Sleep -Seconds 1
        try { Update-Disk -Number $D -ErrorAction Stop } catch {}
        Check-Cancel

        $boot = $null; $bp = $null
        if ($layout -eq 'uefintfs') {
            # --- main partition (whole disk minus 2 MB) + UEFI:NTFS partition at the end, like Rufus
            $free = [double](Get-Disk -Number $D).LargestFreeExtent
            $np = @{ DiskNumber = $D; Size = [uint64]([math]::Floor(($free - 2MB) / 1MB) * 1MB); AssignDriveLetter = $true }
            if ($Prm.Scheme -eq 'MBR') { $np.IsActive = $true }
            $mp = New-Partition @np
            $mainLetter = Wait-Letter $D $mp.PartitionNumber

            Set-Step (T 'stUefi')
            $img = Get-UefiNtfsImage
            $id = 'ef'; if ($Prm.Scheme -eq 'GPT') { $id = 'c12a7328-f81f-11d2-ba4b-00a0c93ec93b' }
            Invoke-Diskpart @("select disk $D", 'create partition primary', "set id=$id override", 'exit')
            Start-Sleep -Seconds 1
            $up = Get-Partition -DiskNumber $D | Sort-Object Offset | Select-Object -Last 1
            if (-not $up -or $up.PartitionNumber -eq $mp.PartitionNumber -or [double]$up.Size -lt $img.Length) { throw (T 'errUefiPart') }
            if ([int]$up.DriveLetter -ne 0) {
                try { Remove-PartitionAccessPath -DiskNumber $D -PartitionNumber $up.PartitionNumber -AccessPath "$($up.DriveLetter):\" -ErrorAction Stop } catch {}
            }
            [W10SD.RawDisk]::Write($D, [long]$up.Offset, $img)
            $back = [W10SD.RawDisk]::Read($D, [long]$up.Offset, $img.Length)
            $sha = [Security.Cryptography.SHA256]::Create()
            if ([BitConverter]::ToString($sha.ComputeHash($back)) -ne [BitConverter]::ToString($sha.ComputeHash($img))) { throw (T 'errUefiPart') }
            Log ('UEFI:NTFS -> partition {0}, offset {1}' -f $up.PartitionNumber, $up.Offset)

            Check-Cancel
            Set-Step (T 'stFormatMain' $Prm.FS)
            Format-Main $mainLetter $Prm.Label
            $main = "$($mainLetter):"
        } else {
            # --- FAT32 partition first, main partition after it
            Set-Step (T 'stFormatBoot')
            $np = @{ DiskNumber = $D; Size = $fatSize; AssignDriveLetter = $true }
            if ($Prm.Scheme -eq 'MBR') { $np.IsActive = $true }
            $bp = New-Partition @np
            $bootLetter = Wait-Letter $D $bp.PartitionNumber
            $fatLabel = 'BOOT'
            if ($layout -eq 'wtg') { $fatLabel = 'SYSTEM' }
            elseif ($kind -ne 'windows') { $fatLabel = ($Prm.Label -creplace '[^A-Za-z0-9_\- ]', '').Trim(); if ($fatLabel.Length -gt 11) { $fatLabel = $fatLabel.Substring(0, 11) }; if (-not $fatLabel) { $fatLabel = 'WINPE' } }
            Format-Volume -DriveLetter $bootLetter -FileSystem FAT32 -NewFileSystemLabel $fatLabel -Force -Confirm:$false | Out-Null
            $boot = "$($bootLetter):"

            Check-Cancel
            Set-Step (T 'stFormatMain' $Prm.FS)
            $mp = New-Partition -DiskNumber $D -UseMaximumSize -AssignDriveLetter
            $mainLetter = Wait-Letter $D $mp.PartitionNumber
            $mainLabel = $Prm.Label
            if ($layout -eq 'dual' -and $kind -ne 'windows') { $mainLabel = 'DATA' }
            Format-Main $mainLetter $mainLabel
            $main = "$($mainLetter):"
        }
        Log "FAT32=$boot  MAIN=$main"
        Check-Cancel

        if ($kind -eq 'empty') {
            Set-Step (T 'stFinal') 100
            Test-BiosBoot $D $mp
            $sync.DoneText = T 'stDoneEmpty' $main
        } elseif ($layout -ne 'wtg') {
            # --- copy the image
            $jobs = [System.Collections.Generic.List[object]]::new()
            if ($Prm.IsWim) {
                foreach ($set in @(@($boot, $fatItems), @($main, $mainItems))) {
                    foreach ($it in $set[1]) {
                        $jobs.Add([pscustomobject]@{ File = $it.File; Dest = (Join-Path $set[0] $it.Rel) })
                    }
                }
            } else {
                foreach ($set in @(@($boot, $fatFiles), @($main, $mainFiles))) {
                    foreach ($f in $set[1]) {
                        $from = $f
                        if ($bootWimNew -and $f.FullName -eq $bootWimOrig) { $from = $bootWimNew }
                        $jobs.Add([pscustomobject]@{ File = $from; Dest = (Join-Path $set[0] $f.FullName.Substring($rootLen)) })
                    }
                }
            }
            foreach ($p in $xPlan) {
                $to = $main; if ($p.Side -eq 'boot') { $to = $boot }
                $jobs.Add([pscustomobject]@{ File = $p.File; Dest = (Join-Path $to $p.Rel) })
            }
            Set-Step (T 'stCopy') 0
            Copy-WithProgress $jobs

            if ($xMenus.Count -or $xTools.Count) {
                Set-Step (T 'stXpMenu') 100
                $menuRoot = $main; if ($layout -eq 'dual') { $menuRoot = $boot }
                foreach ($fw in 'bios', 'uefi') {
                    $bcd = "$menuRoot\$biosRel"; if ($fw -eq 'uefi') { $bcd = "$menuRoot\efi\microsoft\boot\bcd" }
                    $ms = @($xMenus | Where-Object { $_.Fw -eq $fw })
                    $ts = @(); if ($fw -eq 'bios') { $ts = $xTools.ToArray() }
                    if (($ms.Count -or $ts.Count) -and (Test-Path -LiteralPath $bcd)) {
                        $xIds += @(Add-ExtraMenus $bcd $ms $fw ([int]$Prm.XpTimeout) ([string]$Prm.XpMainName) $ts)
                    }
                    elseif (Test-Path -LiteralPath $bcd) { Log (T 'logXpNoneFw' $fw.ToUpperInvariant()) }
                }
                if ($biosRel) { Remove-Item "$menuRoot\$biosRel.*" -Force -ErrorAction SilentlyContinue }
                Remove-Item "$menuRoot\efi\microsoft\boot\bcd.*" -Force -ErrorAction SilentlyContinue
            }

            if ($kind -eq 'windows') {
                Set-Step (T 'stBcd') 100
                $bcdRoot = $main; if ($layout -eq 'dual') { $bcdRoot = $boot }
                foreach ($bcd in "$bcdRoot\boot\bcd", "$bcdRoot\efi\microsoft\boot\bcd") {
                    if (Test-Path -LiteralPath $bcd) {
                        $r = Invoke-Native "$env:windir\System32\bcdedit.exe" "/store `"$bcd`" /set {default} bootmenupolicy Legacy"
                        if ($r.Code -ne 0) { Log $r.Out }
                    }
                }
                Remove-Item "$bcdRoot\boot\bcd.*", "$bcdRoot\efi\microsoft\boot\bcd.*" -Force -ErrorAction SilentlyContinue
            }
            # setup options: for a main Windows image, or a Windows Setup ISO added as an extra
            if ($kind -eq 'windows' -or @(@($Prm.Extras) | Where-Object { $_ -and $_.IsWin }).Count) {
                Set-Step (T 'stUnattend') 100
                $target = Join-Path $main 'AutoUnattend.xml'
                if ($Prm.CustomXml) {
                    Copy-Item -LiteralPath $Prm.CustomXml -Destination $target -Force
                    Log (T 'logWritten' $target)
                } elseif ($Prm.UnattendXml) {
                    Write-Text $target $Prm.UnattendXml
                    Log (T 'logWritten' $target)
                }
                if ($Prm.AutoCmd -and $Prm.AutoCmdB64) {
                    [IO.File]::WriteAllBytes((Join-Path $main 'auto.cmd'), [Convert]::FromBase64String($Prm.AutoCmdB64))
                    Log (T 'logWritten' (Join-Path $main 'auto.cmd'))
                }
                # drivers: Windows Setup looks for \$WinPEDriver$ on every drive, loads the drivers there (a disk it
                # could not see shows up) and installs them into the new Windows too. No WIM is changed.
                if ($Prm.DrvOn) {
                    Set-Step (T 'stDrivers') 100
                    try { [void](Copy-Drivers (Join-Path $main '$WinPEDriver$')) }
                    catch { Log (T 'logDrvFail' $_.Exception.Message); $sync.DoneWarn = $true }
                }
            }
        } else {
            # --- Windows To Go
            Set-Step (T 'stApply' $Prm.Index) 0
            Invoke-DismApply (Join-Path $root $Prm.InstallRel) $Prm.Index "$main\"
            Check-Cancel

            Set-Step (T 'stBcdboot') 100
            $r = Invoke-Native "$env:windir\System32\bcdboot.exe" "`"$main\Windows`" /s $boot /f ALL"
            Log $r.Out
            if ($r.Code -ne 0) {
                # Newer Windows 11 builds (e.g. 26H1 / 28000) enforce 2023 Secure Boot CA (EFI_EX) checks in bcdboot
                # and can fail with exit code 193 (0xC1) on older Windows 8/10 images; retry with the image's own bcdboot.exe.
                $imgBcd = Join-Path $main 'Windows\System32\bcdboot.exe'
                if (Test-Path -LiteralPath $imgBcd -PathType Leaf) {
                    Log (T 'logBcdRetry' $r.Code)
                    try { $r = Invoke-Native $imgBcd "`"$main\Windows`" /s $boot /f ALL"; Log $r.Out } catch { Log $_.Exception.Message }
                }
            }
            if ($r.Code -ne 0) { throw (T 'errBcdboot' $r.Code) }
            if (!(Test-Path -LiteralPath "$boot\bootmgr") -and (Test-Path -LiteralPath "$root\bootmgr")) {
                Copy-Item -LiteralPath "$root\bootmgr" -Destination "$boot\bootmgr" -Force
            }
            # Windows Memory Diagnostic of a menu whose memory test program the image does not have (Windows 11 26H2 comes
            # without \Windows\Boot\PCAT\memtest.exe): bcdboot puts it on the menu anyway, where it does not start
            foreach ($mt in @(@("$boot\Boot\BCD", "$boot\Boot\memtest.exe", 'BIOS'), @("$boot\EFI\Microsoft\Boot\BCD", "$boot\EFI\Microsoft\Boot\memtest.efi", 'UEFI'))) {
                if (-not (Test-Path -LiteralPath $mt[0]) -or (Test-Path -LiteralPath $mt[1])) { continue }
                $st = "/store `"$($mt[0])`" "
                [void](Invoke-Native "$env:windir\System32\bcdedit.exe" ($st + '/toolsdisplayorder {memdiag} /remove'))
                $r = Invoke-Native "$env:windir\System32\bcdedit.exe" ($st + '/delete {memdiag} /f')
                if ($r.Code -eq 0) { Log (T 'logNoMemtest' $mt[2]) } else { Log ([string]$r.Out).Trim() }
                Remove-Item "$($mt[0]).*" -Force -ErrorAction SilentlyContinue
            }

            Set-Step (T 'stUnattend') 100
            if ($Prm.OfflineXml) {
                $spx = Join-Path $main 'Windows\System32\san_policy.xml'
                Write-Text $spx $Prm.OfflineXml
                $r = Invoke-Native "$env:windir\System32\Dism.exe" "/English /Image:$main\ /Apply-Unattend:`"$spx`""
                if ($r.Code -ne 0) { Log $r.Out } else { Log (T 'logWritten' $spx) }
            }
            $panther = Join-Path $main 'Windows\Panther\unattend.xml'
            if ($Prm.CustomXml) {
                [void][IO.Directory]::CreateDirectory((Split-Path $panther -Parent))
                Copy-Item -LiteralPath $Prm.CustomXml -Destination $panther -Force
                Log (T 'logWritten' $panther)
            } elseif ($Prm.UnattendXml) {
                Write-Text $panther $Prm.UnattendXml
                Log (T 'logWritten' $panther)
            }
            # drivers go straight into the applied Windows (DISM, offline)
            if ($Prm.DrvOn) {
                Set-Step (T 'stDrivers') 100
                $tmp = $null
                try {
                    $dir = $Prm.DrvPath
                    if ($Prm.DrvHost) {
                        $tmp = Join-Path $env:TEMP ('wbs_drv_' + [guid]::NewGuid().ToString('N'))
                        $dir = $tmp
                        if (-not (Copy-Drivers $tmp)) { throw (T 'errDrvNone') }
                    }
                    $r = Invoke-Native "$env:windir\System32\Dism.exe" "/English /Image:$main\ /Add-Driver /Driver:`"$dir`" /Recurse"
                    if ($r.Code -ne 0) { Log $r.Out; throw (T 'errDism' $r.Code) }
                    Log (T 'logDrvWtg' ([regex]::Matches($r.Out, '(?im)^\s*Installing \d+ of \d+')).Count)
                } catch { Log (T 'logDrvFail' $_.Exception.Message); $sync.DoneWarn = $true }
                finally { if ($tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } }
            }
        }

        # --- hide the FAT32 boot/system partition when the main partition holds everything
        Set-Step (T 'stFinal') 100
        if ($bp -and ($layout -eq 'wtg' -or $kind -eq 'windows')) {
            try { Remove-PartitionAccessPath -DiskNumber $D -PartitionNumber $bp.PartitionNumber -AccessPath "$boot\" -ErrorAction Stop } catch { Log $_.Exception.Message }
            if ($Prm.Scheme -eq 'GPT') {
                Invoke-Diskpart -NoThrow @("select disk $D", "select partition $($bp.PartitionNumber)",
                                           'set id=c12a7328-f81f-11d2-ba4b-00a0c93ec93b override', 'exit')
            }
        }
        # an empty drive gets no WinBoot.id: its content is the user's, USB -> ISO does not take it
        if ($kind -ne 'empty') { Write-WbsId $main $bp $mp $layout $kind }
        # what every extra ISO brought, so "Add / remove ISOs" can take it off again
        if ($kind -ne 'empty' -and $layout -ne 'wtg' -and $Prm.Extras -and @($Prm.Extras).Count) { $null = Write-XpManifests $main $Prm.Extras $xc $xIds }
        $sync.Result = 'ok'
    } catch {
        if ($sync.Cancel -or $_.Exception.Message -eq 'WTG_CANCELLED') {
            $sync.Result = 'cancel'; Log (T 'stCancelled')
        } else {
            $sync.Result = 'error'; $sync.Error = $_.Exception.Message; Log ('ERROR: ' + $_.Exception.Message)
        }
    } finally {
        if ($sync.Proc) { try { if (-not $sync.Proc.HasExited) { $sync.Proc.Kill() } } catch {}; $sync.Proc = $null }
        Close-BootWim -All
        if ($wimStage -and (Test-Path -LiteralPath $wimStage)) { Remove-Item -LiteralPath $wimStage -Recurse -Force -ErrorAction SilentlyContinue }
        foreach ($xs in $xSrc) { Dismount-Source $xs }
        Dismount-Source $src
        if ($hwStopped) { Start-Service ShellHWDetection -ErrorAction SilentlyContinue }
        $sync.Done = $true
    }
}

# USB drive prepared by WinBoot Studio -> bootable ISO (IMAPI2, UDF, BIOS + UEFI). The files of the boot partition come
# first: on a two-partition Windows Setup drive the main partition also holds the untouched boot files of the ISO.
$WorkerIso = {
    $Prm = $sync.Params
    $hwStopped = $false
    $out = $null; $done = $false
    $fsi = $null; $res = $null; $st = $null; $bos = $null

    try {
        $D = [int]$Prm.Disk
        Set-Step (T 'stIsoRead')
        try { Stop-Service ShellHWDetection -Force -ErrorAction Stop; $hwStopped = $true } catch {}
        $parts = @(Get-Partition -DiskNumber $D)
        $roots = New-Object System.Collections.Generic.List[string]
        foreach ($off in @($Prm.BootOffset, $Prm.MainOffset)) {
            if (-not $off) { continue }
            $p = $parts | Where-Object { [string]$_.Offset -eq $off } | Select-Object -First 1
            if (-not $p) { throw (T 'errIsoChanged') }
            $roots.Add((Open-Part $p))
        }
        $mainRoot = $roots[$roots.Count - 1]

        # --- the files; the first partition wins when both have the same file
        $map = New-Object 'System.Collections.Generic.Dictionary[string,System.IO.FileInfo]' ([StringComparer]::OrdinalIgnoreCase)
        $dup = 0; $total = 0.0; $big = $false
        foreach ($r in $roots) {
            $len = $r.Length + 1
            foreach ($top in @(Get-ChildItem -LiteralPath "$r\" -Force)) {
                if ($top.Name -in 'System Volume Information', '$RECYCLE.BIN') { continue }
                $fl = @($top)
                if ($top.PSIsContainer) { $fl = @(Get-ChildItem -LiteralPath $top.FullName -Recurse -File -Force) }
                foreach ($f in $fl) {
                    Check-Cancel
                    $rel = $f.FullName.Substring($len)
                    if ($rel -match '^WinBoot\\(WinBoot\.id|bios\.img|uefi\.img|extras\\)') { continue }
                    if ($map.ContainsKey($rel)) { $dup++; continue }
                    $map[$rel] = $f; $total += $f.Length
                    if ($f.Length -ge 4GB) { $big = $true }
                }
            }
        }
        # no "Press any key to boot from CD or DVD" on BIOS: etfsboot.com asks only when \boot\bootfix.bin is on the disc
        if ($map.ContainsKey('boot\bootfix.bin')) { $total -= $map['boot\bootfix.bin'].Length; [void]$map.Remove('boot\bootfix.bin'); Log (T 'logIsoNoPrompt' 'BIOS' 'boot\bootfix.bin') }
        Log (T 'logIsoFiles' $map.Count ($total / 1GB) $dup)

        # --- CD boot images. UEFI: efisys_noprompt.bin of Windows first (no "Press any key"), else the image of the source
        #     ISO kept by WinBoot Studio, else efisys.bin. BIOS: the kept image, else etfsboot.com.
        $boot = @()
        foreach ($fw in 'bios', 'uefi') {
            $plat = 0; if ($fw -eq 'uefi') { $plat = 0xEF }
            $file = $null; $media = 0
            $kept = Join-Path $mainRoot "WinBoot\$fw.img"
            $np = 'efi\microsoft\boot\efisys_noprompt.bin'
            if ($fw -eq 'uefi' -and $map.ContainsKey($np)) {
                $file = $map[$np].FullName
                Log (T 'logIsoNoPrompt' 'UEFI' $np)
            } elseif (Test-Path -LiteralPath $kept) {
                $file = $kept
                $m = 0; if ([int]::TryParse([string]$Prm.Id["$($fw)Media"], [ref]$m)) { $media = $m }
            } else {
                $cand = @('boot\etfsboot.com'); if ($fw -eq 'uefi') { $cand = @('efi\microsoft\boot\efisys.bin') }
                foreach ($c in $cand) { if ($map.ContainsKey($c)) { $file = $map[$c].FullName; break } }
            }
            if ($file) { $boot += [pscustomobject]@{ Fw = $fw; Plat = $plat; File = $file; Media = $media }; Log (T 'logIsoBoot' $fw.ToUpperInvariant() $file) }
            else { Log (T 'logIsoNoFw' $fw.ToUpperInvariant()) }
        }
        if (-not $boot.Count) { throw (T 'errIsoNoBoot') }

        # --- room for the ISO
        $outDir = [IO.Path]::GetDirectoryName($Prm.Out)
        $need = $total * 1.02 + 64MB
        try {
            $free = [double](New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($Prm.Out))).AvailableFreeSpace
            if (Test-Path -LiteralPath $Prm.Out) { $free += (Get-Item -LiteralPath $Prm.Out).Length }
            if ($free -lt $need) { throw (T 'errIsoSpace' $outDir ($need / 1GB) ($free / 1GB)) }
        } catch [System.ArgumentException] {}

        # --- file system image (UDF: files over 4 GB, like the Windows ISOs)
        Set-Step (T 'stIsoBuild')
        $fsi = New-Object -ComObject IMAPI2FS.MsftFileSystemImage
        $fsi.FileSystemsToCreate = 4
        $fsi.UDFRevision = 0x102
        $fsi.FreeMediaBlocks = 0
        $vol = ([string]$Prm.Label -creplace '[^A-Za-z0-9_\-]', '_').Trim('_')
        if (-not $vol) { $vol = 'WINBOOT' }
        if ($vol.Length -gt 32) { $vol = $vol.Substring(0, 32) }
        $fsi.VolumeName = $vol
        $dirs = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        $i = 0
        foreach ($rel in @($map.Keys | Sort-Object)) {
            Check-Cancel
            $seg = $rel.Split('\'); $acc = ''
            for ($k = 0; $k -lt $seg.Count - 1; $k++) {
                if ($acc) { $acc += '\' }
                $acc += $seg[$k]
                if ($dirs.Add($acc)) { $fsi.Root.AddDirectory($acc) }
            }
            $fsi.Root.AddFile($rel, [W10SD.Iso]::OpenStream($map[$rel].FullName))
            $i++
            if ($i % 50 -eq 0) { $sync.Percent = $i * 100.0 / $map.Count; $sync.Detail = $rel }
        }
        $bos = [System.Collections.Generic.List[object]]::new()
        foreach ($b in $boot) {
            $bo = New-Object -ComObject IMAPI2FS.BootOptions
            $bo.Manufacturer = 'WinBoot'
            $bo.PlatformId = $b.Plat
            $bo.AssignBootImage([W10SD.Iso]::OpenStream($b.File))
            # set after the image: IMAPI picks a floppy emulation for 1.44 / 2.88 MB images by itself
            $bo.Emulation = $b.Media
            $bos.Add($bo)
        }
        if ($bos.Count -gt 1) { [W10SD.Iso]::SetBootOptions($fsi, $bos.ToArray()) } else { $fsi.BootImageOptions = $bos[0] }
        $sync.Detail = ''; $sync.Percent = -1
        $res = $fsi.CreateResultImage()
        $st = $res.ImageStream
        $size = [double]$res.TotalBlocks * $res.BlockSize

        # --- write it
        Set-Step (T 'stIsoWrite' ([IO.Path]::GetFileName($Prm.Out))) 0
        $out = New-Object IO.FileStream($Prm.Out, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::Read, 1MB)
        $buf = New-Object byte[] (4MB)
        $sw = [Diagnostics.Stopwatch]::StartNew(); $last = -1000; $w = 0.0
        while (($n = [W10SD.Iso]::Pump($st, $out, $buf)) -gt 0) {
            Check-Cancel
            $w += $n
            if ($sw.ElapsedMilliseconds - $last -ge 200) {
                $last = $sw.ElapsedMilliseconds
                $eta = '--:--:--'
                if ($sw.Elapsed.TotalSeconds -gt 1) { $eta = [TimeSpan]::FromSeconds([math]::Round(($size - $w) / ($w / $sw.Elapsed.TotalSeconds))).ToString('hh\:mm\:ss') }
                $sync.Percent = [math]::Min(100, $w * 100 / $size)
                $sync.Detail = T 'dtIsoWrite' (Format-Bytes $w) (Format-Bytes $size) $eta
            }
        }
        $out.Dispose(); $out = $null
        $sync.Percent = 100; $sync.Detail = ''
        Log (T 'logIsoDone' $Prm.Out (Format-Bytes $w))
        $sync.DoneText = T 'stIsoDone'
        $done = $true
        $sync.Result = 'ok'
    } catch {
        if ($sync.Cancel -or $_.Exception.Message -eq 'WTG_CANCELLED') {
            $sync.Result = 'cancel'; Log (T 'stCancelled')
        } else {
            $sync.Result = 'error'; $sync.Error = $_.Exception.Message; Log ('ERROR: ' + $_.Exception.Message)
        }
    } finally {
        if ($out) { try { $out.Dispose() } catch {} }
        if (-not $done -and $Prm.Out -and (Test-Path -LiteralPath $Prm.Out)) { Remove-Item -LiteralPath $Prm.Out -Force -ErrorAction SilentlyContinue }
        # IMAPI keeps the files of the drive open until its objects are gone
        $st = $null; $res = $null; $bos = $null; $fsi = $null
        [GC]::Collect(); [GC]::WaitForPendingFinalizers(); [GC]::Collect()
        Close-Parts

        if ($hwStopped) { Start-Service ShellHWDetection -ErrorAction SilentlyContinue }
        $sync.Done = $true
    }
}

# Extra ISOs of a drive prepared by WinBoot Studio, changed without formatting it: the ones switched off are taken off
# (their files and boot menu entries, as \WinBoot\extras\*.lst lists them), new ones are put on like when a drive is made.
$WorkerManage = {
    $Prm = $sync.Params
    $hwStopped = $false
    $xc = @{ Src = ([System.Collections.Generic.List[object]]::new()); Plan = ([System.Collections.Generic.List[object]]::new())
             Menus = ([System.Collections.Generic.List[object]]::new()); Tools = ([System.Collections.Generic.List[object]]::new())
             Shared = ([System.Collections.Generic.List[object]]::new()) }
    try {
        $D = [int]$Prm.Disk
        $exe = "$env:windir\System32\bcdedit.exe"
        Set-Step (T 'stIsoRead')
        try { Stop-Service ShellHWDetection -Force -ErrorAction Stop; $hwStopped = $true } catch {}
        $parts = @(Get-Partition -DiskNumber $D)
        $side = @{}
        foreach ($k in 'boot', 'main') {
            $off = $Prm.MainOffset; if ($k -eq 'boot') { $off = $Prm.BootOffset }
            if (-not $off) { continue }
            $p = $parts | Where-Object { [string]$_.Offset -eq $off } | Select-Object -First 1
            if (-not $p) { throw (T 'errMgChanged') }
            $side[$k] = Open-Part $p
        }
        $main = $side.main
        # the boot menu is on the FAT32 partition of a two-partition drive; one partition holds both sides otherwise
        $menuRoot = $main; if ($side.boot) { $menuRoot = $side.boot } else { $side.boot = $main }
        $biosRel = Find-BiosBcd $menuRoot
        $uefiBcd = "$menuRoot\efi\microsoft\boot\bcd"
        $hasU = Test-Path -LiteralPath $uefiBcd
        if (-not $biosRel -and -not $hasU) { throw (T 'errMgNoBcd') }
        $arch = 'amd64'
        foreach ($a in @(@('bootx64.efi', 'amd64'), @('bootaa64.efi', 'arm64'), @('bootia32.efi', 'x86'))) {
            if (Test-Path -LiteralPath "$menuRoot\efi\boot\$($a[0])") { $arch = $a[1]; break }
        }
        $mdir = Join-Path $main 'WinBoot\extras'
        $mans = @(foreach ($f in @(Get-ChildItem -LiteralPath $mdir -Filter '*.lst' -File -Force -ErrorAction SilentlyContinue)) { Read-XpManifest $f.FullName })
        $rm = @($mans | Where-Object { @($Prm.Remove) -contains [IO.Path]::GetFileName($_.Path) })
        $keep = @($mans | Where-Object { @($Prm.Remove) -notcontains [IO.Path]::GetFileName($_.Path) })

        # --- take ISOs off
        if ($rm.Count) {
            Set-Step (T 'stMgRemove') 100
            foreach ($m in $rm) {
                Check-Cancel
                $nb = 0
                foreach ($b in $m.Bcd) {
                    $store = $uefiBcd; if ($b.Fw -eq 'bios') { if (-not $biosRel) { continue }; $store = "$menuRoot\$biosRel" }
                    if (-not (Test-Path -LiteralPath $store)) { continue }
                    $r = Invoke-Native $exe "/store `"$store`" /delete $($b.Id) /cleanup"
                    if ($r.Code -eq 0) { $nb++ } else { Log $r.Out }
                }
                $nf = 0; $nk = 0
                foreach ($f in $m.Files) {
                    # a file another ISO on the drive needs as well stays; that ISO owns it from now on
                    $heir = $null
                    foreach ($o in $keep) { if (@($o.Shared | Where-Object { $_.Side -eq $f.Side -and $_.Rel -ieq $f.Rel }).Count) { $heir = $o; break } }
                    if ($heir) {
                        foreach ($q in @($heir.Shared | Where-Object { $_.Side -eq $f.Side -and $_.Rel -ieq $f.Rel })) { [void]$heir.Shared.Remove($q) }
                        $heir.Files.Add([pscustomobject]@{ Side = $f.Side; Rel = $f.Rel }); $heir.Dirty = $true
                        $nk++; continue
                    }
                    $fp = Join-Path $side[$f.Side] $f.Rel
                    if (Test-Path -LiteralPath $fp -PathType Leaf) { Remove-Item -LiteralPath $fp -Force; $nf++ }
                    # and the folders it leaves empty
                    $dir = Split-Path $fp -Parent
                    while ($dir -and $dir.Length -gt 3 -and (Test-Path -LiteralPath $dir) -and -not @(Get-ChildItem -LiteralPath $dir -Force).Count) {
                        Remove-Item -LiteralPath $dir -Force; $dir = Split-Path $dir -Parent
                    }
                }
                Remove-Item -LiteralPath $m.Path -Force
                Log (T 'logMgRemoved' $m.Name $nf $nb)
                if ($nk) { Log (T 'logMgKept' $m.Name $nk) }
            }
            foreach ($m in $keep) { if ($m.Dirty) { Save-XpManifest $m } }
            if ($biosRel) { Repair-BcdDefault "$menuRoot\$biosRel" }
            if ($hasU) { Repair-BcdDefault $uefiBcd }
        }

        # --- put new ISOs on
        $add = @(@($Prm.Add) | Where-Object { $_ })
        $newMans = @()
        if ($add.Count) {
            Set-Step (T 'stXpPrepare')
            # every path already on the drive (both partitions share one name space, like when the drive is made)
            $taken = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
            foreach ($r0 in @($side.Values | Sort-Object -Unique)) {
                $len = $r0.Length + 1
                foreach ($top in @(Get-ChildItem -LiteralPath "$r0\" -Force)) {
                    if ($top.Name -in 'System Volume Information', '$RECYCLE.BIN', 'WinBoot') { continue }
                    $fl = @($top); if ($top.PSIsContainer) { $fl = @(Get-ChildItem -LiteralPath $top.FullName -Recurse -File -Force) }
                    foreach ($f in $fl) { [void]$taken.Add($f.FullName.Substring($len)) }
                }
            }
            $xc.Layout = $Prm.Layout; $xc.Kind = 'winpe'; if ($Prm.Mode -eq 'setup') { $xc.Kind = 'windows' }
            $xc.Arch = $arch; $xc.Bypass = [bool]$Prm.Bypass; $xc.BiosRel = $biosRel; $xc.Taken = $taken
            $xc.HasBcd = @{ bios = [bool]$biosRel; uefi = $hasU }
            Plan-Extras $add $xc
            # room on each partition, and the FAT32 file size limit
            $need = @{}
            foreach ($p in $xc.Plan) {
                $root = $side[$p.Side]
                $need[$root] = [double]$need[$root] + $p.File.Length
                if ($Prm.Layout -eq 'dual' -and $p.Side -eq 'boot' -and $p.File.Length -ge 4GB) { throw (T 'errFat32Big') }
            }
            foreach ($root in @($need.Keys)) {
                $free = [double](Get-Volume -DriveLetter $root[0]).SizeRemaining
                if ($need[$root] + 32MB -gt $free) {
                    if ($Prm.Layout -eq 'dual' -and $root -eq $side.boot) { throw (T 'errMgBootSpace' $root ($need[$root] / 1GB) ($free / 1GB)) }
                    throw (T 'errMgSpace' $root ($need[$root] / 1GB) ($free / 1GB))
                }
            }
            $jobs = [System.Collections.Generic.List[object]]::new()
            foreach ($p in $xc.Plan) { $jobs.Add([pscustomobject]@{ File = $p.File; Dest = (Join-Path $side[$p.Side] $p.Rel) }) }
            Set-Step (T 'stCopy') 0
            Copy-WithProgress $jobs
            $ids = @()
            if ($xc.Menus.Count -or $xc.Tools.Count) {
                Set-Step (T 'stXpMenu') 100
                foreach ($fw in 'bios', 'uefi') {
                    if ($fw -eq 'bios' -and -not $biosRel) { continue }
                    $bcd = "$menuRoot\$biosRel"; if ($fw -eq 'uefi') { $bcd = $uefiBcd }
                    $ms = @($xc.Menus | Where-Object { $_.Fw -eq $fw })
                    $ts = @(); if ($fw -eq 'bios') { $ts = $xc.Tools.ToArray() }
                    if (($ms.Count -or $ts.Count) -and (Test-Path -LiteralPath $bcd)) {
                        # the wait the drive has; a drive made without a menu (wait 0) gets one now, else the new entries could not be chosen
                        $to = Get-BcdTimeout $bcd; if ($to -le 0) { $to = 30 }
                        $ids += @(Add-ExtraMenus $bcd $ms $fw $to '' $ts)
                    }
                }
            }
            # one array, one item per new ISO (no @(): that would wrap it once more)
            $newMans = Write-XpManifests $main $add $xc $ids
            foreach ($x in $add) { Log (T 'logMgAdded' $x.Name) }
        }

        # the stores of the drive's boot menu
        $stores = @()
        if ($biosRel) { $stores += , @('bios', "$menuRoot\$biosRel") }
        if ($hasU) { $stores += , @('uefi', $uefiBcd) }
        $byFile = @{}
        foreach ($m in $keep) { $byFile[[IO.Path]::GetFileName($m.Path).ToLowerInvariant()] = $m }

        # --- new names of ISOs on the drive: their menu entries get the new name in place of the old one (an ISO with
        # several entries keeps the part after it, e.g. "Name - Recovery")
        foreach ($q in @($Prm.Rename | Where-Object { $_ })) {
            $m = $byFile[([string]$q.File).ToLowerInvariant()]; if (-not $m) { continue }
            $nn = ([string]$q.Name).Replace('"', '').Trim(); if (-not $nn -or $nn -ceq $m.Name) { continue }
            foreach ($b in $m.Bcd) {
                $st = @($stores | Where-Object { $_[0] -eq $b.Fw })[0]; if (-not $st) { continue }
                $r = Invoke-Native $exe "/store `"$($st[1])`" /enum $($b.Id) /v"
                if ($r.Code -ne 0) { Log $r.Out; continue }
                $desc = $nn
                if ($r.Out -match '(?m)^description\s+(.+?)\s*$') {
                    $old = $Matches[1]
                    if ($m.Name -and $old.StartsWith($m.Name, [StringComparison]::OrdinalIgnoreCase)) { $desc = $nn + $old.Substring($m.Name.Length) }
                }
                $r = Invoke-Native $exe "/store `"$($st[1])`" /set $($b.Id) description `"$desc`""
                if ($r.Code -ne 0) { Log $r.Out }
            }
            Log (T 'logMgRename' $m.Name $nn)
            $m.Name = $nn; Save-XpManifest $m
        }

        # --- the order of the extra ISOs ($Prm.Order: "f:<record file>" for one on the drive, "n:<index>" for a new one):
        # their boot menu entries are put in that order, and every record gets its place
        if (@($Prm.Order).Count) {
            $ordered = @(foreach ($k in @($Prm.Order)) {
                if ($k -like 'f:*') { $byFile[$k.Substring(2).ToLowerInvariant()] }
                elseif ($k -like 'n:*' -and $newMans) { $j = [int]$k.Substring(2); if ($j -lt $newMans.Count) { $newMans[$j] } }
            }) | Where-Object { $_ }
            foreach ($fw in 'bios', 'uefi') {
                if ($fw -eq 'bios' -and -not $biosRel) { continue }
                $bcd = "$menuRoot\$biosRel"; if ($fw -eq 'uefi') { if (-not $hasU) { continue }; $bcd = $uefiBcd }
                Set-BcdOrder $bcd @(foreach ($m in $ordered) { foreach ($b in $m.Bcd) { if ($b.Fw -eq $fw) { $b.Id } } }) $fw
            }
            for ($i = 0; $i -lt $ordered.Count; $i++) {
                if ([int]$ordered[$i].Order -ne $i) { $ordered[$i].Order = $i; Save-XpManifest $ordered[$i] }
            }
        }

        # --- default entry ("main": the main image, "f:<record file>" / "n:<index>": an extra ISO) and wait
        if ($Prm.Default -or $null -ne $Prm.Timeout) {
            $dm = $null
            if ($Prm.Default -like 'f:*') { $dm = $byFile[([string]$Prm.Default).Substring(2).ToLowerInvariant()] }
            elseif ($Prm.Default -like 'n:*' -and $newMans) { $j = [int]([string]$Prm.Default).Substring(2); if ($j -lt $newMans.Count) { $dm = $newMans[$j] } }
            $xids = @{}
            foreach ($m in @(@($keep) + @($newMans) | Where-Object { $_ })) { foreach ($b in $m.Bcd) { $xids[([string]$b.Id).ToLowerInvariant()] = $true } }
            foreach ($st in $stores) {
                $fw = $st[0]; $bcd = $st[1]
                if (-not (Test-Path -LiteralPath $bcd)) { continue }
                if ($Prm.Default) {
                    $id = $null; $label = $null
                    if ($Prm.Default -eq 'main') {
                        # the first entry of the menu that belongs to no extra ISO
                        $r = Invoke-Native $exe "/store `"$bcd`" /enum {bootmgr} /v"
                        $in = $false
                        foreach ($l in ([string]$r.Out -split "`r?`n")) {
                            $g = $null
                            if ($l -match '^displayorder\s+(\{[^}]+\})') { $in = $true; $g = $Matches[1] }
                            elseif ($in) { if ($l -match '^\s+(\{[^}]+\})') { $g = $Matches[1] } else { break } }
                            if ($g -and -not $xids.ContainsKey($g.ToLowerInvariant())) { $id = $g; break }
                        }
                        $label = T 'xpDefMain'
                    } elseif ($dm) {
                        $id = @($dm.Bcd | Where-Object { $_.Fw -eq $fw } | ForEach-Object { $_.Id })[0]; $label = $dm.Name
                    }
                    if ($id) {
                        $r = Invoke-Native $exe "/store `"$bcd`" /default $id"
                        if ($r.Code -eq 0) { Log (T 'logMgDefault' $fw.ToUpperInvariant() $label) } else { Log $r.Out }
                    }
                }
                if ($null -ne $Prm.Timeout) {
                    $r = Invoke-Native $exe "/store `"$bcd`" /timeout $([int]$Prm.Timeout)"
                    if ($r.Code -eq 0) { Log (T 'logMgTimeout' $fw.ToUpperInvariant() ([int]$Prm.Timeout)) } else { Log $r.Out }
                }
            }
        }
        # bcdedit's log files next to the stores
        if ($biosRel) { Remove-Item "$menuRoot\$biosRel.*" -Force -ErrorAction SilentlyContinue }
        Remove-Item "$uefiBcd.*" -Force -ErrorAction SilentlyContinue

        # --- the list of extra ISOs in WinBoot.id (USB -> ISO shows it): ISOs put on with v2 (no record), then the others
        $idf = Join-Path $main 'WinBoot\WinBoot.id'
        if (Test-Path -LiteralPath $idf) {
            $now = @(foreach ($f in @(Get-ChildItem -LiteralPath $mdir -Filter '*.lst' -File -Force -ErrorAction SilentlyContinue)) { Read-XpManifest $f.FullName }) | Sort-Object Order, Added
            $names = @(@($Prm.Old) + @($now | ForEach-Object { $_.Name }) | Where-Object { $_ } | ForEach-Object { ([string]$_).Replace(';', ',') })
            $lines = @(foreach ($l in [IO.File]::ReadAllLines($idf, [Text.Encoding]::UTF8)) { if ($l -match '^Extras=') { 'Extras=' + ($names -join '; ') } else { $l } })
            [IO.File]::WriteAllLines($idf, [string[]]$lines, (New-Object System.Text.UTF8Encoding $false))
        }
        $sync.DoneText = T 'stMgDone'
        $sync.Result = 'ok'
    } catch {
        if ($sync.Cancel -or $_.Exception.Message -eq 'WTG_CANCELLED') {
            $sync.Result = 'cancel'; Log (T 'stCancelled')
        } else {
            $sync.Result = 'error'; $sync.Error = $_.Exception.Message; Log ('ERROR: ' + $_.Exception.Message)
        }
    } finally {
        Close-BootWim -All
        foreach ($xs in $xc.Src) { Dismount-Source $xs }
        Close-Parts
        if ($hwStopped) { Start-Service ShellHWDetection -ErrorAction SilentlyContinue }
        $sync.Done = $true
    }
}

# a drive back to a normal one: MBR, one partition the size of the drive
$WorkerRestore = {
    $Prm = $sync.Params
    $hwStopped = $false
    try {
        $D = [int]$Prm.Disk
        Set-Step (T 'stRestore')
        try { Stop-Service ShellHWDetection -Force -ErrorAction Stop; $hwStopped = $true } catch {}
        # FAT32 over 32 GB: Windows does not format it, so the partition is made empty (type 0C, FAT32 LBA) and
        # WinBoot Studio writes the file system itself
        $big = $Prm.FS -eq 'FAT32' -and [double](Get-Disk -Number $D).Size -gt 32GB
        $lines = @("select disk $D", 'attributes disk clear readonly noerr', 'online disk noerr', 'clean', 'convert mbr')
        if ($big) { $lines += @('create partition primary id=0c', 'assign') }
        else { $lines += @('create partition primary', "format fs=$($Prm.FS.ToLowerInvariant()) label=`"$($Prm.Label)`" quick", 'assign') }
        Invoke-Diskpart ($lines + @('rescan', 'exit'))
        $letter = ''; $p = @()
        for ($i = 0; $i -lt 20 -and -not $letter; $i++) {
            $p = @(Get-Partition -DiskNumber $D -ErrorAction SilentlyContinue | Sort-Object Offset | Select-Object -Last 1)
            if ($p.Count -and [int]$p[0].DriveLetter -ne 0) { $letter = "$($p[0].DriveLetter):" } else { Start-Sleep -Milliseconds 250 }
        }
        if ($big) {
            if (-not $letter) { throw (T 'errNoLetter') }
            $bps = [int](Get-Disk -Number $D).LogicalSectorSize; if ($bps -le 0) { $bps = 512 }
            $r = [W10SD.Fat32]::Format("\\.\$letter", [int64]$p[0].Size, [int64]($p[0].Offset / $bps), $bps, $Prm.Label)
            Log (T 'logRsFat32' $r)
            # the volume is mounted again with the new file system on its next use
            for ($i = 0; $i -lt 20; $i++) {
                $v = Get-Volume -DriveLetter $letter[0] -ErrorAction SilentlyContinue
                if ($v -and [string]$v.FileSystemType -eq 'FAT32') { break }
                [void](Test-Path -LiteralPath "$letter\"); Start-Sleep -Milliseconds 250
            }
        }
        Log (T 'stRsDone' $letter)
        $sync.DoneText = T 'stRsDone' $letter
        $sync.Result = 'ok'
    } catch {
        $sync.Result = 'error'; $sync.Error = $_.Exception.Message; Log ('ERROR: ' + $_.Exception.Message)
    } finally {
        if ($hwStopped) { Start-Service ShellHWDetection -ErrorAction SilentlyContinue }
        $sync.Done = $true
    }
}

# capacity and write test of a USB drive: the drive is erased, written (all of it or 512-1023 samples of 1 MB spread
# over it) and read back. A drive that shows more space than it has either fails past its real end or writes there over
# its beginning; the sectors tell where they were written, so the real size can be worked out. At the end the drive
# gets one partition again: the whole drive, or only the part that worked.
$WorkerTest = {
    $Prm = $sync.Params
    $hwStopped = $false; $h = $null

    try {
        $D = [int]$Prm.Disk
        Set-Step (T 'stTsClean')
        try { Stop-Service ShellHWDetection -Force -ErrorAction Stop; $hwStopped = $true } catch {}
        Invoke-Diskpart @("select disk $D", 'attributes disk clear readonly noerr', 'online disk noerr', 'clean', 'rescan', 'exit')
        $size = [double](Get-Disk -Number $D).Size
        $chunk = 4MB; if (-not $Prm.Full) { $chunk = 1MB }
        $last = [math]::Floor($size / $chunk) * $chunk - $chunk
        if ($Prm.Full) { $n = [int64]($last / $chunk) + 1; $offs = { param($i) [int64]$i * $chunk } }
        else {
            # 512 to 1023 samples on a power-of-two grid: a drive that writes past its real end over its beginning
            # (its real size a multiple of a large power of two, as flash chips are) lands on another sample
            $grid = [int64]1MB; while ($size / ($grid * 2) -ge 512) { $grid *= 2 }
            $n = [int64][math]::Floor($size / $grid); $offs = { param($i) [int64]$i * $grid }
        }
        $seed = [int64](Get-Random -Minimum 1 -Maximum ([int64]::MaxValue))
        $bad = New-Object System.Collections.Generic.List[object]
        $h = [W10SD.RawDisk]::OpenTest($D)
        Log (T 'logTsInfo' (Format-Bytes $size) $n (Format-Bytes ($n * $chunk)))

        # write, then read: a drive that writes past its real end over its beginning only shows it when all is written
        $maxIoErr = 16; $readEnd = $n
        foreach ($pass in 'write', 'read') {
            $lim = $n; if ($pass -eq 'read') { $lim = $readEnd }
            if ($lim -le 0) { continue }
            $t0 = Get-Date; $mb = 0.0; $ioStreak = 0
            $step = T 'stTsWrite'; if ($pass -eq 'read') { $step = T 'stTsRead' }
            Set-Step $step ([double]@{ write = 0; read = 50 }[$pass])
            for ($i = 0; $i -lt $lim; $i++) {
                Check-Cancel
                $o = & $offs $i
                try {
                    if ($pass -eq 'write') { [W10SD.RawDisk]::TestWrite($h, $o, $chunk, $seed) }
                    else {
                        $r = [W10SD.RawDisk]::TestRead($h, $o, $chunk, $seed)
                        if ($r -ne -1) { $bad.Add([pscustomobject]@{ Off = $o; From = $r }) }
                    }
                    $ioStreak = 0
                } catch {
                    # a write or read that fails: that place does not work
                    $bad.Add([pscustomobject]@{ Off = $o; From = -2 })
                    $em = $_.Exception.Message; if ($_.Exception.InnerException) { $em = $_.Exception.InnerException.Message }
                    if ($pass -eq 'write') { Log (T 'logTsIoErr' (Format-Bytes $o) $em) }
                    $ioStreak++
                    if ($ioStreak -ge $maxIoErr) {
                        Log (T 'logTsIoStop' $ioStreak (Format-Bytes $o) $em)
                        if ($pass -eq 'write') { $readEnd = $i - $ioStreak + 1 }
                        break
                    }
                }
                $mb += $chunk / 1MB
                if ($i % 8 -eq 0 -or $i -eq $lim - 1) {
                    $pct = ($i + 1) / $lim * 50; if ($pass -eq 'read') { $pct += 50 }
                    $sec = [math]::Max(0.1, ((Get-Date) - $t0).TotalSeconds)
                    $sync.Status = '{0}  {1} / {2}' -f $step, (Format-Bytes (($i + 1) * $chunk)), (Format-Bytes ($lim * $chunk)); $sync.Percent = $pct
                    $sync.Detail = '{0:N1} MB/s' -f ($mb / $sec)
                }
            }
            Log ('{0}: {1:N1} MB/s' -f $step, ($mb / [math]::Max(0.1, ((Get-Date) - $t0).TotalSeconds)))
        }
        $h.Dispose(); $h = $null
        [W10SD.RawDisk]::TestEnd()

        # the part that works: up to the first place that failed, or (data written further on came back here) the
        # distance between the two places, the real size of the drive
        $good = $size
        foreach ($b in $bad) {
            $g = $b.Off
            if ($b.From -gt $b.Off) { $g = $b.From - $b.Off }
            if ($g -lt $good) { $good = $g }
        }
        $label = 'USB'
        if ($bad.Count) {
            Log (T 'logTsBad' $bad.Count (Format-Bytes $good))
            $mbUse = [int64][math]::Floor($good / 1MB) - 1
            $lines = @("select disk $D", 'clean', 'convert mbr')
            if ($mbUse -ge 64) {
                $fs = 'exfat'; if ($good -le 32GB) { $fs = 'fat32' }
                $lines += @("create partition primary size=$mbUse", "format fs=$fs label=`"$label`" quick", 'assign')
            }
            Invoke-Diskpart ($lines + @('rescan', 'exit'))
            $msg = T 'stTsBad' (Format-Bytes $size) (Format-Bytes $good)
            if ($mbUse -lt 64) { $msg = T 'stTsDead' (Format-Bytes $size) }
            $sync.DoneText = $msg; $sync.DoneWarn = $true; $sync.DoneMsg = $msg
        } else {
            $fs = 'exfat'; if ($size -le 32GB) { $fs = 'fat32' }
            Invoke-Diskpart @("select disk $D", 'clean', 'convert mbr', 'create partition primary', "format fs=$fs label=`"$label`" quick", 'assign', 'rescan', 'exit')
            $k = 'stTsOk'; if (-not $Prm.Full) { $k = 'stTsOkQuick' }
            $sync.DoneText = T $k (Format-Bytes $size); $sync.DoneMsg = $sync.DoneText
        }
        Log $sync.DoneText
        $sync.Result = 'ok'
    } catch {
        if ($sync.Cancel -or $_.Exception.Message -eq 'WTG_CANCELLED') {
            $sync.Result = 'cancel'; Log (T 'stCancelled'); Log (T 'logTsCancel')
        } else {
            $sync.Result = 'error'; $sync.Error = $_.Exception.Message; Log ('ERROR: ' + $_.Exception.Message)
        }
    } finally {
        if ($h) { $h.Dispose() }
        [W10SD.RawDisk]::TestEnd()
        if ($hwStopped) { Start-Service ShellHWDetection -ErrorAction SilentlyContinue }
        $sync.Done = $true
    }
}

# WinPE in the boot menu of this PC: a WIM, or the WIM entries of a WinPE ISO / extracted ISO folder, are started from a
# partition the boot manager can read. A WIM alone goes to \WinBoot; the files of an ISO go to the root of the partition
# at the same paths as in the ISO (without its own boot files), so a WinPE that looks for its folders on the drives (e.g.
# \SSTR of Sergei Strelec) finds them. \WinBoot (hidden) holds boot.sdi and one record per source (<id>.lst: its boot
# entries, the files it brought, and files it needs that were already there from another source), so it can be removed
# again without touching anything else. The system BCD store is backed up before it is changed.
$WorkerPeBoot = {
    $Prm = $sync.Params
    $exe = "$env:windir\System32\bcdedit.exe"
    $made = New-Object System.Collections.Generic.List[string]
    $copied = New-Object System.Collections.Generic.List[string]
    $src = $null; $man = $null; $ps = $null
    # '' : the store of this PC; '/store "<path>" ' : the store of another disk
    $pre = ''
    function Get-Guid([string]$s) { if ($s -match '\{[0-9a-fA-F-]{36}\}') { return $Matches[0] }; throw (T 'errPbBcd' $s.Trim()) }
    function Invoke-Bcd([string]$a) {
        $r = Invoke-Native $exe ($pre + $a)
        if ($r.Code -ne 0) { throw (T 'errPbBcd' ([string]$r.Out).Trim()) }
        return [string]$r.Out
    }
    try {
        $L = $Prm.Letter; $dir = "$L\WinBoot"
        Set-Step (T 'stPbCopy')
        # the boot menus written: this PC's, or the UEFI and BIOS ones of the chosen disk (found before anything is copied)
        $stores = @([pscustomobject]@{ Fw = $Prm.Fw; Path = ''; Kind = '' })
        if ($Prm.Target -eq 'disk') {
            $ps = Open-PeStores ([int]$Prm.Disk)
            $stores = @(foreach ($fw in 'uefi', 'bios') {
                $sp = $ps.Uefi; if ($fw -eq 'bios') { $sp = $ps.Bios }
                if ($sp -and @($Prm.Entries | Where-Object { $_.Fw -eq $fw }).Count) { [pscustomobject]@{ Fw = $fw; Path = $sp; Kind = "$fw." } }
            })
            if (-not $stores.Count) { throw (T 'errPbStore') }
        }
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        try { (Get-Item -LiteralPath $dir -Force).Attributes = 'Directory, Hidden, System' } catch {}

        # what the other sources on this partition brought or use (records in \WinBootPE: added with an earlier version)
        $owned = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
        foreach ($f in @(foreach ($q in $dir, "$L\WinBootPE") { Get-ChildItem -LiteralPath $q -Filter '*.lst' -File -Force -ErrorAction SilentlyContinue })) {
            $m = Read-XpManifest $f.FullName
            foreach ($x in @($m.Files) + @($m.Shared)) { [void]$owned.Add($x.Rel) }
        }

        # --- the files: rel path -> source file
        $jobs = New-Object System.Collections.Generic.List[object]
        $shared = New-Object System.Collections.Generic.List[string]
        $ents = @($Prm.Entries)
        if ($Prm.Mode -eq 'wim') {
            $jobs.Add([pscustomobject]@{ File = (Get-Item -LiteralPath $Prm.Wim -Force); Dest = "$dir\$($Prm.File)"; Rel = "WinBoot\$($Prm.File)" })
        } else {
            $src = Mount-Source $Prm.Src (-not [bool]$Prm.IsDir)
            $root = $src.Root.TrimEnd('\')
            $skipTop = 'bootmgr', 'bootmgr.efi', 'autorun.inf', 'boot', 'efi', '[BOOT]', 'System Volume Information', '$RECYCLE.BIN', 'WinBoot', 'WinBootPE'
            $skip = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
            foreach ($w in @($Prm.Skip)) { [void]$skip.Add(([string]$w).TrimStart('\')) }
            # the WIMs of the chosen entries are copied even when they are in a folder left out (\boot\boot.wim)
            $want = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
            foreach ($e in @($Prm.Entries)) { [void]$want.Add(([string]$e.Wim).TrimStart('\')) }
            $cand = New-Object System.Collections.Generic.List[object]
            foreach ($top in @(Get-ChildItem -LiteralPath "$root\" -Force)) {
                $out = $skipTop -contains $top.Name
                $fl = @($top); if ($top.PSIsContainer) { $fl = @(Get-ChildItem -LiteralPath $top.FullName -Recurse -File -Force) }
                foreach ($f in $fl) {
                    Check-Cancel
                    $rel = $f.FullName.Substring($root.Length + 1)
                    if ($skip.Contains($rel) -or ($out -and -not $want.Contains($rel))) { continue }
                    $cand.Add([pscustomobject]@{ File = $f; Rel = $rel })
                }
            }
            # nothing but the chosen WIMs (and loose root files like autorun.ico or readme.txt): there are no folders for
            # the WinPE to look for, so the WIMs go to \WinBoot like a single WIM and nothing is put at the root
            $extra = @($cand | Where-Object { -not $want.Contains($_.Rel) -and ($_.Rel.Contains('\') -or $_.Rel -notmatch '\.(ico|txt|htm|html|url|nfo|md|pdf)$') })
            if (-not $extra.Count) {
                $base = ($Prm.Name -creplace '[^A-Za-z0-9_.-]', '_').Trim('_.'); if (-not $base) { $base = 'winpe' }
                $map = @{}
                foreach ($w in $want) {
                    $fi = @($cand | Where-Object { $_.Rel -ieq $w })[0]
                    if (-not $fi) { continue }
                    $b = $base
                    if ($want.Count -gt 1) { $b = $base + '_' + ([IO.Path]::GetFileNameWithoutExtension($w) -creplace '[^A-Za-z0-9_.-]', '_') }
                    $fn = "$b.wim"; $k = 2
                    while ((Test-Path -LiteralPath "$dir\$fn") -or @($map.Values) -contains $fn) { $fn = $b + '_' + $k + '.wim'; $k++ }
                    $map[$w.ToLowerInvariant()] = $fn
                    $jobs.Add([pscustomobject]@{ File = $fi.File; Dest = "$dir\$fn"; Rel = "WinBoot\$fn" })
                }
                $ents = @(foreach ($e in $ents) {
                    $n = $map[([string]$e.Wim).TrimStart('\').ToLowerInvariant()]
                    if ($n) { $e = $e.PSObject.Copy(); $e.Wim = "WinBoot\$n" }
                    $e
                })
                $cand.Clear()
            }
            $conflict = New-Object System.Collections.Generic.List[string]
            foreach ($c in $cand) {
                $f = $c.File; $rel = $c.Rel
                $dest = "$L\$rel"
                if (Test-Path -LiteralPath $dest) {
                    # already there from another source of ours, the same file: used, not copied again
                    if ($owned.Contains($rel) -and (Get-Item -LiteralPath $dest -Force).Length -eq $f.Length) { $shared.Add($rel); continue }
                    $conflict.Add($rel); continue
                }
                $jobs.Add([pscustomobject]@{ File = $f; Dest = $dest; Rel = $rel })
            }
            if ($conflict.Count) {
                $shown = @($conflict | Select-Object -First 8 | ForEach-Object { "$L\$_" }) -join "`n"
                if ($conflict.Count -gt 8) { $shown += "`n..." }
                throw (T 'errPbConflict' $shown)
            }
        }
        $need = [double](@($jobs | ForEach-Object { $_.File.Length }) | Measure-Object -Sum).Sum
        $free = [double](Get-Volume -DriveLetter $L[0]).SizeRemaining
        if ($free -lt $need + 64MB) { throw (T 'errPbSpace' $L (Format-Bytes $need)) }
        Log (T 'logPbFiles' $jobs.Count (Format-Bytes $need) $shared.Count)

        foreach ($j in $jobs) { $copied.Add($j.Dest) }
        Copy-WithProgress $jobs.ToArray()
        if (-not (Test-Path -LiteralPath "$dir\boot.sdi")) { Copy-Item -LiteralPath $Prm.Sdi -Destination "$dir\boot.sdi" -Force }
        Check-Cancel

        # DOS tools of Sergei Strelec (\SSTR\DOS\<name>.mbr: GRUB4DOS that starts <name>.iso / .img / .ima of the same
        # folder): on the Tools list of a BIOS menu, which starts them like a boot sector. Names and order from its menu.lst.
        $tools = @()
        if ($Prm.Mode -ne 'wim') {
            $have = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
            foreach ($x in @($jobs | ForEach-Object { $_.Rel }) + @($shared)) { [void]$have.Add($x) }
            $names = @{}; $order = @{}; $i = 0
            # culture-invariant in themselves (I <-> i also when the casing fix at the top of the file is not in effect)
            $ro = [Text.RegularExpressions.RegexOptions]'IgnoreCase, CultureInvariant'
            $rx = @{ title = [regex]::new('^\s*i?f?title\s+\[if exist /SSTR/DOS/([^/\]]+)\.\w+\]\s*(.+?)\s*$', $ro)
                     mbr = [regex]::new('^SSTR\\DOS\\([^\\]+)\.mbr$', $ro) }
            if (Test-Path -LiteralPath "$root\SSTR\menu.lst") {
                foreach ($ml in [IO.File]::ReadAllLines("$root\SSTR\menu.lst", [Text.Encoding]::Default)) {
                    $mm = $rx.title.Match($ml)
                    if ($mm.Success) {
                        $k = $mm.Groups[1].Value.ToLowerInvariant()
                        if (-not $names.ContainsKey($k)) { $names[$k] = $mm.Groups[2].Value; $order[$k] = $i++ }
                    }
                }
            }
            $tools = @(foreach ($x in $have) {
                $mm = $rx.mbr.Match($x); if (-not $mm.Success) { continue }
                $b = $mm.Groups[1].Value; $k = $b.ToLowerInvariant()
                # only with the image it starts
                $img = [regex]::new('^SSTR\\DOS\\' + [regex]::Escape($b) + '\.(iso|img|ima)$', $ro)
                if (-not @($have | Where-Object { $img.IsMatch($_) }).Count) { continue }
                $n = $b; $o = 999
                if ($names.ContainsKey($k)) { $n = $names[$k]; $o = $order[$k] }
                [pscustomobject]@{ Name = $n.Replace('"', "'"); Path = '\' + $x; Order = $o }
            }) | Sort-Object Order, Name
        }

        # --- the boot menu
        Set-Step (T 'stPbBcd') 96
        $bdir = Join-Path $env:ProgramData 'WinBoot Studio'
        if (-not (Test-Path -LiteralPath $bdir)) { New-Item -ItemType Directory -Path $bdir -Force | Out-Null }
        $ids = New-Object System.Collections.Generic.List[string]
        foreach ($st in $stores) {
            $pre = ''
            if ($st.Path) {
                # another disk's store is not in use: a copy of the file is its backup
                $bak = Join-Path $bdir ('BCD_disk{0}_{1}_{2:yyyyMMdd_HHmmss}.bak' -f $Prm.Disk, $st.Fw, (Get-Date))
                Copy-Item -LiteralPath $st.Path -Destination $bak -Force
                $pre = "/store `"$($st.Path)`" "
            } else {
                $bak = Join-Path $bdir ('BCD_{0:yyyyMMdd_HHmmss}.bak' -f (Get-Date))
                [void](Invoke-Bcd "/export `"$bak`"")
            }
            Log (T 'logPbBackup' $bak)
            foreach ($e in @($ents | Where-Object { $_.Fw -eq $st.Fw })) {
                $nm =([string]$e.Name).Replace('"', "'")
                $dev = Get-Guid (Invoke-Bcd "/create /d `"$nm`" /device"); $made.Add("$pre|$dev")
                # another disk: its partition as a partition of that disk (hd_partition). With partition= a disk attached
                # from a VHD file is stored as "inside the file C:\...\x.vhdx of this PC", which the PC starting it does not
                # have. The RAM disk of the entry can only be given by drive letter: it gets this partition afterwards (BcdFix).
                $sdiDev = "partition=$L"; if ($st.Path) { $sdiDev = "hd_partition=$L" }
                [void](Invoke-Bcd "/set $dev ramdisksdidevice $sdiDev")
                [void](Invoke-Bcd "/set $dev ramdisksdipath \WinBoot\boot.sdi")
                $os = Get-Guid (Invoke-Bcd "/create /d `"$nm`" /application osloader"); $made.Add("$pre|$os")
                $rd = "ramdisk=[$L]\$(([string]$e.Wim).TrimStart('\')),$dev"
                [void](Invoke-Bcd "/set $os device $rd")
                [void](Invoke-Bcd "/set $os osdevice $rd")
                [void](Invoke-Bcd "/set $os path $($e.Path)")
                [void](Invoke-Bcd "/set $os systemroot $($e.SysRoot)")
                [void](Invoke-Bcd "/set $os winpe yes")
                [void](Invoke-Bcd "/set $os detecthal yes")
                # the entry's own start settings from the ISO (e.g. the "Native (Old PC)" entries of Sergei Strelec)
                foreach ($o in @($e.Opts)) { if ($o.Name -notin 'winpe', 'detecthal') { [void](Invoke-Native $exe "$pre/set $os $($o.Name) $($o.Value)") } }
                [void](Invoke-Bcd "/displayorder $os /addlast")
                $ids.Add("$($st.Kind)os|$os"); $ids.Add("$($st.Kind)dev|$dev")
                Log (T 'logPbAdded' $nm $os ("$L\" + ([string]$e.Wim).TrimStart('\')))
            }
            if ($st.Fw -eq 'bios' -and @($tools).Count) {
                $tdev = "partition=$L"; if ($st.Path) { $tdev = "hd_partition=$L" }
                foreach ($t in $tools) {
                    $tid = Get-Guid (Invoke-Bcd "/create /d `"$($t.Name)`" /application bootsector"); $made.Add("$pre|$tid")
                    [void](Invoke-Bcd "/set $tid device $tdev")
                    [void](Invoke-Bcd "/set $tid path `"$($t.Path)`"")
                    [void](Invoke-Bcd "/toolsdisplayorder $tid /addlast")
                    $ids.Add("$($st.Kind)tool|$tid")
                }
                Log (T 'logPbTools' @($tools).Count (@($tools | ForEach-Object { $_.Name }) -join ', '))
            }
            # a disk attached from a VHD file: bcdedit wrote the WIM's partition as "inside the VHD file of this PC"
            if ($st.Path) {
                $n = [W10SD.BcdFix]::PlainRamdisks($st.Path)
                if ($n) { Log (T 'logPbPlain' $st.Fw.ToUpperInvariant() $n) }
            }
            if ($null -ne $Prm.Timeout) { [void](Invoke-Bcd "/timeout $([int]$Prm.Timeout)") }
            # another disk's menu as text (Legacy): the boot manager shows it itself, before Windows starts, so it is
            # there on the first start of a Windows To Go too (the graphical one is drawn by the Windows being started)
            if ($st.Path) {
                $r = Invoke-Native $exe "$pre/set {default} bootmenupolicy Legacy"
                if ($r.Code -eq 0) { Log (T 'logPbLegacy' $st.Fw.ToUpperInvariant()) } else { Log ([string]$r.Out).Trim() }
            }
        }
        $pre = ''

        # --- the record
        $man = "$dir\$($Prm.Id).lst"
        $lines = New-Object System.Collections.Generic.List[string]
        $lines.Add("Name=$($Prm.Name)"); $lines.Add("Source=$($Prm.Src)$($Prm.Wim)"); $lines.Add(('Added={0:yyyy-MM-dd HH:mm:ss}' -f (Get-Date)))
        foreach ($i in $ids) { $lines.Add("Bcd=$i") }
        foreach ($j in $jobs) { $lines.Add("File=main|$($j.Rel)") }
        foreach ($s in $shared) { $lines.Add("Shared=main|$s") }
        [IO.File]::WriteAllLines($man, [string[]]$lines, (New-Object System.Text.UTF8Encoding $false))
        $made.Clear(); $copied.Clear()
        $sync.DoneText = T 'stPbDone' $Prm.Name; $sync.DoneMsg = $sync.DoneText
        $sync.Result = 'ok'
    } catch {
        # what was made is taken back: the boot entries and the copied files
        foreach ($g in @($made)) { $a = $g.Split([char[]]'|', 2); [void](Invoke-Native $exe "$($a[0])/delete $($a[1]) /f") }
        foreach ($f in @($copied)) { if (Test-Path -LiteralPath $f) { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue } }
        # and the folders that were made for them and are empty now
        $dirs = @($copied | ForEach-Object { $p = [IO.Path]::GetDirectoryName($_); while ($p -and $p.Length -gt 3) { $p; $p = [IO.Path]::GetDirectoryName($p) } } | Sort-Object -Unique | Sort-Object Length -Descending)
        foreach ($p in $dirs) { if ((Test-Path -LiteralPath $p) -and -not @(Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue).Count) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue } }
        if ($sync.Cancel -or $_.Exception.Message -eq 'WTG_CANCELLED') {
            $sync.Result = 'cancel'; Log (T 'stCancelled')
        } else {
            $sync.Result = 'error'; $sync.Error = $_.Exception.Message; Log ('ERROR: ' + $_.Exception.Message)
        }
    } finally {
        if ($src) { Dismount-Source $src }
        if ($ps) { Close-PeStores $ps }
        $sync.Done = $true
    }
}


function Start-Worker([scriptblock]$Script, [hashtable]$Params, [scriptblock]$OnDone) {
    $str = $Lang.en.Clone()
    foreach ($k in $Lang[$App.Lang].Keys) { $str[$k] = $Lang[$App.Lang][$k] }
    $sync.Str = $str; $sync.Params = $Params; $sync.Culture = [Threading.Thread]::CurrentThread.CurrentCulture
    $sync.Done = $false; $sync.Cancel = $false; $sync.Result = $null; $sync.Error = $null
    $sync.Percent = -1; $sync.Status = ''; $sync.Detail = ''; $sync.Proc = $null; $sync.Scan = $null; $sync.DoneText = $null; $sync.DoneWarn = $false; $sync.DoneMsg = $null

    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'STA'; $rs.ThreadOptions = 'ReuseThread'
    $rs.Open()
    $rs.SessionStateProxy.SetVariable('sync', $sync)
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    [void]$ps.AddScript($WorkerCommon.ToString() + "`r`nfunction Find-BiosBcd {" + $FindBiosBcd.ToString() + "}`r`n" +
                        "function Read-XpManifest {" + $ReadXpManifest.ToString() + "}`r`n" +
                        "function Open-PeStores {" + $OpenPeStores.ToString() + "}`r`nfunction Close-PeStores {" + $ClosePeStores.ToString() + "}`r`n" +
                        "function Test-StandaloneWim {" + $TestStandaloneWim.ToString() + "}`r`n" +
                        $WorkerLib.ToString() + "`r`n" + $Script.ToString())
    $App.Worker   = @{ PS = $ps; RS = $rs; Handle = $ps.BeginInvoke() }
    $App.OnDone   = $OnDone
    $App.JobStart = Get-Date
    $JobTimer.Start()
}
#endregion

#region ---------------------------------------------------------------- Helpers (UI thread)
function P([double]$v) { return [W10SD.Theme]::Px($v) }
function Place($c, [int]$x, [int]$y, [int]$w, [int]$h) { [W10SD.Theme]::Place($c, $x, $y, $w, $h) }

function New-Text($Parent, [int]$x, [int]$y, [int]$w, [int]$h, $Font, $Color) {
    $l = New-Object System.Windows.Forms.Label
    $l.UseMnemonic = $false; $l.AutoSize = $false; $l.BackColor = [System.Drawing.Color]::Transparent
    $l.Font = $Font; $l.ForeColor = $Color
    Place $l $x $y $w $h
    $Parent.Controls.Add($l)
    return $l
}
function New-Caption($Parent, [int]$x, [int]$y, [int]$w) { return (New-Text $Parent $x $y $w 18 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)) }
function New-Ctl([string]$Type, $Parent, [int]$x, [int]$y, [int]$w, [int]$h) {
    $c = New-Object "W10SD.$Type"
    Place $c $x $y $w $h
    $Parent.Controls.Add($c)
    return $c
}

function Write-Log([string]$Msg) {
    $sync.Log.Enqueue(('[{0:HH:mm:ss}] {1}' -f (Get-Date), $Msg))
    Read-LogQueue
}
function Read-LogQueue {
    $line = $null
    $sb = New-Object System.Text.StringBuilder
    while ($sync.Log.TryDequeue([ref]$line)) { [void]$sb.Append($line).Append("`r`n") }
    if (-not ($sb.Length -and $LogBox)) { return }
    # follow new lines while the end is in view; a reader who scrolled up stays where they are
    $end = $LogBox.GetPositionFromCharIndex([math]::Max(0, $LogBox.TextLength - 1))
    $atEnd = ($LogBox.TextLength -eq 0) -or ($end.Y -le $LogBox.ClientSize.Height + 2 * $LogBox.Font.Height)
    $LogBox.AppendText($sb.ToString())
    if ($atEnd) { $LogBox.SelectionStart = $LogBox.TextLength; $LogBox.SelectionLength = 0; $LogBox.ScrollToCaret() }
}

# returns 'OK' / 'Yes' / 'No' / 'Cancel'
function Show-Msg([string]$Text, [string]$Kind = 'info', [string]$Buttons = 'OK', [string]$OkText = '') {
    $k = @{ info = 0; warn = 1; error = 2; question = 3 }[$Kind]
    $title = @{ info = $AppName; warn = (T 'warnTitle'); error = (T 'errTitle'); question = $AppName }[$Kind]
    switch ($Buttons) {
        'YesNo'    { $names = @((T 'btnNo'), (T 'btnYes')); $codes = @('No', 'Yes'); $prim = 1; $cancel = 0 }
        'OKCancel' { $ok = $OkText; if (-not $ok) { $ok = T 'btnOK' }; $names = @((T 'btnCancelDlg'), $ok); $codes = @('Cancel', 'OK'); $prim = 1; $cancel = 0 }
        default    { $names = @((T 'btnOK')); $codes = @('OK'); $prim = 0; $cancel = 0 }
    }
    $owner = $null; if ($Form -and $Form.Visible) { $owner = $Form }
    $i = [W10SD.Dialogs]::Msg($owner, $title, $Text, [string[]]$names, $prim, $k, $cancel)
    return $codes[$i]
}

function Format-Size([double]$Bytes) {
    if ($Bytes -ge 1TB) { return ('{0:N1} TB' -f ($Bytes / 1TB)) }
    # non-breaking space keeps "1,5 GB" on one line
    if ($Bytes -ge 1GB) { return ('{0:N1}{1}GB' -f ($Bytes / 1GB), [char]0xA0) }
    return ('{0:N0}{1}MB' -f ($Bytes / 1MB), [char]0xA0)
}

function Get-TargetDisks {
    $w32 = @{}
    try { Get-CimInstance Win32_DiskDrive -ErrorAction Stop | ForEach-Object { $w32[[int]$_.Index] = $_ } } catch {}
    $list = foreach ($d in @(Get-Disk -ErrorAction SilentlyContinue)) {
        if ($d.IsBoot -or $d.IsSystem -or -not $d.Size) { continue }
        $bus = [string]$d.BusType
        $w   = $w32[[int]$d.Number]
        $removable = [bool]($w -and ([string]$w.MediaType -match 'Removable'))
        $isUsb = $bus -in 'USB', 'SD', 'MMC'
        $isVhd = $bus -match 'Virtual|File Backed'
        if (-not (($isUsb -and ($removable -or $tgHDD.Checked)) -or ($isVhd -and $tgVHD.Checked))) { continue }

        # the whole disk is erased, so the list shows the disk, not one of its volumes
        $model = ([string]$d.FriendlyName).Trim()
        if (-not $model) { $model = '{0} {1}' -f (T 'disk'), $d.Number }
        $letters = @(); $parts = @()
        foreach ($p in @(Get-Partition -DiskNumber $d.Number -ErrorAction SilentlyContinue | Sort-Object Offset)) {
            if ($p.Size -lt 16MB) { continue }
            $vol = $null
            try { $vol = $p | Get-Volume -ErrorAction Stop } catch {}
            $name = ''; $fs = ''
            if ($vol) { $name = [string]$vol.FileSystemLabel; $fs = [string]$vol.FileSystemType }
            if ($fs -match '^(Unknown|)$') { $fs = '' }
            if (-not $name) { $name = T 'noLabel' }
            if ([int]$p.DriveLetter -ne 0) { $letters += "$($p.DriveLetter):"; $name += " ($($p.DriveLetter):)" }
            $parts += (('{0} {1} {2}' -f $name, (Format-Size $p.Size), $fs).Trim())
        }
        $disp = '{2} {3}  ·  {0}  [{1}]' -f $model, (Format-Size $d.Size), (T 'disk'), $d.Number
        [pscustomobject]@{ Number = [int]$d.Number; Display = $disp; Size = [double]$d.Size; Removable = $removable
                           Bus = $bus; Model = $model; Style = [string]$d.PartitionStyle; Parts = $parts }
    }
    return @($list | Sort-Object Number)
}
#endregion

#region ---------------------------------------------------------------- Main window
$Form = New-Object W10SD.AppForm
$Form.Title = "$AppName  $AppVerText"
$Form.MinimizeBox = $true
$Form.SubtitleRight = 516
$Form.SetDesignSize(800, 682)

$btnLang  = New-Ctl 'FlatButton' $Form 526 24 104 34
$btnAbout = New-Ctl 'FlatButton' $Form 636 24 104 34
# theme switch: an icon only (sun in the dark theme, moon in the light one), so it needs no text in the language files
$btnTheme = New-Ctl 'FlatButton' $Form 746 24 34 34
$btnTheme.Font = [W10SD.Theme]::Icon
function Set-ThemeGlyph { $btnTheme.Text = if ([W10SD.Theme]::Light) { [string][char]0xE708 } else { [string][char]0xE706 } }
Set-ThemeGlyph

# --- card: source and target
$cardSrc = New-Ctl 'Card' $Form 20 84 380 424
$capImage   = New-Caption $cardSrc 18 46 344
$fldImage   = New-Ctl 'Field' $cardSrc 18 66 190 34
$fldImage.ReadOnly = $true
# an extracted ISO (a folder) as the source
$btnFolder  = New-Ctl 'FlatButton' $cardSrc 216 66 40 34
$btnFolder.Font = [W10SD.Theme]::Icon
$btnFolder.Text = [string][char]0xE8B7
$btnBrowse  = New-Ctl 'FlatButton' $cardSrc 262 66 100 34
$lblInfo    = New-Text $cardSrc 18 106 344 40 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
# empty drive: the UEFI:NTFS layout with nothing copied, for the user's own files
$tgEmpty    = New-Ctl 'Toggle' $cardSrc 18 148 344 26
$capDevice  = New-Caption $cardSrc 18 184 344
$dropDevice = New-Ctl 'DropField' $cardSrc 18 204 296 34
$btnRefresh = New-Ctl 'FlatButton' $cardSrc 322 204 40 34
$btnRefresh.Font = [W10SD.Theme]::Icon
$btnRefresh.Text = [string][char]0xE72C
$lblDevInfo = New-Text $cardSrc 18 242 344 38 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
$tgHDD      = New-Ctl 'Toggle' $cardSrc 18 284 344 26
$tgVHD      = New-Ctl 'Toggle' $cardSrc 18 316 344 26
$tgHDD.Checked = [bool][int](Get-Setting 'ListHDD' 0)
$tgVHD.Checked = [bool][int](Get-Setting 'ListVHD' 0)
$btnExtras  = New-Ctl 'FlatButton' $cardSrc 18 350 344 32
$lblSafe    = New-Text $cardSrc 18 390 344 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)

# --- card: options
$cardOpt = New-Ctl 'Card' $Form 412 84 368 424
$capMode     = New-Caption $cardOpt 18 46 332
$segMode     = New-Ctl 'Segmented' $cardOpt 18 66 332 34
$capLayout   = New-Caption $cardOpt 18 116 332
$segLayout   = New-Ctl 'Segmented' $cardOpt 18 136 332 34
$lblLayout   = New-Text $cardOpt 18 174 332 36 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
$capScheme   = New-Caption $cardOpt 18 222 158
$capFS       = New-Caption $cardOpt 192 222 158
$segScheme   = New-Ctl 'Segmented' $cardOpt 18 242 158 34
$segFS       = New-Ctl 'Segmented' $cardOpt 192 242 158 34
$segScheme.SetOptions([string[]]@('MBR', 'GPT'))
$segFS.SetOptions([string[]]@('NTFS', 'exFAT'))
$lblScheme   = New-Text $cardOpt 18 280 332 18 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
$capLabel    = New-Caption $cardOpt 18 314 158
$capCluster  = New-Caption $cardOpt 192 314 158
$fldLabel    = New-Ctl 'Field' $cardOpt 18 334 158 34
$fldLabel.MaxLength = 32
$dropCluster = New-Ctl 'DropField' $cardOpt 192 334 158 34
$tgQuick     = New-Ctl 'Toggle' $cardOpt 18 386 332 26
$tgQuick.Checked = $true

# --- card: status
$cardStat  = New-Ctl 'Card' $Form 20 520 760 94
$lblStatus = New-Text $cardStat 18 14 520 24 ([W10SD.Theme]::Bold) ([W10SD.Theme]::Text)
$lblTime   = New-Text $cardStat 540 14 202 24 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
$lblTime.TextAlign = 'MiddleRight'
$bar       = New-Ctl 'GlowBar' $cardStat 18 46 724 10
$lblDetail = New-Text $cardStat 18 62 724 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)

# --- bottom buttons
$btnLog   = New-Ctl 'FlatButton' $Form 20 628 120 38
$btnIso   = New-Ctl 'FlatButton' $Form 148 628 160 38
$btnTools = New-Ctl 'FlatButton' $Form 316 628 170 38
$btnClose = New-Ctl 'FlatButton' $Form 530 628 120 38
$btnStart = New-Ctl 'FlatButton' $Form 660 628 120 38
$btnStart.Primary = $true
$btnStart.Enabled = $false

$ToolTip = New-Object System.Windows.Forms.ToolTip
$ClusterVals = @(0, 4096, 8192, 16384, 32768, 65536)

# --- language menu
$LangMenu = [W10SD.DarkColors]::NewMenu()
foreach ($code in @($Lang.Keys | Sort-Object { $Lang[$_].langName })) {
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem($Lang[$code].langName)
    $mi.Tag = $code
    $mi.ForeColor = [W10SD.Theme]::Text
    $mi.Add_Click({ param($o, $e) Set-Language ([string]$o.Tag) })
    [void]$LangMenu.Items.Add($mi)
}

# --- tools menu (texts: Apply-Language, from the Tag)
$ToolsMenu = [W10SD.DarkColors]::NewMenu()
foreach ($it in @(@('mnuManage', { Start-Manage }), @('mnuRestore', { Start-Restore }), @('mnuUnattend', { [void](Show-UnattendBuilder $Form) }),
                  @('mnuHash', { Show-HashDialog }), @('mnuTest', { Start-Test }), @('mnuPeBoot', { Start-PeBoot }))) {
    $mi = New-Object System.Windows.Forms.ToolStripMenuItem
    $mi.Tag = $it[0]
    $mi.ForeColor = [W10SD.Theme]::Text
    $mi.Add_Click($it[1])
    [void]$ToolsMenu.Items.Add($mi)
}

# --- log window
$LogForm = New-Object W10SD.AppForm
$LogForm.Header = $false
$LogForm.ShowInTaskbar = $false
$LogForm.StartPosition = 'Manual'
$LogForm.SetDesignSize(700, 460)
$LogBox = New-Object System.Windows.Forms.RichTextBox
$LogBox.ReadOnly = $true; $LogBox.BorderStyle = 'None'; $LogBox.WordWrap = $false; $LogBox.DetectUrls = $false
$LogBox.BackColor = [W10SD.Theme]::Field; $LogBox.ForeColor = [W10SD.Theme]::Text; $LogBox.Font = [W10SD.Theme]::Mono
[W10SD.Glass]::DarkScroll($LogBox)
$logCard = New-Ctl 'Card' $LogForm 16 16 668 374
Place $LogBox 12 12 644 350
$logCard.Controls.Add($LogBox)
$btnLogClear = New-Ctl 'FlatButton' $LogForm 16 404 120 38
$btnLogSave  = New-Ctl 'FlatButton' $LogForm 434 404 120 38
$btnLogClose = New-Ctl 'FlatButton' $LogForm 564 404 120 38
$LogForm.Owner = $Form
$LogForm.Add_FormClosing({ param($o, $e) if ($e.CloseReason -eq 'UserClosing') { $e.Cancel = $true; $LogForm.Hide() } })
$btnLogClose.Add_Click({ $LogForm.Hide() })
$btnLogClear.Add_Click({ $LogBox.Clear() })
$btnLogSave.Add_Click({
    $f = New-Object System.Windows.Forms.SaveFileDialog -Property @{
        Filter = 'Log (*.log)|*.log|Text (*.txt)|*.txt'; FileName = ('WinBootStudio_{0:yyyyMMdd_HHmmss}.log' -f (Get-Date))
    }
    if ($f.ShowDialog($LogForm) -eq 'OK') { [IO.File]::WriteAllText($f.FileName, ($LogBox.Text -replace "`r?`n", "`r`n"), [Text.Encoding]::UTF8) }
})
#endregion

#region ---------------------------------------------------------------- UI state
function Get-Mode { if ($segMode.SelectedIndex -eq 1) { return 'wtg' } return 'setup' }

# extra WinPE ISOs can be added when the main image starts with the Windows Boot Manager (it has a BCD store)
function Test-XpAllowed {
    $sc = $App.Scan
    return [bool]($sc -and -not $tgEmpty.Checked -and (Get-Mode) -eq 'setup' -and $sc.Kind -in 'windows', 'winpe' -and ($sc.HasBcdBios -or $sc.HasBcdUefi))
}
function Get-ActiveExtras { if (Test-XpAllowed) { return @($App.Extras) } return @() }

function Test-DualPossible {
    $sc = $App.Scan
    if (-not $sc) { return $true }
    $xs = @(Get-ActiveExtras)
    $xWim = 0.0; $xMax = 0.0; $xTotal = 0.0
    foreach ($x in $xs) {
        # install.wim/esd of a Windows Setup ISO goes to the NTFS partition
        $mf = [double]$x.MaxFile; $tt = [double]$x.Total
        if ($x.IsWin) { $mf = [double]$x.MaxFat; $tt -= [double]$x.InstSize }
        $xWim = [math]::Max([double]$xWim, [double]$x.WimMax); $xMax = [math]::Max([double]$xMax, $mf); $xTotal += $tt
    }
    if ($sc.Kind -eq 'winpe') { return ([math]::Max([double]$sc.MaxFile, $xMax) -lt 4GB -and ($sc.TotalSize + $xTotal) -le 30GB) }
    if ($sc.Kind -eq 'windows') { return ([math]::Max([double]$sc.BootMax, $xWim) -lt 4GB) }
    return $true
}

# dual | uefintfs | wtg
function Get-EffectiveLayout {
    if ($tgEmpty.Checked) { return 'uefintfs' }
    if ((Get-Mode) -eq 'wtg') { return 'wtg' }
    switch ($segLayout.SelectedIndex) {
        1 { return 'dual' }
        2 { return 'uefintfs' }
    }
    if (Test-DualPossible) { return 'dual' }
    return 'uefintfs'
}

function Update-LayoutHint {
    $eff = Get-EffectiveLayout
    $kind = $null; if ($App.Scan) { $kind = $App.Scan.Kind }
    $lblLayout.ForeColor = [W10SD.Theme]::Dim
    if ($tgEmpty.Checked) { $lblLayout.Text = T 'hintEmpty'; return }
    switch ($eff) {
        'wtg'      { $txt = T 'hintWtg' }
        'uefintfs' { $txt = T 'hintUefi' }
        default    { if ($kind -eq 'winpe') { $txt = T 'hintDualPe' } else { $txt = T 'hintDualWin' } }
    }
    if ($eff -ne 'wtg' -and $segLayout.SelectedIndex -eq 0) {
        $name = T 'layDual'; if ($eff -eq 'uefintfs') { $name = T 'layUefi' }
        $txt = (T 'hintAuto' $name) + $txt
    }
    if ($eff -eq 'dual' -and -not (Test-DualPossible)) {
        $txt = T 'hintDualBad'
        $lblLayout.ForeColor = [W10SD.Theme]::Warn
    }
    $lblLayout.Text = $txt
}

function Update-ImageInfo {
    $sc = $App.Scan
    $lblInfo.ForeColor = [W10SD.Theme]::Dim
    if ($tgEmpty.Checked) { $lblInfo.Text = T 'infoEmpty'; return }
    if (-not $sc) { $fldImage.Text = ''; $lblInfo.Text = T 'imgPlaceholder'; return }
    switch ($sc.Kind) {
        'windows' { $lblInfo.Text = T 'infoWindows' $sc.Arch $sc.Editions.Count (Format-Size $sc.TotalSize) }
        'wimonly' { $lblInfo.Text = T 'infoWim' $sc.Arch $sc.Editions.Count }
        default   {
            if ($sc.IsWim) {
                $fws = @(); if ($sc.HasBcdBios) { $fws += 'BIOS' }; if ($sc.HasBcdUefi) { $fws += 'UEFI' }
                $lblInfo.Text = T 'infoWimPe' $sc.Arch (Format-Size $sc.MaxFile) ($fws -join ' + ')
            } else {
                $lblInfo.Text = T 'infoPe' (Format-Size $sc.TotalSize) (Format-Size $sc.MaxFile)
            }
        }
    }
}

function Update-DeviceInfo {
    $i = $dropDevice.SelectedIndex
    if ($i -lt 0 -or $i -ge $App.Devices.Count) { $lblDevInfo.Text = ''; return }
    $d = $App.Devices[$i]
    $kindTxt = T 'fixed'; if ($d.Removable) { $kindTxt = T 'removable' }
    $partTxt = T 'noParts'
    if ($d.Parts.Count) { $partTxt = $d.Parts -join '  ·  ' }
    $lblDevInfo.Text = ('{0}  |  {1}  |  {2}' -f $d.Bus, $kindTxt, $d.Style) + "`n" + (T 'lblParts') + ' ' + $partTxt
}

function Get-EraseText($Dev) {
    $t = $Dev.Display
    if ($Dev.Parts.Count) { $t += "`n" + (($Dev.Parts | ForEach-Object { '    • ' + $_ }) -join "`n") }
    return $t
}

function Update-Rules {
    $b = $App.Busy
    $kind = $null; if ($App.Scan) { $kind = $App.Scan.Kind }
    $empty = $tgEmpty.Checked
    # empty drive: no image, bootable disk mode, UEFI:NTFS layout
    if ($empty) { $kind = 'empty'; $segMode.SelectedIndex = 0; $segLayout.SelectedIndex = 2 }
    if ($kind -eq 'winpe') { $segMode.SelectedIndex = 0 }
    if ($kind -eq 'wimonly') { $segMode.SelectedIndex = 1 }
    $segMode.Enabled = (-not $b) -and ($kind -notin 'winpe', 'wimonly', 'empty')
    $wtg = (Get-Mode) -eq 'wtg'
    $segLayout.Enabled = (-not $b) -and (-not $wtg) -and (-not $empty)
    $tgEmpty.Enabled = -not $b
    $btnBrowse.Enabled = (-not $b) -and (-not $empty)
    $btnFolder.Enabled = $btnBrowse.Enabled
    $btnTools.Enabled = -not $b
    $fldImage.Enabled = -not $empty
    if ($wtg) { $segFS.SelectedIndex = 0 }
    $segFS.Enabled = (-not $b) -and (-not $wtg)
    foreach ($c in $dropDevice, $btnRefresh, $tgHDD, $tgVHD, $segScheme, $fldLabel, $dropCluster, $tgQuick) { $c.Enabled = -not $b }
    $btnExtras.Text = T 'btnExtras' @($App.Extras).Count
    # Windows To Go has no boot menu: the list is kept, but not used
    if ((Get-Mode) -eq 'wtg') { $btnExtras.Text = T 'btnExtrasWtg' }
    $btnExtras.Enabled = (-not $b) -and (Test-XpAllowed)
    $btnIso.Enabled = -not $b
    Update-LayoutHint
    $btnStart.Enabled = (-not $b) -and ($empty -or $null -ne $App.Scan) -and ($dropDevice.SelectedIndex -ge 0) -and ($App.Devices.Count -gt 0)
}

function Set-Status([string]$Text, $Color = $null) {
    if (-not $Color) { $Color = [W10SD.Theme]::Text }
    $lblStatus.ForeColor = $Color
    $lblStatus.Text = $Text
}

function Show-Idle {
    if ($App.Devices.Count) { $lblDetail.Text = T 'devFound' $App.Devices.Count } else { $lblDetail.Text = T 'devNone' }
}

function Refresh-Devices([switch]$KeepStatus) {
    $prev = $null
    if ($dropDevice.SelectedIndex -ge 0 -and $dropDevice.SelectedIndex -lt $App.Devices.Count) { $prev = $App.Devices[$dropDevice.SelectedIndex].Number }
    $Form.Cursor = 'WaitCursor'
    try { $App.Devices = @(Get-TargetDisks) } catch { $App.Devices = @(); Write-Log $_.Exception.Message }
    $Form.Cursor = 'Default'
    $sel = 0
    for ($i = 0; $i -lt $App.Devices.Count; $i++) { if ($App.Devices[$i].Number -eq $prev) { $sel = $i } }
    $dropDevice.Placeholder = T 'devNoneItem'
    $dropDevice.SetItems([string[]]@($App.Devices | ForEach-Object { $_.Display }), $sel)
    Update-DeviceInfo
    if (-not $KeepStatus -and -not $App.Busy) { Show-Idle }
    Update-Rules
}

function Set-Busy([bool]$Busy) {
    $App.Busy = $Busy
    if ($Busy) {
        $btnClose.Text = T 'btnCancel'
        $bar.Error = $false; $bar.Value = 0; $bar.Marquee = $true
        $lblTime.Text = '00:00:00'; $lblDetail.Text = ''
    } else {
        $btnClose.Text = T 'btnClose'
        $bar.Marquee = $false
    }
    $btnClose.Enabled = $true
    Update-Rules
}

function Request-Cancel {
    if ((Show-Msg (T 'askCancel') 'warn' 'YesNo') -ne 'Yes') { return $false }
    $sync.Cancel = $true
    $p = $sync.Proc
    if ($p) { try { if (-not $p.HasExited) { $p.Kill() } } catch {} }
    Set-Status (T 'stCancelling') ([W10SD.Theme]::Warn)
    $btnClose.Enabled = $false
    return $true
}

function Apply-Language {
    $Form.Text = "$AppName  $AppVerText"
    $Form.Subtitle = T 'subtitle'
    $btnLang.Text = $Lang[$App.Lang].langName + '  ' + [char]0x25BE
    $btnAbout.Text = T 'btnAbout'
    $cardSrc.Title = T 'cardSource'; $cardOpt.Title = T 'cardOptions'
    $capImage.Text = T 'lblImage'; $btnBrowse.Text = T 'btnBrowse'; $capDevice.Text = T 'lblDevice'
    $tgHDD.Text = T 'tgListHDD'; $tgVHD.Text = T 'tgListVHD'; $lblSafe.Text = T 'noteSafe'; $tgEmpty.Text = T 'tgEmpty'
    $capMode.Text = T 'lblMode'; $capLayout.Text = T 'lblLayout'; $capScheme.Text = T 'lblScheme'; $capFS.Text = T 'lblFS'
    $lblScheme.Text = T 'hintScheme'; $capLabel.Text = T 'lblLabel'; $capCluster.Text = T 'lblCluster'; $tgQuick.Text = T 'tgQuick'
    $segMode.SetOptions([string[]]@((T 'modeBoot'), (T 'modeWTG')))
    $segLayout.SetOptions([string[]]@((T 'layAuto'), (T 'layDual'), (T 'layUefi')))
    $dropCluster.SetItems([string[]]@((T 'clDefault'), ('4096 ' + (T 'bytes')), ('8192 ' + (T 'bytes')),
        ('16 ' + (T 'kb')), ('32 ' + (T 'kb')), ('64 ' + (T 'kb'))), ([math]::Max(0, $dropCluster.SelectedIndex)))
    $btnLog.Text = T 'btnLog'; $btnIso.Text = T 'btnIso'; $btnStart.Text = T 'btnStart'
    $btnTools.Text = (T 'btnTools') + '  ' + [char]0x25BE
    foreach ($mi in $ToolsMenu.Items) { $mi.Text = T ([string]$mi.Tag) }
    $ToolTip.SetToolTip($btnFolder, (T 'ttFolder'))
    if ($App.Busy) { $btnClose.Text = T 'btnCancel' } else { $btnClose.Text = T 'btnClose' }
    $ToolTip.SetToolTip($btnRefresh, (T 'ttRefresh'))
    $ToolTip.SetToolTip($btnExtras, (T 'ttExtras'))
    foreach ($mi in $LangMenu.Items) { $mi.Checked = ($mi.Tag -eq $App.Lang) }
    $LogForm.Text = T 'logTitle'; $btnLogClear.Text = T 'btnClear'; $btnLogSave.Text = T 'btnSave'; $btnLogClose.Text = T 'btnCloseDlg'
    Update-ImageInfo
    if (-not $App.Busy) {
        Set-Status (T 'ready') ([W10SD.Theme]::Ok)
        if ($Form.IsHandleCreated) { Refresh-Devices } else { Show-Idle }
    }
    Update-Rules
}

function Set-Language([string]$Code) {
    if (-not $Lang.ContainsKey($Code) -or $Code -eq $App.Lang) { return }
    $App.Lang = $Code
    Set-Setting 'Language' $Code
    Apply-Language
}
#endregion

#region ---------------------------------------------------------------- Unattend files
function Get-HostRegional {
    $il = $null
    try { $il = (Get-WinUserLanguageList)[0].InputMethodTips[0] } catch {}
    if (-not $il) { $k = (Get-Culture).KeyboardLayoutId; $il = '{0:X4}:{0:X8}' -f $k }
    $sl = (Get-Culture).Name
    try { $sl = (Get-WinSystemLocale).Name } catch {}
    $tz = $null
    try { $tz = (Get-TimeZone).Id } catch {}
    return @{ Input = $il; System = $sl; User = (Get-Culture).Name; TZ = $tz }
}

# $Arch: one architecture, or several joined with '+' (Windows Setup ISOs of different architectures on one drive):
# every component is then written once for each of them, and Setup uses the one that matches
# settings for the hive of the default user ($Hk: where it is loaded) that keep Windows quiet:
# $Msa: no "sign in with / back up to your Microsoft account" reminders (Start, Settings, "finish setting up" screen);
# $Apps: no apps installed silently for new accounts;
# $Ads: no ads, tips and suggestions in Start, search, the lock screen, Settings, Explorer and Store apps
function Get-UbQuietRegs([string]$Hk, [bool]$Msa, [bool]$Apps, [bool]$Ads) {
    $root = $Hk.Substring(0, $Hk.IndexOf('\Software'))
    $r = @()
    if ($Msa) {
        $r += "reg add $Hk\Explorer\Advanced /v Start_AccountNotifications /t REG_DWORD /d 0 /f"
        $r += "reg add $Hk\SystemSettings\AccountNotifications /v EnableAccountNotifications /t REG_DWORD /d 0 /f"
        $r += "reg add $Hk\UserProfileEngagement /v ScoobeSystemSettingEnabled /t REG_DWORD /d 0 /f"
    }
    if ($Apps) {
        foreach ($v in 'SilentInstalledAppsEnabled', 'PreInstalledAppsEnabled', 'OemPreInstalledAppsEnabled') {
            $r += "reg add $Hk\ContentDeliveryManager /v $v /t REG_DWORD /d 0 /f"
        }
    }
    if ($Ads) {
        # Start (recommendations), Explorer (OneDrive / sync provider ads)
        $r += "reg add $Hk\Explorer\Advanced /v Start_IrisRecommendations /t REG_DWORD /d 0 /f"
        $r += "reg add $Hk\Explorer\Advanced /v ShowSyncProviderNotifications /t REG_DWORD /d 0 /f"
        # lock screen, Start, Settings, notifications and the welcome screen after updates
        foreach ($v in 'SystemPaneSuggestionsEnabled', 'SoftLandingEnabled', 'RotatingLockScreenOverlayEnabled', 'SubscribedContent-310093Enabled',
                       'SubscribedContent-338387Enabled', 'SubscribedContent-338388Enabled', 'SubscribedContent-338389Enabled',
                       'SubscribedContent-353694Enabled', 'SubscribedContent-353696Enabled') {
            $r += "reg add $Hk\ContentDeliveryManager /v $v /t REG_DWORD /d 0 /f"
        }
        # search: no search highlights, no Bing web results
        $r += "reg add $Hk\SearchSettings /v IsDynamicSearchBoxEnabled /t REG_DWORD /d 0 /f"
        $r += "reg add $root\Software\Policies\Microsoft\Windows\Explorer /v DisableSearchBoxSuggestions /t REG_DWORD /d 1 /f"
        # Store apps: no advertising ID, no ads based on diagnostic data
        $r += "reg add $Hk\AdvertisingInfo /v Enabled /t REG_DWORD /d 0 /f"
        $r += "reg add $Hk\Privacy /v TailoredExperiencesWithDiagnosticDataEnabled /t REG_DWORD /d 0 /f"
        $r += 'reg add HKLM\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo /v DisabledByGroupPolicy /t REG_DWORD /d 1 /f'
    }
    return $r
}

function New-UnattendXml($Opt, [string]$Arch, [string]$Mode) {
    $archs = @(([string]$Arch -split '\+') | Where-Object { $_ } | Sort-Object -Unique); if (-not $archs.Count) { $archs = @('amd64') }
    $attr = ' processorArchitecture="{WBS_ARCH}" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"'
    $esc = { param($t) [Security.SecurityElement]::Escape([string]$t) }
    $pe = @(); $sp = @()
    if ($Mode -eq 'setup' -and $Opt.Req) {
        $pe = 'BypassTPMCheck', 'BypassSecureBootCheck', 'BypassRAMCheck', 'BypassStorageCheck', 'BypassCPUCheck' |
              ForEach-Object { "reg add HKLM\SYSTEM\Setup\LabConfig /v $_ /t REG_DWORD /d 1 /f" }
    }
    if ($Opt.MSA)       { $sp += 'reg add HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE /v BypassNRO /t REG_DWORD /d 1 /f' }
    if ($Opt.BitLocker) { $sp += 'reg add HKLM\SYSTEM\CurrentControlSet\Control\BitLocker /v PreventDeviceEncryption /t REG_DWORD /d 1 /f' }
    if ($Opt.MSA) {
        # and no reminders to sign in with a Microsoft account later (for every new account: the default user's hive)
        $sp += 'cmd /c reg load HKU\WbsDef "%SystemDrive%\Users\Default\NTUSER.DAT"'
        $sp += @(Get-UbQuietRegs 'HKU\WbsDef\Software\Microsoft\Windows\CurrentVersion' $true $false $false)
        $sp += 'reg unload HKU\WbsDef'
    }
    # no Microsoft account: BypassNRO (setup goes on without a network) + HideOnlineAccountScreens.
    # Without a fixed local account, Windows Setup then asks for the local user name and password itself,
    # so the same USB drive can be used on many PCs with different account names.
    $askLocal = $Opt.MSA -and -not $Opt.Local
    $hasOobe = $Opt.Local -or $Opt.Regional -or $Opt.Privacy -or $askLocal
    if (-not ($pe.Count -or $sp.Count -or $hasOobe)) { return $null }

    $x = New-Object System.Collections.Generic.List[string]
    $x.Add('<?xml version="1.0" encoding="utf-8"?>')
    $x.Add('<unattend xmlns="urn:schemas-microsoft-com:unattend">')
    if ($pe.Count) {
        $x.Add('  <settings pass="windowsPE">')
        $x.Add("    <component name=`"Microsoft-Windows-Setup`"$attr>")
        $x.Add('      <RunSynchronous>')
        $n = 1
        foreach ($c in $pe) { $x.Add("        <RunSynchronousCommand wcm:action=`"add`"><Order>$n</Order><Path>$c</Path></RunSynchronousCommand>"); $n++ }
        $x.Add('      </RunSynchronous>')
        # Windows 10 Setup stops with "cannot read the <ProductKey> setting" when the windowsPE pass has no UserData;
        # an empty key keeps the normal behaviour (the edition / key pages appear as usual) and Windows 11 accepts it too.
        $x.Add('      <UserData><ProductKey><Key /></ProductKey></UserData>')
        $x.Add('    </component>')
        $x.Add('  </settings>')
    }
    if ($sp.Count) {
        $x.Add('  <settings pass="specialize">')
        $x.Add("    <component name=`"Microsoft-Windows-Deployment`"$attr>")
        $x.Add('      <RunSynchronous>')
        $n = 1
        foreach ($c in $sp) { $x.Add("        <RunSynchronousCommand wcm:action=`"add`"><Order>$n</Order><Path>$c</Path></RunSynchronousCommand>"); $n++ }
        $x.Add('      </RunSynchronous>')
        $x.Add('    </component>')
        $x.Add('  </settings>')
    }
    if ($hasOobe) {
        $reg = $null
        if ($Opt.Regional) { $reg = Get-HostRegional }
        $x.Add('  <settings pass="oobeSystem">')
        if ($reg) {
            $x.Add("    <component name=`"Microsoft-Windows-International-Core`"$attr>")
            $x.Add('      <InputLocale>' + (& $esc $reg.Input) + '</InputLocale>')
            $x.Add('      <SystemLocale>' + (& $esc $reg.System) + '</SystemLocale>')
            $x.Add('      <UserLocale>' + (& $esc $reg.User) + '</UserLocale>')
            $x.Add('    </component>')
        }
        if ($Opt.Local -or $Opt.Privacy -or $askLocal -or ($reg -and $reg.TZ)) {
            $x.Add("    <component name=`"Microsoft-Windows-Shell-Setup`"$attr>")
            if ($Opt.Local) {
                $u = & $esc $Opt.LocalName
                $x.Add('      <FirstLogonCommands>')
                $x.Add("        <SynchronousCommand wcm:action=`"add`"><Order>1</Order><CommandLine>net user &quot;$u&quot; /logonpasswordchg:yes</CommandLine></SynchronousCommand>")
                $x.Add('        <SynchronousCommand wcm:action="add"><Order>2</Order><CommandLine>net accounts /maxpwage:unlimited</CommandLine></SynchronousCommand>')
                $x.Add('      </FirstLogonCommands>')
            }
            if ($Opt.Local -or $Opt.Privacy -or $askLocal) {
                $x.Add('      <OOBE>')
                if ($Opt.Local) { $x.Add('        <HideLocalAccountScreen>true</HideLocalAccountScreen>') }
                if ($Opt.Local -or $askLocal) { $x.Add('        <HideOnlineAccountScreens>true</HideOnlineAccountScreens>') }
                if ($Opt.Privacy) { $x.Add('        <ProtectYourPC>3</ProtectYourPC>') }
                $x.Add('      </OOBE>')
            }
            if ($reg -and $reg.TZ) { $x.Add('      <TimeZone>' + (& $esc $reg.TZ) + '</TimeZone>') }
            if ($Opt.Local) {
                $x.Add('      <UserAccounts>')
                $x.Add('        <LocalAccounts>')
                $x.Add('          <LocalAccount wcm:action="add">')
                $x.Add("            <Name>$u</Name>")
                $x.Add("            <DisplayName>$u</DisplayName>")
                $x.Add('            <Group>Administrators</Group>')
                $x.Add('            <Password><Value></Value><PlainText>true</PlainText></Password>')
                $x.Add('          </LocalAccount>')
                $x.Add('        </LocalAccounts>')
                $x.Add('      </UserAccounts>')
            }
            $x.Add('    </component>')
        }
        $x.Add('  </settings>')
    }
    $x.Add('</unattend>')
    return (Expand-UnattendArch $x $archs)
}

# every <component> block (written with {WBS_ARCH}) once for each architecture
function Expand-UnattendArch($Lines, $Archs) {
    $out = New-Object System.Collections.Generic.List[string]
    $blk = $null
    foreach ($l in $Lines) {
        if ($l.StartsWith('    <component ')) { $blk = New-Object System.Collections.Generic.List[string] }
        if ($null -eq $blk) { $out.Add($l); continue }
        $blk.Add($l)
        if ($l -eq '    </component>') {
            foreach ($a in $Archs) { foreach ($b in $blk) { $out.Add($b.Replace('{WBS_ARCH}', $a)) } }
            $blk = $null
        }
    }
    return ($out -join "`r`n")
}

#region AutoUnattend.xml builder
# display languages of Windows (language packs); the same list serves the keyboard and the region format
$UbLangs = 'ar-SA', 'bg-BG', 'cs-CZ', 'da-DK', 'de-DE', 'el-GR', 'en-GB', 'en-US', 'es-ES', 'es-MX', 'et-EE', 'fi-FI', 'fr-CA',
           'fr-FR', 'he-IL', 'hr-HR', 'hu-HU', 'it-IT', 'ja-JP', 'ko-KR', 'lt-LT', 'lv-LV', 'nb-NO', 'nl-NL', 'pl-PL', 'pt-BR',
           'pt-PT', 'ro-RO', 'ru-RU', 'sk-SK', 'sl-SI', 'sr-Latn-RS', 'sv-SE', 'th-TH', 'tr-TR', 'uk-UA', 'zh-CN', 'zh-TW'

# keyboard of a language as unattend wants it (language id:layout id), e.g. tr-TR -> 041f:0000041f
function Get-UbInput([string]$Tag) {
    try { $k = [Globalization.CultureInfo]::GetCultureInfo($Tag).KeyboardLayoutId } catch { return $null }
    return ('{0:x4}:{1:x8}' -f ($k -band 0xFFFF), $k)
}

# $O: Name, Key, Ui, Kbd, Fmt, Tz (empty: asked in Setup), Users (Name, Pwd, Admin), Disk (0 ask, 1 erase GPT, 2 erase MBR),
# Req, MSA, Privacy, BitLocker, Cmds (first sign-in). Components are written for x64, ARM64 and x86: Setup takes its own.
# Computer name of the builder -> @{ Prefix; Digits } ($null = not valid). At most 15 characters, letters, digits
# and hyphen, not digits only. "*" alone: Windows makes a random name. "ARD-*": ARD- + 5 random digits,
# "ARD-***": ARD- + 3 random digits (made during setup, so every PC gets its own name).
function Split-UbName([string]$Name) {
    if ($Name -eq '*') { return @{ Prefix = '*'; Digits = 0 } }
    if ($Name -notmatch '^([A-Za-z0-9-]+)(\**)$') { return $null }
    $p = $Matches[1]; $d = $Matches[2].Length
    if ($d -eq 1) { $d = 5 }
    if ($p.Length + $d -gt 15 -or ($p -match '^[0-9]+$')) { return $null }
    return @{ Prefix = $p; Digits = $d }
}

# "Remove built-in apps", what can be chosen in its window (Key: kept in the settings; Name: a brand name, or Text: a
# text key; all are on by default).
# Pins: the apps pinned to Start in Windows 11 (an entry of the ConfigureStartPins policy); every other pin, also the
# promoted shortcuts (WhatsApp, LinkedIn, Adobe Express, ...), is left out
$UbPins = @(
    @{ Key = 'Edge';     Name = 'Microsoft Edge';  Pin = '{"desktopAppId":"MSEdge"}' }
    @{ Key = 'Explorer'; Text = 'pnExplorer';      Pin = '{"desktopAppLink":"%APPDATA%\\Microsoft\\Windows\\Start Menu\\Programs\\File Explorer.lnk"}' }
    @{ Key = 'Settings'; Text = 'pnSettings';      Pin = '{"packagedAppId":"windows.immersivecontrolpanel_cw5n1h2txyewy!microsoft.windows.immersivecontrolpanel"}' }
    @{ Key = 'Store';    Name = 'Microsoft Store'; Pin = '{"packagedAppId":"Microsoft.WindowsStore_8wekyb3d8bbwe!App"}' }
    @{ Key = 'Photos';   Text = 'pnPhotos';        Pin = '{"packagedAppId":"Microsoft.Windows.Photos_8wekyb3d8bbwe!App"}' }
    @{ Key = 'Calc';     Text = 'pnCalc';          Pin = '{"packagedAppId":"Microsoft.WindowsCalculator_8wekyb3d8bbwe!App"}' }
    @{ Key = 'Paint';    Name = 'Paint';           Pin = '{"packagedAppId":"Microsoft.Paint_8wekyb3d8bbwe!App"}' }
    @{ Key = 'Notepad';  Text = 'pnNotepad';       Pin = '{"packagedAppId":"Microsoft.WindowsNotepad_8wekyb3d8bbwe!App"}' }
    @{ Key = 'Snip';     Text = 'pnSnip';          Pin = '{"packagedAppId":"Microsoft.ScreenSketch_8wekyb3d8bbwe!App"}' }
    @{ Key = 'Terminal'; Name = 'Terminal';        Pin = '{"packagedAppId":"Microsoft.WindowsTerminal_8wekyb3d8bbwe!App"}' }
)
# Apps: the apps taken off for every new account (Match: against the names of the provisioned packages)
$UbApps = @(
    @{ Key = 'Solitaire'; Name = 'Microsoft Solitaire Collection'; Match = 'SolitaireCollection' }
    @{ Key = 'Xbox';      Name = 'Xbox';                  Match = 'GamingApp' }
    @{ Key = 'Outlook';   Name = 'Outlook';               Match = 'OutlookForWindows' }
    @{ Key = 'Teams';     Name = 'Microsoft Teams';       Match = 'MicrosoftTeams|MSTeams' }
    @{ Key = 'Copilot';   Name = 'Copilot';               Match = 'Copilot' }
    @{ Key = 'M365';      Name = 'Microsoft 365 Copilot'; Match = 'MicrosoftOfficeHub' }
    @{ Key = 'Clipchamp'; Name = 'Clipchamp';             Match = 'Clipchamp' }
    @{ Key = 'Todo';      Name = 'Microsoft To Do';       Match = 'Todos' }
    @{ Key = 'Family';    Name = 'Microsoft Family';      Match = 'MicrosoftFamily' }
    @{ Key = 'Automate';  Name = 'Power Automate';        Match = 'PowerAutomateDesktop' }
    @{ Key = 'News';      Text = 'rmNews';                Match = 'BingNews' }
    @{ Key = 'Weather';   Text = 'rmWeather';             Match = 'BingWeather' }
    @{ Key = 'Bing';      Text = 'rmBing';                Match = 'BingSearch|BingFinance|BingSports' }
    @{ Key = 'Tips';      Text = 'rmTips';                Match = 'Getstarted' }
    @{ Key = 'Help';      Text = 'rmHelp';                Match = 'GetHelp' }
    @{ Key = 'Maps';      Text = 'rmMaps';                Match = 'WindowsMaps' }
    @{ Key = 'Feedback';  Text = 'rmFeedback';            Match = 'WindowsFeedbackHub' }
    @{ Key = 'Media';     Text = 'rmMedia';               Match = 'ZuneMusic|ZuneVideo' }
    @{ Key = 'Old';       Text = 'rmOld';                 Match = 'People|SkypeApp|Microsoft3DViewer|MixedReality|Wallet|Office.OneNote|Messaging|Print3D|549981C3F5F10' }
)

# a text as a file under %SystemRoot%\Temp ($Name.ps1) during setup: written in base64 pieces (no quoting trouble, each
# command under the 259 characters of a RunSynchronous path), then decoded
function Get-UbFileCmds([string]$Name, [string]$Text) {
    $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Text))
    $f = "`$env:SystemRoot+'\Temp\$Name"
    $r = @()
    for ($i = 0; $i -lt $b64.Length; $i += 150) {
        $r += "powershell -NoProfile -Command `"[IO.File]::AppendAllText($f.b64','" + $b64.Substring($i, [math]::Min(150, $b64.Length - $i)) + "')`""
    }
    $r += "powershell -NoProfile -Command `"`$f=$f';[IO.File]::WriteAllBytes(`$f+'.ps1',[Convert]::FromBase64String([IO.File]::ReadAllText(`$f+'.b64')));ri(`$f+'.b64')`""
    return $r
}

function New-CustomUnattend($O) {
    $attr = ' processorArchitecture="{WBS_ARCH}" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"'
    $esc = { param($t) [Security.SecurityElement]::Escape([string]$t) }
    $users = @($O.Users | Where-Object { $_ -and $_.Name })
    $cmds = @(([string]$O.Cmds) -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($cmds | Where-Object { $_ -match '^winget\s' }) {
        # winget is not there yet at the first sign-in: App Installer is registered for a new account only later.
        # Register it now and wait for it (at most 10 minutes); accept the agreements on the command line (it would
        # ask otherwise) and write what winget says to %TEMP%\wbs-winget.log
        $cmds = @('powershell -NoProfile -Command "for($i=0;$i -lt 120 -and -not (gcm winget -EA 0);$i++){try{Add-AppxPackage -RegisterByFamilyName -MainPackage Microsoft.DesktopAppInstaller_8wekyb3d8bbwe -EA 0}catch{};sleep 5}"') + @($cmds | ForEach-Object {
            $c = $_
            if ($c -match '^winget\s+install\s' -and $c -notmatch '--accept-package-agreements') { $c += ' --accept-package-agreements --accept-source-agreements' }
            if ($c -match '^winget\s') { $c = "cmd /c $c >> `"%TEMP%\wbs-winget.log`" 2>&1" }
            $c
        })
    }
    $kbd = $null; if ($O.Kbd) { $kbd = Get-UbInput $O.Kbd }
    $x = New-Object System.Collections.Generic.List[string]
    $x.Add('<?xml version="1.0" encoding="utf-8"?>')
    $x.Add('<!-- WinBoot Studio - AutoUnattend.xml builder -->')
    $x.Add('<unattend xmlns="urn:schemas-microsoft-com:unattend">')
    # --- windowsPE: language of Setup, requirement bypass, disk, product key
    $x.Add('  <settings pass="windowsPE">')
    if ($O.Ui) {
        $x.Add("    <component name=`"Microsoft-Windows-International-Core-WinPE`"$attr>")
        $x.Add('      <SetupUILanguage><UILanguage>' + (& $esc $O.Ui) + '</UILanguage></SetupUILanguage>')
        $in = $kbd; if (-not $in) { $in = Get-UbInput $O.Ui }
        $loc = $O.Fmt; if (-not $loc) { $loc = $O.Ui }
        $x.Add('      <InputLocale>' + (& $esc $in) + '</InputLocale>')
        $x.Add('      <SystemLocale>' + (& $esc $loc) + '</SystemLocale>')
        $x.Add('      <UILanguage>' + (& $esc $O.Ui) + '</UILanguage>')
        $x.Add('      <UserLocale>' + (& $esc $loc) + '</UserLocale>')
        $x.Add('    </component>')
    }
    $x.Add("    <component name=`"Microsoft-Windows-Setup`"$attr>")
    if ($O.Req) {
        $x.Add('      <RunSynchronous>')
        $n = 1
        foreach ($v in 'BypassTPMCheck', 'BypassSecureBootCheck', 'BypassRAMCheck', 'BypassStorageCheck', 'BypassCPUCheck') {
            $x.Add("        <RunSynchronousCommand wcm:action=`"add`"><Order>$n</Order><Path>reg add HKLM\SYSTEM\Setup\LabConfig /v $v /t REG_DWORD /d 1 /f</Path></RunSynchronousCommand>"); $n++
        }
        $x.Add('      </RunSynchronous>')
    }
    if ($O.Disk -eq 1 -or $O.Disk -eq 2) {
        # disk 0 is erased: GPT = EFI + MSR + Windows (UEFI), MBR = active system partition + Windows (BIOS)
        $x.Add('      <DiskConfiguration>')
        $x.Add('        <Disk wcm:action="add">')
        $x.Add('          <DiskID>0</DiskID>')
        $x.Add('          <WillWipeDisk>true</WillWipeDisk>')
        $x.Add('          <CreatePartitions>')
        if ($O.Disk -eq 1) {
            $x.Add('            <CreatePartition wcm:action="add"><Order>1</Order><Type>EFI</Type><Size>300</Size></CreatePartition>')
            $x.Add('            <CreatePartition wcm:action="add"><Order>2</Order><Type>MSR</Type><Size>16</Size></CreatePartition>')
            $x.Add('            <CreatePartition wcm:action="add"><Order>3</Order><Type>Primary</Type><Extend>true</Extend></CreatePartition>')
        } else {
            $x.Add('            <CreatePartition wcm:action="add"><Order>1</Order><Type>Primary</Type><Size>500</Size></CreatePartition>')
            $x.Add('            <CreatePartition wcm:action="add"><Order>2</Order><Type>Primary</Type><Extend>true</Extend></CreatePartition>')
        }
        $x.Add('          </CreatePartitions>')
        $x.Add('          <ModifyPartitions>')
        if ($O.Disk -eq 1) {
            $x.Add('            <ModifyPartition wcm:action="add"><Order>1</Order><PartitionID>1</PartitionID><Format>FAT32</Format><Label>System</Label></ModifyPartition>')
            $x.Add('            <ModifyPartition wcm:action="add"><Order>2</Order><PartitionID>2</PartitionID></ModifyPartition>')
            $x.Add('            <ModifyPartition wcm:action="add"><Order>3</Order><PartitionID>3</PartitionID><Format>NTFS</Format><Label>Windows</Label><Letter>C</Letter></ModifyPartition>')
        } else {
            $x.Add('            <ModifyPartition wcm:action="add"><Order>1</Order><PartitionID>1</PartitionID><Format>NTFS</Format><Label>System</Label><Active>true</Active></ModifyPartition>')
            $x.Add('            <ModifyPartition wcm:action="add"><Order>2</Order><PartitionID>2</PartitionID><Format>NTFS</Format><Label>Windows</Label><Letter>C</Letter></ModifyPartition>')
        }
        $x.Add('          </ModifyPartitions>')
        $x.Add('        </Disk>')
        $x.Add('        <WillShowUI>OnError</WillShowUI>')
        $x.Add('      </DiskConfiguration>')
        $part = 3; if ($O.Disk -eq 2) { $part = 2 }
        $x.Add("      <ImageInstall><OSImage><InstallTo><DiskID>0</DiskID><PartitionID>$part</PartitionID></InstallTo><WillShowUI>OnError</WillShowUI></OSImage></ImageInstall>")
    }
    # an empty key keeps the edition page of Setup (and Windows 10 Setup needs a UserData element)
    $key = '<Key />'; if ($O.Key) { $key = '<Key>' + (& $esc $O.Key.ToUpperInvariant()) + '</Key><WillShowUI>OnError</WillShowUI>' }
    $x.Add("      <UserData><ProductKey>$key</ProductKey><AcceptEula>true</AcceptEula></UserData>")
    $x.Add('    </component>')
    $x.Add('  </settings>')
    # --- specialize: computer name, no Microsoft account needed, no automatic BitLocker
    $sp = @()
    if ($O.MSA)       { $sp += 'reg add HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE /v BypassNRO /t REG_DWORD /d 1 /f' }
    if ($O.BitLocker) { $sp += 'reg add HKLM\SYSTEM\CurrentControlSet\Control\BitLocker /v PreventDeviceEncryption /t REG_DWORD /d 1 /f' }
    $nm = $null; if ($O.Name) { $nm = Split-UbName $O.Name }
    $fixed = $null
    if ($nm -and $nm.Digits) {
        # prefix + random digits, made during setup. Windows Setup writes its own random name (DESKTOP-...) later in
        # specialize, so a hidden PowerShell writes ours to the registry values of the computer name every 50 ms until
        # the restart at the end of specialize ends it. The script goes to a file in base64 pieces (no quoting trouble,
        # each command under 259 characters); a fixed placeholder name keeps Setup from making a random one.
        $fixed = 'TEMPNAME'
        $ns = "`$n='$($nm.Prefix)'+-join(1..$($nm.Digits)|%{Get-Random 10});`$k='HKLM:\SYSTEM\CurrentControlSet\';`$t=`$k+'Services\Tcpip\Parameters';" +
              "while(1){try{sp(`$k+'Control\ComputerName\ComputerName') ComputerName `$n;sp `$t Hostname `$n;sp `$t 'NV Hostname' `$n}catch{};sleep -m 50}"
        $sp += @(Get-UbFileCmds 'wbsname' $ns)
        $sp += "powershell -NoProfile -Command `"start powershell ('-NoProfile -EP Bypass -File '+`$env:SystemRoot+'\Temp\wbsname.ps1') -WindowStyle Hidden`""
    } elseif ($nm) { $fixed = $nm.Prefix }
    # dark theme, file name extensions and no suggested apps: in the hive of the default user (every new account
    # starts from it)
    $hk = 'HKU\WbsDef\Software\Microsoft\Windows\CurrentVersion'
    $def = @()
    if ($O.Dark) {
        $def += "reg add $hk\Themes\Personalize /v AppsUseLightTheme /t REG_DWORD /d 0 /f"
        $def += "reg add $hk\Themes\Personalize /v SystemUsesLightTheme /t REG_DWORD /d 0 /f"
        # Windows applies its default (light) theme at the first sign-in and overwrites the values above, so they
        # are written once more at the first sign-in of every account, then Explorer restarts to show the dark theme
        $def += "reg add $hk\Explorer\Serialize /v StartupDelayInMSec /t REG_DWORD /d 0 /f"
        $def += "reg add $hk\RunOnce /v WbsDark /d `"powershell -W Hidden -C cd HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize;sp . AppsUseLightTheme 0;sp . SystemUsesLightTheme 0;spps -n explorer -f`" /f"
    }
    if ($O.Ext) { $def += "reg add $hk\Explorer\Advanced /v HideFileExt /t REG_DWORD /d 0 /f" }
    # desktop icons (0 = shown): This PC, the user's files, Network, Control Panel
    $ico = [ordered]@{ IcoPc = '{20D04FE0-3AEA-1069-A2D8-08002B30309D}'; IcoUser = '{59031a47-3f72-44a7-89c5-5595fe6b30ee}'
                       IcoNet = '{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}'; IcoCp = '{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}' }
    foreach ($k in $ico.Keys) { if ($O[$k]) { $def += "reg add $hk\Explorer\HideDesktopIcons\NewStartPanel /v $($ico[$k]) /t REG_DWORD /d 0 /f" } }
    $def += @(Get-UbQuietRegs $hk ([bool]$O.MSA) ([bool]$O.Apps) ([bool]$O.Ads))
    if ($def.Count) {
        $sp += 'cmd /c reg load HKU\WbsDef "%SystemDrive%\Users\Default\NTUSER.DAT"'
        $sp += $def
        $sp += 'reg unload HKU\WbsDef'
    }
    if ($O.Apps) {
        # the choice of the window ("Pins" / "Remove": the keys of $UbPins / $UbApps); not chosen yet: all of them
        $pk = @($UbPins | ForEach-Object { $_.Key }); if ($null -ne $O.Pins) { $pk = @($O.Pins) }
        $rk = @($UbApps | ForEach-Object { $_.Key }); if ($null -ne $O.Remove) { $rk = @($O.Remove) }
        $sp += 'reg add HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent /v DisableWindowsConsumerFeatures /t REG_DWORD /d 1 /f'
        # Windows 11 Start: only the chosen pins. The promoted pins (WhatsApp, LinkedIn, Adobe Express, ...) are only
        # shortcuts that install the app from the Store on the first click; they are not in the list, so they do not
        # come. Newer builds read the policy only with the provider that set it, as when it comes from MDM.
        $json = '{"pinnedList":[' + (@($UbPins | Where-Object { $pk -contains $_.Key } | ForEach-Object { $_.Pin }) -join ',') + ']}'
        $ps1 = "`$j='$json';`$p='HKLM:\SOFTWARE\Microsoft\PolicyManager\';`$v='B5292708-1619-419B-9923-E5D9F3925E71';" +
               "foreach(`$k in (`$p+'current\device\Start'),(`$p+'providers\'+`$v+'\default\Device\Start')){if(!(Test-Path `$k)){ni `$k -Force|Out-Null};" +
               "sp `$k ConfigureStartPins `$j;sp `$k ConfigureStartPins_ProviderSet 1 -Type DWord};" +
               "sp (`$p+'current\device\Start') ConfigureStartPins_WinningProvider `$v;ri(`$env:SystemRoot+'\Temp\wbspins.ps1')"
        $sp += @(Get-UbFileCmds 'wbspins' $ps1)
        $sp += 'cmd /c powershell -NoProfile -ExecutionPolicy Bypass -File %SystemRoot%\Temp\wbspins.ps1'
        # the chosen apps, for every new account; several commands, as one path may have at most 259 characters
        $pre ="powershell -NoProfile -Command `"Get-AppxProvisionedPackage -Online|?{`$_.DisplayName -match '"
        $post = "'}|Remove-AppxProvisionedPackage -Online`""
        $chunk = @()
        foreach ($a in @($UbApps | Where-Object { $rk -contains $_.Key } | ForEach-Object { $_.Match -split '\|' })) {
            if ($chunk.Count -and ($pre + (($chunk + $a) -join '|') + $post).Length -gt 259) { $sp += $pre + ($chunk -join '|') + $post; $chunk = @() }
            $chunk += $a
        }
        if ($chunk.Count) { $sp += $pre + ($chunk -join '|') + $post }
    }
    # a Wi-Fi network (WPA2, or open without a password): its profile for netsh, written in base64 pieces (no quoting
    # trouble, each command under 259 characters), then added for all users, so Setup is online without asking
    if ($O.WifiName) {
        $ws = & $esc $O.WifiName
        $sec = '<authEncryption><authentication>open</authentication><encryption>none</encryption><useOneX>false</useOneX></authEncryption>'
        if ($O.WifiPwd) {
            $sec = '<authEncryption><authentication>WPA2PSK</authentication><encryption>AES</encryption><useOneX>false</useOneX></authEncryption>' +
                   '<sharedKey><keyType>passPhrase</keyType><protected>false</protected><keyMaterial>' + (& $esc $O.WifiPwd) + '</keyMaterial></sharedKey>'
        }
        $wx = "<?xml version=`"1.0`"?><WLANProfile xmlns=`"http://www.microsoft.com/networking/WLAN/profile/v1`"><name>$ws</name>" +
              "<SSIDConfig><SSID><name>$ws</name></SSID></SSIDConfig><connectionType>ESS</connectionType><connectionMode>auto</connectionMode>" +
              "<MSM><security>$sec</security></MSM></WLANProfile>"
        $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($wx))
        $wf = "`$env:SystemRoot+'\Temp\wbswifi"
        for ($i = 0; $i -lt $b64.Length; $i += 150) {
            $sp += "powershell -NoProfile -Command `"[IO.File]::AppendAllText($wf.b64','" + $b64.Substring($i, [math]::Min(150, $b64.Length - $i)) + "')`""
        }
        $sp += "powershell -NoProfile -Command `"`$f=$wf';`$x=`$f+'.xml';[IO.File]::WriteAllBytes(`$x,[Convert]::FromBase64String([IO.File]::ReadAllText(`$f+'.b64')));netsh wlan add profile filename=`$x user=all;ri(`$f+'.*')`""
    }
    if ($fixed -or $sp.Count) {
        $x.Add('  <settings pass="specialize">')
        if ($fixed) {
            $x.Add("    <component name=`"Microsoft-Windows-Shell-Setup`"$attr>")
            $x.Add('      <ComputerName>' + (& $esc $fixed) + '</ComputerName>')
            $x.Add('    </component>')
        }
        if ($sp.Count) {
            $x.Add("    <component name=`"Microsoft-Windows-Deployment`"$attr>")
            $x.Add('      <RunSynchronous>')
            $n = 1
            foreach ($c in $sp) { $x.Add("        <RunSynchronousCommand wcm:action=`"add`"><Order>$n</Order><Path>" + (& $esc $c) + '</Path></RunSynchronousCommand>'); $n++ }
            $x.Add('      </RunSynchronous>')
            $x.Add('    </component>')
        }
        $x.Add('  </settings>')
    }
    # --- oobeSystem: language and region of Windows, accounts, privacy, commands at the first sign-in
    $x.Add('  <settings pass="oobeSystem">')
    if ($O.Ui -or $kbd -or $O.Fmt) {
        $x.Add("    <component name=`"Microsoft-Windows-International-Core`"$attr>")
        if ($kbd) { $x.Add('      <InputLocale>' + (& $esc $kbd) + '</InputLocale>') }
        if ($O.Fmt) { $x.Add('      <SystemLocale>' + (& $esc $O.Fmt) + '</SystemLocale>') }
        if ($O.Ui) { $x.Add('      <UILanguage>' + (& $esc $O.Ui) + '</UILanguage>') }
        if ($O.Fmt) { $x.Add('      <UserLocale>' + (& $esc $O.Fmt) + '</UserLocale>') }
        $x.Add('    </component>')
    }
    $x.Add("    <component name=`"Microsoft-Windows-Shell-Setup`"$attr>")
    if ($cmds.Count) {
        $x.Add('      <FirstLogonCommands>')
        $n = 1
        foreach ($c in $cmds) { $x.Add("        <SynchronousCommand wcm:action=`"add`"><Order>$n</Order><CommandLine>" + (& $esc $c) + '</CommandLine></SynchronousCommand>'); $n++ }
        $x.Add('      </FirstLogonCommands>')
    }
    $x.Add('      <OOBE>')
    $x.Add('        <HideEULAPage>true</HideEULAPage>')
    if ($O.MSA -or $users.Count) { $x.Add('        <HideOnlineAccountScreens>true</HideOnlineAccountScreens>') }
    if ($users.Count) { $x.Add('        <HideLocalAccountScreen>true</HideLocalAccountScreen>') }
    if ($O.Privacy) { $x.Add('        <ProtectYourPC>3</ProtectYourPC>') }
    $x.Add('      </OOBE>')
    if ($O.Tz) { $x.Add('      <TimeZone>' + (& $esc $O.Tz) + '</TimeZone>') }
    if ($users.Count) {
        $x.Add('      <UserAccounts>')
        $x.Add('        <LocalAccounts>')
        foreach ($u in $users) {
            $nm = & $esc $u.Name
            $grp = 'Users'; if ($u.Admin) { $grp = 'Administrators' }
            # the password as Windows Setup encodes it (Base64 of the UTF-16 text + "Password"), not as plain text
            $pw = '<Value></Value><PlainText>true</PlainText>'
            if ($u.Pwd) { $pw = '<Value>' + [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes([string]$u.Pwd + 'Password')) + '</Value><PlainText>false</PlainText>' }
            $x.Add('          <LocalAccount wcm:action="add">')
            $x.Add("            <Name>$nm</Name><DisplayName>$nm</DisplayName><Group>$grp</Group>")
            $x.Add("            <Password>$pw</Password>")
            $x.Add('          </LocalAccount>')
        }
        $x.Add('        </LocalAccounts>')
        $x.Add('      </UserAccounts>')
    }
    $x.Add('    </component>')
    $x.Add('  </settings>')
    $x.Add('</unattend>')
    return (Expand-UnattendArch $x @('amd64', 'arm64', 'x86'))
}

# returns the path of the saved file, or $null
# the window of "Remove built-in apps": which apps are pinned to Start and which ones are taken off.
# $Pins / $Remove: the keys chosen so far ($null: all). Returns @{ Pins; Remove } or $null (cancelled).
function Show-UbAppsDialog($Owner, $Pins, $Remove) {
    $d = New-Dialog (T 'apTitle') (T 'apSub') 780 548
    $ctx = @{ d = $d; r = $null; pins = [ordered]@{}; rm = [ordered]@{} }
    $c = New-Caption $d 24 82 220; $c.Text = T 'apPins'
    $c = New-Caption $d 268 82 488; $c.Text = T 'apRemove'
    $i = 0
    foreach ($a in $UbPins) {
        $t = New-Ctl 'Toggle' $d 24 (106 + $i * 32) 220 26
        if ($a.Text) { $t.Text = T $a.Text } else { $t.Text = $a.Name }
        $t.Checked = ($null -eq $Pins) -or (@($Pins) -contains $a.Key); $ctx.pins[$a.Key] = $t; $i++
    }
    $i = 0
    foreach ($a in $UbApps) {
        $x = 268; $y = 106 + $i * 32; if ($i -ge 10) { $x = 516; $y = 106 + ($i - 10) * 32 }
        $t = New-Ctl 'Toggle' $d $x $y 240 26
        if ($a.Text) { $t.Text = T $a.Text } else { $t.Text = $a.Name }
        $t.Checked = ($null -eq $Remove) -or (@($Remove) -contains $a.Key); $ctx.rm[$a.Key] = $t; $i++
    }
    $n = New-Text $d 24 438 732 38 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim); $n.Text = T 'apNote'
    $ok = New-Ctl 'FlatButton' $d 636 490 120 38; $ok.Text = T 'btnOK'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d 508 490 120 38; $cn.Text = T 'btnCancelDlg'
    $ok.Add_Click({
        $ctx.r = @{ Pins = @($ctx.pins.Keys | Where-Object { $ctx.pins[$_].Checked }); Remove = @($ctx.rm.Keys | Where-Object { $ctx.rm[$_].Checked }) }
        $ctx.d.Close()
    }.GetNewClosure())
    $cn.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($s, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    [void]$d.ShowDialog($Owner)
    $d.Dispose()
    return $ctx.r
}

function Show-UnattendBuilder($Owner) {
    $o = $App.UB
    if (-not $o) {
        $reg = Get-HostRegional; $cul = (Get-Culture).Name
        $o = @{ Name = ''; Key = ''; Ui = ''; Kbd = $cul; Fmt = $cul; Tz = [string]$reg.TZ; Disk = 0; Cmds = ''
                Req = $true; MSA = $true; Privacy = $true; BitLocker = $false; Dark = $false; Ext = $false; Apps = $false; Ads = $true
                IcoPc = $false; IcoUser = $false; IcoNet = $false; IcoCp = $false
                WifiName = ''; WifiPwd = ''
                Users = @(@{ Name = $env:USERNAME; Pwd = ''; Admin = $true }, @{ Name = ''; Pwd = ''; Admin = $false }, @{ Name = ''; Pwd = ''; Admin = $false }) }
    }
    # the lists: the first item always leaves the choice to Setup
    $tags = New-Object System.Collections.Generic.List[string]
    foreach ($t in $UbLangs) { $tags.Add($t) }
    $hc = (Get-Culture).Name; if ($hc -and -not $tags.Contains($hc)) { $tags.Add($hc) }
    $langTxt = @((T 'ubAsk')) + @(foreach ($t in $tags) { try { '{0}  ({1})' -f [Globalization.CultureInfo]::GetCultureInfo($t).NativeName, $t } catch { $t } })
    $tzs = @([TimeZoneInfo]::GetSystemTimeZones())
    $tzTxt = @((T 'ubAsk')) + @($tzs | ForEach-Object { $_.DisplayName })

    $d = New-Dialog (T 'ubTitle') (T 'ubSub') 780 854
    $card = New-Ctl 'Card' $d 20 80 740 700
    $ctx = @{ d = $d; path = $null; tags = $tags; tzs = $tzs; u = @(); tzIds = @($tzs | ForEach-Object { $_.Id }) }
    $ctx.pick = { param($list, $v) $i = 0; if ($v) { $k = [array]::IndexOf([string[]]@($list), [string]$v); if ($k -ge 0) { $i = $k + 1 } }; $i }
    $c = New-Caption $card 18 14 230; $c.Text = T 'ubName'
    $c = New-Caption $card 264 14 230; $c.Text = T 'ubKey'
    $c = New-Caption $card 510 14 212; $c.Text = T 'ubTz'
    $ctx.name = New-Ctl 'Field' $card 18 32 230 34; $ctx.name.MaxLength = 15
    $ctx.key = New-Ctl 'Field' $card 264 32 230 34; $ctx.key.MaxLength = 29
    $ctx.tz = New-Ctl 'DropField' $card 510 32 212 34; $ctx.tz.SetItems([string[]]$tzTxt, 0)
    $c = New-Caption $card 18 76 230; $c.Text = T 'ubUi'
    $c = New-Caption $card 264 76 230; $c.Text = T 'ubKbd'
    $c = New-Caption $card 510 76 212; $c.Text = T 'ubFmt'
    $ctx.ui = New-Ctl 'DropField' $card 18 94 230 34; $ctx.ui.SetItems([string[]]$langTxt, 0)
    $ctx.kbd = New-Ctl 'DropField' $card 264 94 230 34; $ctx.kbd.SetItems([string[]]$langTxt, 0)
    $ctx.fmt = New-Ctl 'DropField' $card 510 94 212 34; $ctx.fmt.SetItems([string[]]$langTxt, 0)
    $c = New-Caption $card 18 138 704; $c.Text = T 'ubUsers'
    for ($i = 0; $i -lt 3; $i++) {
        $y = 156 + $i * 36
        $u = @{}
        $u.n = New-Ctl 'Field' $card 18 $y 230 34; $u.n.MaxLength = 20
        $u.p = New-Ctl 'Field' $card 264 $y 230 34; $u.p.MaxLength = 127; $u.p.Box.UseSystemPasswordChar = $true
        $u.a = New-Ctl 'Toggle' $card 510 ($y + 4) 212 26; $u.a.Text = T 'ubAdmin'
        $ctx.u += , $u
    }
    $c = New-Caption $card 18 272 704; $c.Text = T 'ubDisk'
    $ctx.disk = New-Ctl 'Segmented' $card 18 290 704 34
    $ctx.disk.SetOptions([string[]]@((T 'ubDiskAsk'), (T 'ubDiskGpt'), (T 'ubDiskMbr')))
    $ctx.warn = New-Text $card 18 328 704 34 ([W10SD.Theme]::Small) ([W10SD.Theme]::Warn); $ctx.warn.Text = T 'ubDiskWarn'
    $ctx.req = New-Ctl 'Toggle' $card 18 366 346 26; $ctx.req.Text = T 'ubReq'
    $ctx.msa = New-Ctl 'Toggle' $card 378 366 344 26; $ctx.msa.Text = T 'ubMsa'
    $ctx.prv = New-Ctl 'Toggle' $card 18 396 346 26; $ctx.prv.Text = T 'ubPrivacy'
    $ctx.bit = New-Ctl 'Toggle' $card 378 396 344 26; $ctx.bit.Text = T 'ubBitLocker'
    $ctx.dark = New-Ctl 'Toggle' $card 18 426 346 26; $ctx.dark.Text = T 'ubDark'
    $ctx.ext = New-Ctl 'Toggle' $card 378 426 344 26; $ctx.ext.Text = T 'ubExt'
    $ctx.apps = New-Ctl 'Toggle' $card 18 456 252 26; $ctx.apps.Text = T 'ubApps'
    $ctx.appSel = New-Ctl 'FlatButton' $card 278 454 86 30; $ctx.appSel.Text = T 'ubPick'
    $ctx.ads = New-Ctl 'Toggle' $card 378 456 344 26; $ctx.ads.Text = T 'ubAds'
    # desktop icons to show, one switch each
    $c = New-Caption $card 18 490 704; $c.Text = T 'ubIcons'
    $ctx.ico = [ordered]@{}; $ix = 18
    foreach ($k in 'IcoPc', 'IcoUser', 'IcoNet', 'IcoCp') {
        $t = New-Ctl 'Toggle' $card $ix 510 170 26; $t.Text = T "ub$k"; $ctx.ico[$k] = $t; $ix += 176
    }
    $c = New-Caption $card 18 546 346; $c.Text = T 'ubWifiName'
    $c = New-Caption $card 378 546 344; $c.Text = T 'ubWifiPwd'
    $ctx.wn = New-Ctl 'Field' $card 18 564 346 34; $ctx.wn.MaxLength = 32
    $ctx.wp = New-Ctl 'Field' $card 378 564 344 34; $ctx.wp.MaxLength = 63; $ctx.wp.Box.UseSystemPasswordChar = $true
    $c = New-Caption $card 18 608 704; $c.Text = T 'ubCmds'
    $ctx.cmd = New-Ctl 'Field' $card 18 626 704 60; $ctx.cmd.Multiline = $true; $ctx.cmd.Box.Font = [W10SD.Theme]::Mono
    $ld = New-Ctl 'FlatButton' $d 20 796 180 38; $ld.Text = T 'ubLoad'
    $sv = New-Ctl 'FlatButton' $d 208 796 180 38; $sv.Text = T 'ubStore'
    $ok = New-Ctl 'FlatButton' $d 640 796 120 38; $ok.Text = T 'ubSave'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d 512 796 120 38; $cn.Text = T 'btnCancelDlg'
    $ctx.updDisk = { $ctx.warn.Visible = $ctx.disk.SelectedIndex -gt 0 }.GetNewClosure()
    $ctx.disk.add_Changed({ & $ctx.updDisk }.GetNewClosure())

    # settings -> the controls (also those read from a settings file: a missing value is left empty / off)
    $ctx.apply = {
        param($s)
        $g = { param($n) if ($s -is [hashtable]) { $s[$n] } else { $s.$n } }
        $ctx.name.Text = [string](& $g 'Name'); $ctx.key.Text = [string](& $g 'Key')
        $ctx.tz.SelectedIndex = & $ctx.pick $ctx.tzIds (& $g 'Tz')
        $ctx.ui.SelectedIndex = & $ctx.pick $ctx.tags (& $g 'Ui')
        $ctx.kbd.SelectedIndex = & $ctx.pick $ctx.tags (& $g 'Kbd')
        $ctx.fmt.SelectedIndex = & $ctx.pick $ctx.tags (& $g 'Fmt')
        $us = @(& $g 'Users')
        for ($i = 0; $i -lt 3; $i++) {
            $u = $ctx.u[$i]; $src = $null; if ($i -lt $us.Count) { $src = $us[$i] }
            $u.n.Text = ''; $u.p.Text = ''; $u.a.Checked = $false
            if ($src) { $u.n.Text = [string]$src.Name; $u.p.Text = [string]$src.Pwd; $u.a.Checked = [bool]$src.Admin }
        }
        $dk = 0; [void][int]::TryParse([string](& $g 'Disk'), [ref]$dk); if ($dk -lt 0 -or $dk -gt 2) { $dk = 0 }
        $ctx.disk.SelectedIndex = $dk
        $ctx.req.Checked = [bool](& $g 'Req'); $ctx.msa.Checked = [bool](& $g 'MSA')
        $ctx.prv.Checked = [bool](& $g 'Privacy'); $ctx.bit.Checked = [bool](& $g 'BitLocker')
        $ctx.dark.Checked = [bool](& $g 'Dark'); $ctx.ext.Checked = [bool](& $g 'Ext'); $ctx.apps.Checked = [bool](& $g 'Apps'); $ctx.ads.Checked = [bool](& $g 'Ads')
        # the choice of the apps window ($null: not made, all of them)
        # (read directly: through & $g an empty list would come back as $null)
        foreach ($p in @(@('pins', 'Pins'), @('rmv', 'Remove'))) {
            $v = $null
            if ($s -is [hashtable]) { $v = $s[$p[1]] } elseif ($s.PSObject.Properties.Name -contains $p[1]) { $v = $s.($p[1]) }
            if ($null -eq $v) { $ctx[$p[0]] = $null } else { $ctx[$p[0]] = [string[]]@($v | ForEach-Object { [string]$_ }) }
        }
        foreach ($k in @($ctx.ico.Keys)) { $ctx.ico[$k].Checked = [bool](& $g $k) }
        $ctx.wn.Text = [string](& $g 'WifiName'); $ctx.wp.Text = [string](& $g 'WifiPwd')
        $ctx.cmd.Text = [string](& $g 'Cmds')
        & $ctx.updDisk
    }.GetNewClosure()
    # the controls -> settings
    $ctx.collect = {
        $sel = { param($dd, $list) if ($dd.SelectedIndex -gt 0) { [string]@($list)[$dd.SelectedIndex - 1] } else { '' } }
        @{ Name = $ctx.name.Text.Trim(); Key = $ctx.key.Text.Trim(); Ui = (& $sel $ctx.ui $ctx.tags); Kbd = (& $sel $ctx.kbd $ctx.tags)
           Fmt = (& $sel $ctx.fmt $ctx.tags); Tz = (& $sel $ctx.tz $ctx.tzIds); Disk = $ctx.disk.SelectedIndex; Cmds = $ctx.cmd.Text
           Req = $ctx.req.Checked; MSA = $ctx.msa.Checked; Privacy = $ctx.prv.Checked; BitLocker = $ctx.bit.Checked
           Dark = $ctx.dark.Checked; Ext = $ctx.ext.Checked; Apps = $ctx.apps.Checked; Ads = $ctx.ads.Checked; WifiName = $ctx.wn.Text.Trim(); WifiPwd = $ctx.wp.Text
           Pins = $ctx.pins; Remove = $ctx.rmv
           Users = @(foreach ($u in $ctx.u) { @{ Name = $u.n.Text.Trim(); Pwd = $u.p.Text; Admin = $u.a.Checked } })
           IcoPc = $ctx.ico.IcoPc.Checked; IcoUser = $ctx.ico.IcoUser.Checked; IcoNet = $ctx.ico.IcoNet.Checked; IcoCp = $ctx.ico.IcoCp.Checked }
    }.GetNewClosure()
    & $ctx.apply $o

    $ctx.appSel.Add_Click({
        $r = Show-UbAppsDialog $ctx.d $ctx.pins $ctx.rmv
        if ($r) { $ctx.pins = @($r.Pins); $ctx.rmv = @($r.Remove); $ctx.apps.Checked = $true }
    }.GetNewClosure())
    $ctx.err = { param($t) [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), [string]$t, [string[]]@((T 'btnOK')), 0, 2, 0) }.GetNewClosure()
    # settings to a file and back (without the passwords)
    $sv.Add_Click({
        $s = & $ctx.collect
        $s.WifiPwd = ''; foreach ($u in $s.Users) { $u.Pwd = '' }
        $f = New-Object System.Windows.Forms.SaveFileDialog -Property @{ Filter = ((T 'fltUb') + ' (*.json)|*.json'); FileName = 'winboot-unattend.json'
                                                                         InitialDirectory = [Environment]::GetFolderPath('Desktop') }
        if ($f.ShowDialog($ctx.d) -eq 'OK') {
            try { [IO.File]::WriteAllText($f.FileName, ($s | ConvertTo-Json -Depth 4), (New-Object System.Text.UTF8Encoding $false)); Write-Log (T 'logWritten' $f.FileName) }
            catch { & $ctx.err $_.Exception.Message }
        }
        $f.Dispose()
    }.GetNewClosure())
    $ld.Add_Click({
        $f = New-Object System.Windows.Forms.OpenFileDialog -Property @{ Filter = ((T 'fltUb') + ' (*.json)|*.json'); InitialDirectory = [Environment]::GetFolderPath('Desktop') }
        if ($f.ShowDialog($ctx.d) -eq 'OK') {
            try {
                $s = [IO.File]::ReadAllText($f.FileName, [Text.Encoding]::UTF8) | ConvertFrom-Json
                if (-not $s -or -not ($s.PSObject.Properties.Name -contains 'Users')) { throw 'x' }
                & $ctx.apply $s
            } catch { & $ctx.err (T 'errUbLoad') }
        }
        $f.Dispose()
    }.GetNewClosure())

    $ok.Add_Click({
        $err = $ctx.err
        $o2 = & $ctx.collect
        $n = $o2.Name
        if ($n -and -not (Split-UbName $n)) { & $err (T 'errUbName'); return }
        $k = $o2.Key
        if ($k -and $k -notmatch '^[A-Za-z0-9]{5}(-[A-Za-z0-9]{5}){4}$') { & $err (T 'errUbKey'); return }
        $users = @(); $seen = @{}
        foreach ($u in $o2.Users) {
            $un = $u.Name
            if (-not $un) { if ($u.Pwd) { & $err (T 'errUbPwd'); return }; continue }
            if ($un.Length -gt 20 -or $un -match '["/\\\[\]:;|=,+*?<>@]' -or $un -match '^\.+$') { & $err (T 'errUser'); return }
            if ($seen.ContainsKey($un.ToLowerInvariant())) { & $err (T 'errUbDup' $un); return }
            $seen[$un.ToLowerInvariant()] = $true
            $users += $u
        }
        # Wi-Fi: a name of at most 32 bytes; a WPA2 password of 8 to 63 characters, or none for an open network
        if (-not $o2.WifiName -and $o2.WifiPwd) { & $err (T 'errUbWifi'); return }
        if ($o2.WifiName -and ([Text.Encoding]::UTF8.GetByteCount($o2.WifiName) -gt 32 -or ($o2.WifiPwd -and ($o2.WifiPwd.Length -lt 8 -or $o2.WifiPwd.Length -gt 63)))) {
            & $err (T 'errUbWifi'); return
        }
        if ($ctx.disk.SelectedIndex -gt 0) {
            $a = [W10SD.Dialogs]::Msg($ctx.d, (T 'warnTitle'), (T 'ubDiskWarn'), [string[]]@((T 'btnYes'), (T 'btnNo')), 0, 1, 1)
            if ($a -ne 0) { return }
        }
        $f = New-Object System.Windows.Forms.SaveFileDialog -Property @{ Filter = ((T 'fltXml') + ' (*.xml)|*.xml'); FileName = 'autounattend.xml'
                                                                         InitialDirectory = [Environment]::GetFolderPath('Desktop') }
        if ($f.ShowDialog($ctx.d) -ne 'OK') { $f.Dispose(); return }
        $o3 = $o2.Clone(); $o3.Users = $users
        try { [IO.File]::WriteAllText($f.FileName, (New-CustomUnattend $o3), (New-Object System.Text.UTF8Encoding $false)) }
        catch { & $err $_.Exception.Message; $f.Dispose(); return }
        $ctx.path = $f.FileName; $f.Dispose()
        $App.UB = $o2
        Write-Log (T 'logWritten' $ctx.path)
        $ctx.d.Close()
    }.GetNewClosure())
    $cn.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($s, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    [void]$d.ShowDialog($Owner)
    $d.Dispose()
    if ($ctx.path -and $Owner -eq $Form) { [void](Show-Msg (T 'ubSaved' $ctx.path) 'info') }
    return $ctx.path
}
#endregion

function New-SanPolicyXml([string]$Arch) {
    return @"
<?xml version="1.0" encoding="utf-8"?>
<unattend xmlns="urn:schemas-microsoft-com:unattend">
  <settings pass="offlineServicing">
    <component name="Microsoft-Windows-PartitionManager" processorArchitecture="$Arch" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
      <SanPolicy>4</SanPolicy>
    </component>
  </settings>
</unattend>
"@
}
#endregion

#region ---------------------------------------------------------------- Dialogs
function New-Dialog([string]$Title, [string]$Sub, [int]$W, [int]$H) {
    $d = New-Object W10SD.AppForm
    $d.Text = $Title; $d.Title = $Title; $d.Subtitle = $Sub
    $d.ShowInTaskbar = $false; $d.MinimizeBox = $false
    $d.StartPosition = 'CenterParent'
    $d.SetDesignSize($W, $H)
    return $d
}

function Show-EditionDialog {
    $eds = $App.Scan.Editions
    $d = New-Dialog (T 'edTitle') (T 'edLabel') 520 200
    $dd = New-Ctl 'DropField' $d 24 84 472 36
    $names = @(foreach ($e in $eds) { '{0}   [index {1}]' -f $e.Name, $e.Index })
    $sel = 0
    for ($i = 0; $i -lt $eds.Count; $i++) {
        if ($eds[$i].Name -match '\bPro\b' -and $eds[$i].Name -notmatch '\bN\b|Education|Workstation') { $sel = $i; break }
    }
    $dd.SetItems([string[]]$names, $sel)
    $ok = New-Ctl 'FlatButton' $d 376 142 120 38; $ok.Text = T 'btnOK'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d 248 142 120 38; $cn.Text = T 'btnCancelDlg'
    $ctx = @{ d = $d; r = $false }
    $ok.Add_Click({ $ctx.r = $true; $ctx.d.Close() }.GetNewClosure())
    $cn.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    [void]$d.ShowDialog($Form)
    $res = $null
    if ($ctx.r -and $dd.SelectedIndex -ge 0) { $res = $eds[$dd.SelectedIndex] }
    $d.Dispose()
    return $res
}

function Show-UXDialog([string]$Mode, [int]$Build) {
    $w11 = $Build -ge 22000
    $keys = New-Object System.Collections.Generic.List[string]
    if ($Mode -eq 'setup' -and $w11) { $keys.Add('Req') }
    if ($w11) { $keys.Add('MSA') }
    foreach ($k in 'Local', 'Regional', 'Privacy', 'BitLocker') { $keys.Add($k) }
    if ($Mode -eq 'wtg') { $keys.Add('San') }
    $keys.Add('Drivers')
    $keys.Add('Custom')

    $d = New-Dialog (T 'uxTitle') (T 'uxHeader') 740 200
    $card = New-Object W10SD.Card
    $d.Controls.Add($card)
    $ctx = @{ cb = @{}; user = $null; xml = $null; btn = $null; d = $d; ok = $false; drvHost = [bool]$App.UX.DrvHost; drvPath = [string]$App.UX.DrvPath }
    $y = 16
    foreach ($k in $keys) {
        $t = New-Ctl 'Toggle' $card 18 $y 656 28
        $t.Text = T "ux$k"
        $t.Checked = [bool]$App.UX[$k]
        $ctx.cb[$k] = $t
        $y += 34
        if ($k -eq 'Local') {
            $ctx.user = New-Ctl 'Field' $card 62 $y 240 34
            $ctx.user.MaxLength = 20
            $ctx.user.Text = $App.UX.LocalName
            $y += 44
        }
        if ($k -eq 'Drivers') {
            # a folder of drivers, or the drivers of this PC
            $ctx.drv = New-Ctl 'Field' $card 62 $y 300 34
            $ctx.drv.ReadOnly = $true
            $ctx.drvBr = New-Ctl 'FlatButton' $card 370 $y 120 34
            $ctx.drvBr.Text = T 'btnBrowse'
            $ctx.drvPc = New-Ctl 'FlatButton' $card 498 $y 176 34
            $ctx.drvPc.Text = T 'btnDrvHost'
            $y += 44
        }
        if ($k -eq 'Custom') {
            $ctx.xml = New-Ctl 'Field' $card 62 $y 352 34
            $ctx.xml.ReadOnly = $true
            $ctx.xml.Text = $App.UX.CustomPath
            # make one with the AutoUnattend.xml builder
            $ctx.mk = New-Ctl 'FlatButton' $card 422 $y 124 34
            $ctx.mk.Text = T 'btnUbCreate'
            $ctx.btn = New-Ctl 'FlatButton' $card 550 $y 124 34
            $ctx.btn.Text = T 'btnBrowse'
            $y += 44
        }
    }
    Place $card 20 80 700 ($y + 6)
    $by = 80 + $y + 6 + 18
    $ok = New-Ctl 'FlatButton' $d 600 $by 120 38; $ok.Text = T 'btnOK'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d 472 $by 120 38; $cn.Text = T 'btnCancelDlg'
    $d.SetDesignSize(740, ($by + 38 + 20))

    $ctx.upd = {
        $custom = $ctx.cb['Custom'].Checked
        # San (Windows To Go) and the drivers do not go into AutoUnattend.xml: they stay with a file of one's own too
        foreach ($k in @($ctx.cb.Keys)) { if ($k -notin 'Custom', 'San', 'Drivers') { $ctx.cb[$k].Enabled = -not $custom } }
        $ctx.user.Enabled = (-not $custom) -and $ctx.cb['Local'].Checked
        $ctx.xml.Enabled = $custom; $ctx.btn.Enabled = $custom; $ctx.mk.Enabled = $custom
        $dv = $ctx.cb['Drivers'].Checked
        $ctx.drv.Enabled = $dv; $ctx.drvBr.Enabled = $dv; $ctx.drvPc.Enabled = $dv
        if ($ctx.drvHost) { $ctx.drv.Text = T 'drvHost' } else { $ctx.drv.Text = $ctx.drvPath }
    }.GetNewClosure()
    $ctx.cb['Custom'].add_CheckedChanged({ & $ctx.upd }.GetNewClosure())
    $ctx.cb['Local'].add_CheckedChanged({ & $ctx.upd }.GetNewClosure())
    $ctx.cb['Drivers'].add_CheckedChanged({ & $ctx.upd }.GetNewClosure())
    $ctx.btn.Add_Click({
        $f = New-Object System.Windows.Forms.OpenFileDialog -Property @{ Title = (T 'uxCustom'); Filter = ((T 'fltXml') + ' (*.xml)|*.xml'); Multiselect = $false }
        if ($f.ShowDialog($ctx.d) -eq 'OK') { $ctx.xml.Text = $f.FileName }
    }.GetNewClosure())
    $ctx.mk.Add_Click({
        $p = Show-UnattendBuilder $ctx.d
        if ($p) { $ctx.xml.Text = $p }
    }.GetNewClosure())
    $ctx.drvBr.Add_Click({
        $p = Select-Folder (T 'pickDrv') $ctx.d
        if ($p) { $ctx.drvPath = $p; $ctx.drvHost = $false; & $ctx.upd }
    }.GetNewClosure())
    $ctx.drvPc.Add_Click({ $ctx.drvHost = $true; & $ctx.upd }.GetNewClosure())
    $ok.Add_Click({
        if ($ctx.cb['Drivers'].Checked -and -not $ctx.drvHost) {
            $p = $ctx.drvPath
            if (-not $p -or -not (Test-Path -LiteralPath $p -PathType Container) -or
                -not @(Get-ChildItem -LiteralPath $p -Recurse -File -Filter '*.inf' -ErrorAction SilentlyContinue | Select-Object -First 1).Count) {
                [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errDrvNone'), [string[]]@((T 'btnOK')), 0, 2, 0); return
            }
        }
        if ($ctx.cb['Custom'].Checked) {
            if (-not $ctx.xml.Text -or -not (Test-Path -LiteralPath $ctx.xml.Text)) {
                [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errCustom'), [string[]]@((T 'btnOK')), 0, 2, 0); return
            }
        } elseif ($ctx.cb['Local'].Checked) {
            $n = $ctx.user.Text.Trim()
            if (-not $n -or $n.Length -gt 20 -or $n -match '["/\\\[\]:;|=,+*?<>@]' -or $n -match '^\.+$') {
                [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errUser'), [string[]]@((T 'btnOK')), 0, 2, 0); return
            }
        }
        $ctx.ok = $true; $ctx.d.Close()
    }.GetNewClosure())
    $cn.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    & $ctx.upd

    [void]$d.ShowDialog($Form)
    $res = $null
    if ($ctx.ok) {
        $custom = $ctx.cb['Custom'].Checked
        $res = @{ LocalName = $ctx.user.Text.Trim(); CustomPath = $ctx.xml.Text; Custom = $custom }
        foreach ($k in 'Req', 'MSA', 'Local', 'Regional', 'Privacy', 'BitLocker', 'San', 'Drivers') {
            $res[$k] = $ctx.cb.ContainsKey($k) -and $ctx.cb[$k].Checked -and ($k -in 'San', 'Drivers' -or -not $custom)
        }
        $res.DrvHost = [bool]$ctx.drvHost; $res.DrvPath = [string]$ctx.drvPath
        if ($res.DrvHost) { $res.DrvPath = '' }
        foreach ($k in $ctx.cb.Keys) { $App.UX[$k] = $ctx.cb[$k].Checked }
        $App.UX.LocalName = $res.LocalName; $App.UX.CustomPath = $res.CustomPath
        $App.UX.DrvHost = $res.DrvHost; $App.UX.DrvPath = $ctx.drvPath
    }
    $d.Dispose()
    return $res
}

#region ---------------------------------------------------------------- Extra WinPE ISOs
# bcdedit /enum /v output -> one hashtable per entry: element name -> values ('@id' = the entry's GUID).
# Only the first line of a block (the identifier) has a translated name; element names are always English.
function Get-BcdBlocks($Lines) {
    $blocks = [System.Collections.Generic.List[object]]::new()
    $cur = $null; $last = $null
    foreach ($l in @($Lines)) {
        $l = [string]$l
        if ($l -match '^-{3,}\s*$') { $cur = @{}; $blocks.Add($cur); $last = $null; continue }
        if (-not $cur) { continue }
        if (-not $l.Trim()) { $cur = $null; continue }
        if ($l -match '^\s+(\S.*)$') { if ($last) { $cur[$last] = @($cur[$last]) + $Matches[1].Trim() }; continue }
        if ($l -match '^(\S+)\s+(.*)$') {
            $k = $Matches[1].ToLowerInvariant(); $v = $Matches[2].Trim()
            if (-not $cur.ContainsKey('@id') -and $v -match '^\{[0-9a-fA-F-]{36}\}$') { $cur['@id'] = $v; $last = $null; continue }
            $cur[$k] = @($v); $last = $k
        }
    }
    return $blocks
}

# start settings of a WinPE entry that are taken over to its copy (bcdedit /v element names)
$XpBootOpts = 'loadoptions', 'nx', 'pae', 'nointegritychecks', 'testsigning', 'detecthal', 'winpe', 'hal', 'kernel',
              'novesa', 'novga', 'graphicsmodedisabled', 'highestmode', 'quietboot', 'bootlog', 'sos', 'usefirmwarepcisettings',
              'usephysicaldestination', 'increaseuserva', 'nolowmem', 'removememory', 'truncatememory', 'onecpu', 'numproc'

# the WIM entries (ramdisk) in the boot menu of one BCD store of a WinPE ISO
function Read-PeBcd([string]$Bcd, [string]$Fw) {
    $exe = "$env:windir\System32\bcdedit.exe"
    $tmp = Join-Path $env:TEMP ('wbs_bcd_' + [guid]::NewGuid().ToString('N'))
    try {
        Copy-Item -LiteralPath $Bcd -Destination $tmp -Force -ErrorAction Stop
        Set-ItemProperty -LiteralPath $tmp -Name IsReadOnly -Value $false
        # @() keeps a list: a single block (as {bootmgr} always is) would be unwrapped to the bare hashtable
        $bm = @(Get-BcdBlocks (& $exe /store $tmp /enum '{bootmgr}' /v 2>$null))
        $os = @(Get-BcdBlocks (& $exe /store $tmp /enum osloader /v 2>$null))
    } finally { Remove-Item "$tmp*" -Force -ErrorAction SilentlyContinue }
    $order = @(); if ($bm.Count -and $bm[0].ContainsKey('displayorder')) { $order = @($bm[0]['displayorder']) }
    foreach ($b in $os) {
        if ($order.Count -and $order -notcontains $b['@id']) { continue }
        $dev = [string]@($b['device'])[0]
        if ($dev -notmatch '^ramdisk=\[[^\]]*\]\\?([^,]+\.wim),') { continue }
        $wim = $Matches[1]
        # the entry's own start settings (e.g. the "Native (Old PC)" entries of Sergei Strelec), set again on the copy
        $opts = @(foreach ($k in $XpBootOpts) { if ($b.ContainsKey($k)) { [pscustomobject]@{ Name = $k; Value = [string]@($b[$k])[0] } } })
        [pscustomobject]@{ Fw = $Fw; Wim = $wim; Path = [string]@($b['path'])[0]; SysRoot = [string]@($b['systemroot'])[0]
                           Desc = [string]@($b['description'])[0]; Arch = ''; Menu = ''; Made = $false; Opts = $opts }
    }
}

# the boot sector entries of a BIOS BCD store (DOS tools such as MHDD, Victoria or Ghost, started from an .mbr
# file), with the menu they are in: the tools menu (toolsdisplayorder, opened with TAB) or the main menu.
# Block headings of bcdedit are localized, so they are told apart by their elements: a path that is not an
# .exe or .efi program (Windows loaders and the memory tester are) and no osdevice.
function Read-PeTools([string]$Bcd) {
    $exe = "$env:windir\System32\bcdedit.exe"
    $tmp = Join-Path $env:TEMP ('wbs_bcd_' + [guid]::NewGuid().ToString('N'))
    try {
        Copy-Item -LiteralPath $Bcd -Destination $tmp -Force -ErrorAction Stop
        Set-ItemProperty -LiteralPath $tmp -Name IsReadOnly -Value $false
        $bl = @(Get-BcdBlocks (& $exe /store $tmp /enum all /v 2>$null))
    } finally { Remove-Item "$tmp*" -Force -ErrorAction SilentlyContinue }
    $bm = $bl | Where-Object { $_.ContainsKey('displayorder') -or $_.ContainsKey('toolsdisplayorder') } | Select-Object -First 1
    if (-not $bm) { return }
    $order = @($bm['displayorder']); $tools = @($bm['toolsdisplayorder'])
    foreach ($b in $bl) {
        $id = $b['@id']
        $inTools = $tools -contains $id
        if (-not $inTools -and $order -notcontains $id) { continue }
        $p = [string]@($b['path'])[0]; $dev = [string]@($b['device'])[0]
        if (-not $p -or $p -match '\.(exe|efi)$' -or $b.ContainsKey('osdevice') -or $dev -match '^ramdisk=') { continue }
        [pscustomobject]@{ Desc = [string]@($b['description'])[0]; Path = $p.TrimStart('\'); InTools = $inTools }
    }
}

# true when a file is inside image 1 of a WIM (DISM lists the files without mounting)
function Test-WimHasFile([string]$Wim, [string]$File) {
    try {
        $si = New-Object System.Diagnostics.ProcessStartInfo -Property @{
            FileName = "$env:windir\System32\dism.exe"; Arguments = "/English /List-Image /ImageFile:`"$Wim`" /Index:1"
            UseShellExecute = $false; RedirectStandardOutput = $true; RedirectStandardError = $true; CreateNoWindow = $true }
        $pr = [System.Diagnostics.Process]::Start($si)
        $err = $pr.StandardError.ReadToEndAsync()
        $out = $pr.StandardOutput.ReadToEnd(); $pr.WaitForExit(); [void]$err.Result
        if ($pr.ExitCode -ne 0) { return $false }
        $want = $File.Trim().TrimStart('\')
        foreach ($l in $out -split "`r?`n") { if ($l.Trim().TrimStart('\') -ieq $want) { return $true } }
    } catch {}
    return $false
}

# mounts a WinPE ISO, reads its boot menus and sizes, dismounts it again. A folder (an extracted ISO, e.g. Sergei
# Strelec with its own folder layout, boot files, settings and boot chain) is read where it is.
function Get-XpInfo([string]$Path) {
    $isDir = Test-Path -LiteralPath $Path -PathType Container
    if (-not $isDir -and [IO.Path]::GetExtension($Path) -ieq '.wim') {
        $w = Test-StandaloneWim $Path
        if (-not $w.Ok) { $ea = @($w.ErrArgs); throw (T $w.ErrKey @ea) }
        $fn = [IO.Path]::GetFileName($Path)
        $ents = @()
        if ($w.HasBios -and $w.Arch -in 'x86', 'amd64') {
            $ents += [pscustomobject]@{ Fw = 'bios'; Wim = $fn; Path = $w.BiosPath; SysRoot = '\Windows'; Desc = $w.Name; Arch = $w.Arch; Menu = ''; Made = $false; Opts = @() }
        }
        if ($w.HasUefi) {
            $ents += [pscustomobject]@{ Fw = 'uefi'; Wim = $fn; Path = $w.UefiPath; SysRoot = '\Windows'; Desc = $w.Name; Arch = $w.Arch; Menu = ''; Made = $false; Opts = @() }
        }
        if (-not $ents.Count) { throw (T 'errPbBoot') }
        $name = ([IO.Path]::GetFileNameWithoutExtension($Path) -replace '_', ' ').Trim()
        if (-not $name) { $name = $w.Name }
        return [pscustomobject]@{
            Path = $Path; Name = (Get-XpCleanName $name); Entries = $ents; Tools = @(); Off = [string[]]@(); WimMax = $w.Size
            IsWin = $false; Build = 0; IsDir = $false; IsWim = $true
            Total = $w.Size; MaxFile = $w.Size; InstSize = 0.0; MaxFat = $w.Size
            Arch = $w.Arch
            Fw = (@($ents | ForEach-Object { $_.Fw.ToUpperInvariant() } | Sort-Object -Unique) -join ' + ')
        }
    }
    $was = $true
    if ($isDir) {
        if ($Path -match '^[A-Za-z]:\\?$') { $Path = $Path.Substring(0, 2) + '\' } else { $Path = $Path.TrimEnd('\') }
    } else {
        $img = Get-DiskImage -ImagePath $Path -ErrorAction Stop
        $was = [bool]$img.Attached
        if (-not $was) { Mount-DiskImage -ImagePath $Path -StorageType ISO -Access ReadOnly -ErrorAction Stop | Out-Null }
    }
    try {
        $letter = $null
        if ($isDir) { $root = $Path.TrimEnd('\') }
        else {
            for ($i = 0; $i -lt 40 -and -not $letter; $i++) {
                try { $letter = (Get-DiskImage -ImagePath $Path | Get-Volume).DriveLetter } catch {}
                if (-not $letter) { Start-Sleep -Milliseconds 250 }
            }
            if (-not $letter) { throw (T 'errMount') }
            $root = "$($letter):"
        }
        $ents = @()
        $biosRel = Find-BiosBcd $root
        $tools = @()
        if ($biosRel) {
            $ents += @(Read-PeBcd "$root\$biosRel" 'bios')
            $tools = @(Read-PeTools "$root\$biosRel" | Where-Object { $_ -and (Test-Path -LiteralPath "$root\$($_.Path)" -PathType Leaf) })
        }
        if (Test-Path -LiteralPath "$root\efi\microsoft\boot\bcd") { $ents += @(Read-PeBcd "$root\efi\microsoft\boot\bcd" 'uefi') }
        $ents = @($ents | Where-Object { $_ -and (Test-Path -LiteralPath "$root\$($_.Wim)") })
        if (-not $ents.Count) { throw (T 'errXpNoBcd' ([IO.Path]::GetFileName($Path))) }
        # a menu for one firmware only (the other one may be missing or non-standard, e.g. a patched bootmgr):
        # the missing entry is made from the existing one when the WIM holds the other winload
        foreach ($fw in 'bios', 'uefi') {
            if (@($ents | Where-Object { $_.Fw -eq $fw }).Count) { continue }
            foreach ($e in @($ents)) {
                if ($fw -eq 'bios') { $p2 = $e.Path -replace '\.efi$', '.exe' } else { $p2 = $e.Path -replace '\.exe$', '.efi' }
                if ($p2 -ieq $e.Path -or -not (Test-WimHasFile "$root\$($e.Wim)" $p2)) { continue }
                $ents += [pscustomobject]@{ Fw = $fw; Wim = $e.Wim; Path = $p2; SysRoot = $e.SysRoot; Desc = $e.Desc; Arch = ''; Menu = ''; Made = $true; Opts = $e.Opts }
            }
        }
        $arch = @{}; $wimMax = 0.0
        foreach ($e in $ents) {
            $k = $e.Wim.ToLowerInvariant()
            if (-not $arch.ContainsKey($k)) {
                $a = 'amd64'
                try {
                    $wi = Get-WindowsImage -ImagePath "$root\$($e.Wim)" -Index 1
                    $a = switch ([int]$wi.Architecture) { 0 { 'x86' } 9 { 'amd64' } 12 { 'arm64' } default { 'amd64' } }
                } catch {}
                $arch[$k] = $a
                $wimMax = [math]::Max($wimMax, [double](Get-Item -LiteralPath "$root\$($e.Wim)" -Force).Length)
            }
            $e.Arch = $arch[$k]
        }
        # a Windows Setup ISO (boot.wim + install.wim/esd): its install image gets a folder of its own on the drive
        # (several Windows Setup ISOs can be added), and it gets
        # the setup options (requirement bypass, unattend) like a main Windows image
        $inst = $null; $build = 0
        foreach ($n in 'install.wim', 'install.esd', 'install.swm') {
            if (Test-Path -LiteralPath "$root\sources\$n") { $inst = "sources\$n"; break }
        }
        $isWin = [bool]($inst -and (Test-Path -LiteralPath "$root\sources\boot.wim"))
        if ($isWin) {
            if ($inst -like '*.swm') { throw (T 'errSwm') }
            try { $build = ([version](Get-WindowsImage -ImagePath "$root\$inst" -Index 1).Version).Build } catch {}
        }
        $files = @(Get-ChildItem -LiteralPath "$root\" -Recurse -File -Force)
        $label = ''
        if ($root -match '^[A-Za-z]:$') { $letter = $root[0] }
        if ($letter) { try { $label = [string](Get-Volume -DriveLetter $letter).FileSystemLabel } catch {} }
        $name = ($label -replace '_', ' ').Trim()
        if (-not $name) { $name = [IO.Path]::GetFileNameWithoutExtension($Path.TrimEnd('\')) }
        if (-not $name) { $name = $root }
        return [pscustomobject]@{
            Path = $Path; Name = (Get-XpCleanName $name); Entries = $ents; Tools = $tools; Off = [string[]]@(); WimMax = $wimMax
            IsWin = $isWin; Build = $build; IsDir = $isDir
            Total = [double]($files | Measure-Object -Property Length -Sum).Sum
            MaxFile = [double]($files | Measure-Object -Property Length -Maximum).Maximum
            # what would go to the FAT32 partition (install.wim/esd of a Windows Setup ISO goes to the NTFS one)
            InstSize = [double](@($files | Where-Object { $isWin -and $_.FullName.Substring($root.Length + 1) -match '^sources\\install\.(wim|esd)$' }) | Measure-Object -Property Length -Sum).Sum
            MaxFat = [double](@($files | Where-Object { -not ($isWin -and $_.FullName.Substring($root.Length + 1) -match '^sources\\install\.(wim|esd)$') }) | Measure-Object -Property Length -Maximum).Maximum
            Arch = (@($arch.Values | Sort-Object -Unique) -join '+')
            Fw = (@($ents | ForEach-Object { $_.Fw.ToUpperInvariant() } | Sort-Object -Unique) -join ' + ')
        }
    } finally {
        if (-not $isDir -and -not $was) { Dismount-DiskImage -ImagePath $Path -ErrorAction SilentlyContinue | Out-Null }
    }
}

# a boot menu name: no double quotes or control characters (they would break the bcdedit command line)
function Get-XpCleanName([string]$s) {
    $s = ($s -replace '["\p{C}]', '' -replace '\s+', ' ').Trim()
    if ($s.Length -gt 60) { $s = $s.Substring(0, 60).Trim() }
    return $s
}

# the entries (Prop 'Entries', key prefix 'e') or tools ('Tools', 't') of an extra ISO that are chosen for the boot menu:
# $x.Off holds the keys ("e0", "t3", ...) of those that were switched off
function Get-XpChosen($x, [string]$Prop, [string]$Pfx) {
    $off = @($x.Off); $list = @($x.$Prop)
    for ($i = 0; $i -lt $list.Count; $i++) { if ($list[$i] -and $off -notcontains "$Pfx$i") { $list[$i] } }
}

# extra ISOs as the job gets them: only the entries and tools chosen for each ISO (its other WIMs are not copied at all)
function ConvertTo-XpParams($Extras, [string]$DefPath) {
    foreach ($x in @($Extras)) {
        if (-not $x) { continue }
        [pscustomobject]@{ Path = $x.Path; Name = $x.Name; IsWin = [bool]$x.IsWin; IsDir = [bool]$x.IsDir; IsWim = [bool]$x.IsWim; IsDefault = [bool]($DefPath -and $x.Path -ieq $DefPath)
                           Entries = @(foreach ($e in @(Get-XpChosen $x 'Entries' 'e')) { $e | Select-Object * })
                           Tools = @(foreach ($t in @(Get-XpChosen $x 'Tools' 't')) { $t | Select-Object * })
                           AllWims = @($x.Entries | ForEach-Object { $_.Wim } | Sort-Object -Unique) }
    }
}

# the boot menu text of every entry: the user's name, plus the ISO's own entry name when it has several,
# and " (2)" when the same text is already used in that menu ($Used: names already in the menu)
function Set-XpMenuNames($Extras, $Used) {
    $used = @{ bios = @{}; uefi = @{} }
    foreach ($u in @($Used)) { if ($u) { $used.bios[([string]$u).ToLowerInvariant()] = $true; $used.uefi[([string]$u).ToLowerInvariant()] = $true } }
    foreach ($x in $Extras) {
        foreach ($e in $x.Entries) {
            $m = $x.Name
            if (@($x.Entries | Where-Object { $_.Fw -eq $e.Fw }).Count -gt 1) {
                $d = Get-XpCleanName $e.Desc; if (-not $d) { $d = [IO.Path]::GetFileNameWithoutExtension($e.Wim) }
                $m = "$m - $d"
            }
            $base = $m; $i = 1
            while ($used[$e.Fw].ContainsKey($m.ToLowerInvariant())) { $i++; $m = "$base ($i)" }
            $used[$e.Fw][$m.ToLowerInvariant()] = $true
            $e.Menu = $m
        }
    }
}

# the boot menu name the main image gets by default: Windows Setup for Windows, else the volume label of the image
function Get-XpMainDefault {
    $sc = $App.Scan
    if ($sc -and $sc.Kind -eq 'windows') { return 'Windows Setup' }
    $n = ''
    if ($sc) { $n = Get-XpCleanName (([string]$sc.Label) -replace '_', ' ') }
    if (-not $n -and $App.ImagePath) { $n = Get-XpCleanName ([IO.Path]::GetFileNameWithoutExtension($App.ImagePath)) }
    if (-not $n) { $n = 'Windows Setup' }
    return $n
}
function Get-XpMainName { $n = Get-XpCleanName ([string]$App.XpMainName); if (-not $n) { $n = Get-XpMainDefault }; return $n }

# which boot menu entries and BIOS tools of one extra ISO are added: returns the keys of those switched off
# (see Get-XpChosen), or $null on Cancel
function Show-XpPickDialog($x, $Owner) {
    $ents = @($x.Entries); $tls = @($x.Tools | Where-Object { $_ })
    $off = @($x.Off)
    $hasT = $tls.Count -gt 0
    $title = T 'xpPickTitle' $x.Name; $sub = T 'xpPickSub'
    $eTxt = @(foreach ($e in $ents) {
        $dsc = Get-XpCleanName $e.Desc; if (-not $dsc) { $dsc = [IO.Path]::GetFileName($e.Wim) }
        '{0}  ·  {1}  ·  {2}' -f $e.Fw.ToUpperInvariant(), $e.Arch, $dsc
    })
    $tTxt = @(foreach ($t in $tls) { $dsc = Get-XpCleanName $t.Desc; if (-not $dsc) { $dsc = [IO.Path]::GetFileName($t.Path) }; $dsc })
    # the size comes from the texts (in design units), so no language is cut off
    $sc = [W10SD.Theme]::Px(1000) / 1000.0
    $mw = { param($s, $f) [System.Windows.Forms.TextRenderer]::MeasureText([string]$s, $f).Width / $sc }
    $ew = 300; foreach ($s in $eTxt) { $ew = [math]::Max($ew, [int](& $mw $s ([W10SD.Theme]::Body)) + 56) }
    $tw = 0; if ($hasT) { $tw = 200; foreach ($s in $tTxt) { $tw = [math]::Max($tw, [int](& $mw $s ([W10SD.Theme]::Body)) + 56) } }
    $head = [int][math]::Max((& $mw $title ([W10SD.Theme]::Title)), (& $mw $sub ([W10SD.Theme]::Sub))) + 68 + 32
    $W = 40 + 18 + $ew + 18; if ($hasT) { $W += 20 + $tw }
    if ($W -lt $head) { $ew += $head - $W; $W = $head }
    $W = [math]::Min([math]::Max($W, 520), 1200)
    $rows = [math]::Max($ents.Count, $tls.Count)
    $ch = 40 + $rows * 30 + 14
    $d = New-Dialog $title $sub $W 200
    $card = New-Ctl 'Card' $d 20 80 ($W - 40) $ch
    $ctx = @{ d = $d; ok = $false; tg = [System.Collections.Generic.List[object]]::new() }
    $c1 = New-Caption $card 18 14 $ew; $c1.Text = T 'xpPickEntries'
    for ($i = 0; $i -lt $ents.Count; $i++) {
        $t = New-Ctl 'Toggle' $card 18 (40 + $i * 30) $ew 26
        $t.Text = $eTxt[$i]; $t.Checked = $off -notcontains "e$i"; $t.Tag = "e$i"
        $ctx.tg.Add($t)
    }
    if ($hasT) {
        $tx = 18 + $ew + 20; $tw = $W - 40 - $tx - 18
        $c2 = New-Caption $card $tx 14 $tw; $c2.Text = T 'xpPickTools'
        for ($i = 0; $i -lt $tls.Count; $i++) {
            $t = New-Ctl 'Toggle' $card $tx (40 + $i * 30) $tw 26
            $t.Text = $tTxt[$i]; $t.Checked = $off -notcontains "t$i"; $t.Tag = "t$i"
            $ctx.tg.Add($t)
        }
    }
    $by = 80 + $ch + 18
    $ok = New-Ctl 'FlatButton' $d ($W - 140) $by 120 38; $ok.Text = T 'btnOK'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d ($W - 268) $by 120 38; $cn.Text = T 'btnCancelDlg'
    $d.SetDesignSize($W, ($by + 38 + 20))
    $ctx.ents = $ents
    $ok.Add_Click({
        # an ISO with entries for both firmwares, left with entries for only one: the other menu gets nothing,
        # so a PC started that way goes straight to the main image
        $on = @(foreach ($t in $ctx.tg) { if ($t.Checked -and ([string]$t.Tag).StartsWith('e')) { $ctx.ents[[int]([string]$t.Tag).Substring(1)].Fw } })
        $had = @($ctx.ents | ForEach-Object { $_.Fw } | Sort-Object -Unique)
        foreach ($fw in $had) {
            if ($on.Count -and $on -notcontains $fw) {
                $a = [W10SD.Dialogs]::Msg($ctx.d, (T 'xpTitle'), (T 'xpPickOneFw' $fw.ToUpperInvariant()), [string[]]@((T 'btnOK'), (T 'btnCancelDlg')), 0, 1, 1)
                if ($a -ne 0) { return }
                break
            }
        }
        $ctx.ok = $true; $ctx.d.Close()
    }.GetNewClosure())
    $cn.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    [void]$d.ShowDialog($Owner)
    $res = $null
    if ($ctx.ok) { $res = [string[]]@(foreach ($t in $ctx.tg) { if (-not $t.Checked) { [string]$t.Tag } }) }
    $d.Dispose()
    if ($null -eq $res) { return $null }
    return , $res    # the comma keeps an empty list from turning into $null
}

# reads extra ISOs / extracted ISO folders for a list ($Have: paths already in it or used as the main image; $Room: how
# many more fit, of $Max). Returns the new ones; problems are shown on $Owner.
function Add-XpSources($Paths, $Have, $Owner, [int]$Room, [int]$Max) {
    $msg = { param($t) [void][W10SD.Dialogs]::Msg($Owner, (T 'errTitle'), [string]$t, [string[]]@((T 'btnOK')), 0, 2, 0) }
    $have = @($Have | Where-Object { $_ } | ForEach-Object { ([string]$_).TrimEnd('\') })
    foreach ($p in @($Paths)) {
        if (-not $p) { continue }
        $isDir = Test-Path -LiteralPath $p -PathType Container
        if (-not $isDir -and [IO.Path]::GetExtension($p) -notin '.iso', '.wim') { & $msg (T 'errDropType'); continue }
        if ($Room -le 0) { & $msg (T 'errXpMax' $Max); break }
        if ($have -contains $p.TrimEnd('\')) { & $msg (T 'errXpDup' ([IO.Path]::GetFileName($p.TrimEnd('\')))); continue }
        $Owner.Cursor = 'WaitCursor'
        try {
            $x = Get-XpInfo $p
            if ($x.IsWin) { Write-Log (T 'logXpWin' $x.Name) }
            Write-Log (T 'logXpAdd' $p $x.Arch $x.Fw @($x.Entries).Count)
            if (@($x.Tools).Count) { Write-Log (T 'logXpToolsFound' @($x.Tools).Count) }
            foreach ($e in @($x.Entries | Where-Object { $_.Made })) {
                $from = 'BIOS'; if ($e.Fw -eq 'bios') { $from = 'UEFI' }
                Write-Log (T 'logXpMade' $e.Fw.ToUpperInvariant() $from $e.Path)
            }
            $have += $p.TrimEnd('\'); $Room--
            $x
        } catch {
            $Owner.Cursor = 'Default'
            & $msg $_.Exception.Message
        }
        $Owner.Cursor = 'Default'
    }
}

function Show-XpDialog {
    $max = 6
    $d = New-Dialog (T 'xpTitle') (T 'xpHeader') 820 200
    $top = 86                           # first ISO row, under the main image name
    $sy = $top + $max * 42 + 68         # top of the default entry / wait row
    $card = New-Ctl 'Card' $d 20 80 780 ($sy + 90)
    $ctx = @{ d = $d; items = [System.Collections.Generic.List[object]]::new(); rows = @(); ok = $false; max = $max
              defPath = $App.XpDefault; timeout = [int]$App.XpTimeout }
    foreach ($x in $App.Extras) { $ctx.items.Add($x) }
    # the main image's own entry
    $capMain = New-Caption $card 18 16 280; $capMain.Text = T 'xpMainName'
    $fMain = New-Ctl 'Field' $card 18 36 280 34; $fMain.MaxLength = 60; $fMain.Text = Get-XpMainName
    $infMain = New-Text $card 306 44 454 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
    $infMain.Text = [IO.Path]::GetFileName([string]$App.ImagePath); $infMain.AutoEllipsis = $true
    $ctx.main = $fMain
    # one row per ISO: menu name, sizes, move up / down (= order in the boot menu), entries to add, remove
    for ($i = 0; $i -lt $max; $i++) {
        $y = $top + $i * 42
        $f = New-Ctl 'Field' $card 18 $y 280 34; $f.MaxLength = 60
        $inf = New-Text $card 306 ($y + 8) 192 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim); $inf.AutoEllipsis = $true
        $up = New-Ctl 'FlatButton' $card 504 $y 36 34; $up.Font = [W10SD.Theme]::IconSmall; $up.Text = [string][char]0xE70E; $up.Tag = $i
        $dn = New-Ctl 'FlatButton' $card 544 $y 36 34; $dn.Font = [W10SD.Theme]::IconSmall; $dn.Text = [string][char]0xE70D; $dn.Tag = $i
        $pk = New-Ctl 'FlatButton' $card 586 $y 122 34; $pk.Font = [W10SD.Theme]::Small; $pk.Tag = $i
        $rm = New-Ctl 'FlatButton' $card 714 $y 46 34; $rm.Font = [W10SD.Theme]::Icon; $rm.Text = [string][char]0xE711; $rm.Tag = $i
        $ctx.rows += , @{ f = $f; i = $inf; b = $rm; up = $up; dn = $dn; pk = $pk }
    }
    $empty = New-Text $card 18 ($top + 8) 742 20 ([W10SD.Theme]::Body) ([W10SD.Theme]::Dim); $empty.Text = T 'xpEmpty'
    $hint = New-Text $card 18 ($top + $max * 42 + 4) 742 58 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim); $hint.Text = T 'xpHint'
    # default entry and wait of the boot menu
    $capDef = New-Caption $card 18 $sy 380; $capDef.Text = T 'xpDefault'
    $capTo = New-Caption $card 408 $sy 274; $capTo.Text = T 'xpTimeout'
    $dDef = New-Ctl 'DropField' $card 18 ($sy + 20) 380 34
    $fTo = New-Ctl 'Field' $card 408 ($sy + 20) 70 34; $fTo.MaxLength = 3; $fTo.Text = [string]$ctx.timeout
    $ctx.def = $dDef; $ctx.to = $fTo
    $px = 486
    foreach ($v in 5, 10, 30, 60) {
        $pb = New-Ctl 'FlatButton' $card $px ($sy + 20) 44 34; $pb.Text = [string]$v; $pb.Tag = $v
        $pb.Add_Click({ param($o, $e) $ctx.to.Text = [string]$o.Tag }.GetNewClosure())
        $px += 50
    }
    $note = New-Text $card 18 ($sy + 62) 664 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim); $note.Text = T 'xpTimeoutZero'
    $by = 80 + $sy + 90 + 18
    $add = New-Ctl 'FlatButton' $d 20 $by 180 38; $add.Text = T 'xpAdd'
    $addDir = New-Ctl 'FlatButton' $d 208 $by 180 38; $addDir.Text = T 'xpAddDir'
    $ok = New-Ctl 'FlatButton' $d 680 $by 120 38; $ok.Text = T 'btnOK'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d 552 $by 120 38; $cn.Text = T 'btnCancelDlg'
    $d.SetDesignSize(820, ($by + 38 + 20))
    $ctx.empty = $empty; $ctx.add = $add; $ctx.addDir = $addDir

    # the default entry list: the main image, then every ISO under the name typed for it
    $ctx.fillDef = {
        $mn = $ctx.main.Text.Trim(); if (-not $mn) { $mn = T 'xpDefMain' }
        $names = @($mn); $sel = 0
        for ($i = 0; $i -lt $ctx.items.Count; $i++) {
            $nm = $ctx.rows[$i].f.Text.Trim(); if (-not $nm) { $nm = [IO.Path]::GetFileName($ctx.items[$i].Path) }
            $names += $nm
            if ($ctx.defPath -and $ctx.items[$i].Path -ieq $ctx.defPath) { $sel = $i + 1 }
        }
        $ctx.def.SetItems([string[]]$names, $sel)
        $ctx.def.Enabled = $ctx.items.Count -gt 0
    }.GetNewClosure()
    $dDef.add_Changed({
        $ctx.defPath = $null
        if ($ctx.def.SelectedIndex -gt 0) { $ctx.defPath = $ctx.items[$ctx.def.SelectedIndex - 1].Path }
    }.GetNewClosure())

    # keeps typed names when rows move
    $ctx.save = { for ($i = 0; $i -lt $ctx.items.Count; $i++) { $ctx.items[$i].Name = $ctx.rows[$i].f.Text } }.GetNewClosure()
    $ctx.show = {
        for ($i = 0; $i -lt $ctx.max; $i++) {
            $r = $ctx.rows[$i]; $on = $i -lt $ctx.items.Count
            $r.f.Visible = $on; $r.i.Visible = $on; $r.b.Visible = $on; $r.up.Visible = $on; $r.dn.Visible = $on; $r.pk.Visible = $on
            if ($on) {
                $x = $ctx.items[$i]
                $r.f.Text = $x.Name
                $r.i.Text = '{0}  ·  {1}  ·  {2}' -f $x.Arch, (Format-Size $x.Total), $x.Fw
                $r.up.Enabled = $i -gt 0; $r.dn.Enabled = $i -lt $ctx.items.Count - 1
                $all = @($x.Entries).Count + @($x.Tools | Where-Object { $_ }).Count
                $sel = @(Get-XpChosen $x 'Entries' 'e').Count + @(Get-XpChosen $x 'Tools' 't').Count
                $r.pk.Text = T 'xpPick' $sel $all
            }
        }
        $ctx.empty.Visible = $ctx.items.Count -eq 0
        $ctx.add.Enabled = $ctx.items.Count -lt $ctx.max
        $ctx.addDir.Enabled = $ctx.add.Enabled
        & $ctx.fillDef
        # rows shown for the first time got their window now: they take dropped files too
        if ($ctx.d.IsHandleCreated) { [W10SD.FileDrop]::Enable($ctx.d) }
    }.GetNewClosure()
    foreach ($r in $ctx.rows) {
        $r.b.Add_Click({ param($o, $e) & $ctx.save; $ctx.items.RemoveAt([int]$o.Tag); & $ctx.show }.GetNewClosure())
        # moving a row moves the ISO's entries in the boot menu
        $mv = {
            param($o, $e)
            $i = [int]$o.Tag; $j = $i - 1; if ($o.Text -eq [string][char]0xE70D) { $j = $i + 1 }
            if ($j -lt 0 -or $j -ge $ctx.items.Count) { return }
            & $ctx.save
            $t = $ctx.items[$i]; $ctx.items[$i] = $ctx.items[$j]; $ctx.items[$j] = $t
            & $ctx.show
        }.GetNewClosure()
        $r.up.Add_Click($mv); $r.dn.Add_Click($mv)
        $r.pk.Add_Click({
            param($o, $e)
            & $ctx.save
            $x = $ctx.items[[int]$o.Tag]
            $off = Show-XpPickDialog $x $ctx.d
            if ($off -is [array]) { $x | Add-Member -NotePropertyName Off -NotePropertyValue ([string[]]$off) -Force }
            & $ctx.show
        }.GetNewClosure())
        $r.f.Box.add_TextChanged({ & $ctx.fillDef }.GetNewClosure())
    }
    $fMain.Box.add_TextChanged({ & $ctx.fillDef }.GetNewClosure())
    # ISOs or folders (extracted ISOs) from the buttons or dropped on the window
    $ctx.addPaths = {
        param($paths)
        & $ctx.save
        $have = @($App.ImagePath) + @($ctx.items | ForEach-Object { $_.Path })
        foreach ($x in @(Add-XpSources $paths $have $ctx.d ($ctx.max - $ctx.items.Count) $ctx.max)) { $ctx.items.Add($x) }
        & $ctx.show
    }.GetNewClosure()
    $add.Add_Click({
        $f = New-Object System.Windows.Forms.OpenFileDialog -Property @{ Title = (T 'xpAdd'); Filter = ('{0} (*.iso;*.wim)|*.iso;*.wim|{1} (*.iso)|*.iso|{2} (*.wim)|*.wim' -f (T 'fltPe'), (T 'fltIso'), (T 'fltPeWim')); Multiselect = $true }
        if ($f.ShowDialog($ctx.d) -eq 'OK') { & $ctx.addPaths $f.FileNames }
    }.GetNewClosure())
    $addDir.Add_Click({
        $p = Select-Folder (T 'xpPickDir') $ctx.d
        if ($p) { & $ctx.addPaths @($p) }
    }.GetNewClosure())
    $ok.Add_Click({
        & $ctx.save
        foreach ($x in $ctx.items) {
            $x.Name = Get-XpCleanName $x.Name
            if (-not $x.Name) { [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errXpName'), [string[]]@((T 'btnOK')), 0, 2, 0); & $ctx.show; return }
            if (-not @(Get-XpChosen $x 'Entries' 'e').Count -and -not @(Get-XpChosen $x 'Tools' 't').Count) {
                [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errXpNone' $x.Name), [string[]]@((T 'btnOK')), 0, 2, 0); & $ctx.show; return
            }
        }
        $tv = -1
        if (-not [int]::TryParse($ctx.to.Text.Trim(), [ref]$tv) -or $tv -lt 0 -or $tv -gt 999) {
            [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errXpTimeout'), [string[]]@((T 'btnOK')), 0, 2, 0); return
        }
        $ctx.timeout = $tv
        $ctx.mainName = Get-XpCleanName $ctx.main.Text
        if (-not $ctx.mainName) { [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errXpName'), [string[]]@((T 'btnOK')), 0, 2, 0); return }
        if ($ctx.defPath -and -not @($ctx.items | Where-Object { $_.Path -ieq $ctx.defPath }).Count) { $ctx.defPath = $null }
        $ctx.ok = $true; $ctx.d.Close()
    }.GetNewClosure())
    $cn.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())

    # work on copies, so Cancel leaves the list as it was
    $copies = [System.Collections.Generic.List[object]]::new()
    foreach ($x in $ctx.items) { $copies.Add(($x | Select-Object *)) }
    $ctx.items = $copies
    & $ctx.show
    $d.Add_Shown({ [W10SD.FileDrop]::Enable($ctx.d) }.GetNewClosure())
    $App.DropTo = @{ Form = $d; Add = $ctx.addPaths }
    try { [void]$d.ShowDialog($Form) } finally { $App.DropTo = $null }
    # ToArray(): @() on this List[object] throws "argument types do not match" in Windows PowerShell 5.1
    if ($ctx.ok) { $App.Extras = [object[]]$ctx.items.ToArray(); $App.XpDefault = $ctx.defPath; $App.XpTimeout = $ctx.timeout; $App.XpMainName = $ctx.mainName }
    $d.Dispose()
    Update-Rules
}
#endregion

# the help text is written with line breaks inside sentences; the box wraps it itself (its width and font differ by
# language), so a sentence broken over lines is joined again. A line that ends a sentence (. : ! ? ...), a blank line
# and a line starting with "- " or "12. " start a new paragraph; each paragraph keeps its indent, and its wrapped
# lines start under its text, not under the "- " or "12. ".
function Set-HelpText($Box, [string]$Text) {
    $paras = [System.Collections.Generic.List[object]]::new()
    $cur = $null
    foreach ($ln in ($Text -replace "`r", '') -split "`n") {
        $t = $ln.TrimEnd()
        if (-not $t) { $cur = $null; $paras.Add([pscustomobject]@{ Ind = 0; Mark = 0; Text = '' }); continue }
        $body = $t.TrimStart(); $ind = $t.Length - $body.Length
        $mk = [regex]::Match($body, '^(-|\d+\.)\s+')
        if ($cur -and -not $mk.Success -and $cur.Text -notmatch '[.:!?)。：！？]$') {
            # Chinese and the like are not written with spaces between words
            $sp = ' '; if ($cur.Text -match '[　-鿿＀-￯]$' -or $body -match '^[　-鿿＀-￯]') { $sp = '' }
            $cur.Text += $sp + $body
            continue
        }
        $cur = [pscustomobject]@{ Ind = $ind; Mark = $mk.Length; Text = $body }
        $paras.Add($cur)
    }
    $Box.Text = ($paras | ForEach-Object { $_.Text }) -join "`n"
    # pixels of n characters of the box's font (spaces for the indent, the marker itself for the hanging part)
    $px = { param([string]$s) if (-not $s) { return 0 }
        [System.Windows.Forms.TextRenderer]::MeasureText("|$s|", $Box.Font, [System.Drawing.Size]::Empty, 'NoPadding').Width -
        [System.Windows.Forms.TextRenderer]::MeasureText('||', $Box.Font, [System.Drawing.Size]::Empty, 'NoPadding').Width }
    $pos = 0
    foreach ($p in $paras) {
        if ($p.Text) {
            $Box.Select($pos, $p.Text.Length)
            $Box.SelectionIndent = & $px (' ' * $p.Ind)
            $Box.SelectionHangingIndent = & $px $p.Text.Substring(0, $p.Mark)
        }
        $pos += $p.Text.Length + 1
    }
    $Box.Select(0, 0)
}

function Show-About {
    $d = New-Dialog $AppName $AppVerText 640 600
    $card = New-Ctl 'Card' $d 20 80 600 444
    $links = @(
        @('erturk-dev.netlify.app', 'https://erturk-dev.netlify.app/'),
        @('github.com/abdullah-erturk', 'https://github.com/abdullah-erturk'),
        @('www.tnctr.com', 'https://www.tnctr.com/'),
        @('UEFI:NTFS - github.com/pbatard/uefi-ntfs (GPLv2+)', 'https://github.com/pbatard/uefi-ntfs'))
    $by = New-Text $card 18 16 400 24 ([W10SD.Theme]::Bold) ([W10SD.Theme]::Text)
    $by.Text = T 'aboutBy'
    # "Buy me a coffee" button, in line with the author text (drawn at 2x, shown zoomed for sharp edges)
    $bmc = New-Object System.Windows.Forms.PictureBox
    $bmc.BackColor = [System.Drawing.Color]::Transparent; $bmc.SizeMode = 'Zoom'
    $bmc.Cursor = [System.Windows.Forms.Cursors]::Hand; $bmc.Tag = 'https://buymeacoffee.com/abdullaherturk'
    $bw = 320; $bh = 64
    $img = New-Object System.Drawing.Bitmap $bw, $bh
    $g = [System.Drawing.Graphics]::FromImage($img)
    $g.SmoothingMode = 'AntiAlias'; $g.TextRenderingHint = 'AntiAliasGridFit'
    $gp = New-Object System.Drawing.Drawing2D.GraphicsPath
    $rr = 20; $gp.AddArc(0, 0, $rr, $rr, 180, 90); $gp.AddArc($bw - $rr - 1, 0, $rr, $rr, 270, 90)
    $gp.AddArc($bw - $rr - 1, $bh - $rr - 1, $rr, $rr, 0, 90); $gp.AddArc(0, $bh - $rr - 1, $rr, $rr, 90, 90); $gp.CloseFigure()
    $yb = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255, 221, 0))
    $g.FillPath($yb, $gp)
    $ink = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(13, 12, 34))
    $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(13, 12, 34)), 4
    # cup: tapered body, handle, two steam lines
    $g.FillPolygon($ink, [System.Drawing.PointF[]]@((New-Object System.Drawing.PointF 22, 24), (New-Object System.Drawing.PointF 50, 24), (New-Object System.Drawing.PointF 46, 50), (New-Object System.Drawing.PointF 26, 50)))
    $g.DrawArc($pen, 44, 28, 14, 14, 270, 180)
    $g.DrawBezier($pen, 30, 18, 27, 14, 33, 11, 30, 7); $g.DrawBezier($pen, 40, 18, 37, 14, 43, 11, 40, 7)
    $fnt = New-Object System.Drawing.Font 'Segoe UI Semibold', 22, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
    $sf = New-Object System.Drawing.StringFormat; $sf.LineAlignment = 'Center'
    $g.DrawString('Buy me a coffee', $fnt, $ink, (New-Object System.Drawing.RectangleF 70, 0, ($bw - 74), $bh), $sf)
    $g.Dispose(); $fnt.Dispose(); $pen.Dispose(); $ink.Dispose(); $yb.Dispose(); $gp.Dispose()
    $bmc.Image = $img
    $bmc.Add_Click({ param($o, $e) try { Start-Process ([string]$o.Tag) } catch {} })
    $ToolTip.SetToolTip($bmc, 'buymeacoffee.com/abdullaherturk')
    Place $bmc 422 10 160 32
    $card.Controls.Add($bmc)
    $y = 46
    foreach ($l in $links) {
        $ll = New-Object System.Windows.Forms.LinkLabel
        $ll.Text = $l[0]; $ll.Tag = $l[1]; $ll.AutoSize = $false; $ll.UseMnemonic = $false
        $ll.BackColor = [System.Drawing.Color]::Transparent; $ll.Font = [W10SD.Theme]::Body
        $ll.LinkColor = [W10SD.Theme]::AccentHi; $ll.ActiveLinkColor = [W10SD.Theme]::Accent2; $ll.VisitedLinkColor = [W10SD.Theme]::AccentHi
        $ll.LinkBehavior = 'HoverUnderline'
        $ll.Add_LinkClicked({ param($o, $e) try { Start-Process ([string]$o.Tag) } catch {} })
        Place $ll 18 $y 560 22
        $card.Controls.Add($ll)
        $y += 24
    }
    $cr = New-Text $card 18 ($y + 4) 564 40 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
    $cr.Text = T 'credits'
    $help = New-Object System.Windows.Forms.RichTextBox
    $help.ReadOnly = $true; $help.BorderStyle = 'None'; $help.DetectUrls = $false
    $help.BackColor = [W10SD.Theme]::Field; $help.ForeColor = [W10SD.Theme]::Text; $help.Font = [W10SD.Theme]::Small
    [W10SD.Glass]::DarkScroll($help)
    Place $help 18 ($y + 52) 564 (444 - $y - 52 - 16)
    Set-HelpText $help (T 'helpText')
    $card.Controls.Add($help)
    $ok = New-Ctl 'FlatButton' $d 500 540 120 38; $ok.Text = T 'btnCloseDlg'; $ok.Primary = $true
    $ctx = @{ d = $d }
    $ok.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    [void]$d.ShowDialog($Form)
    $d.Dispose()
}
#endregion

#region ---------------------------------------------------------------- Actions
function Select-Image {
    $dlg = New-Object System.Windows.Forms.OpenFileDialog -Property @{
        Title = (T 'pickTitle'); Multiselect = $false
        Filter = ('{0}|*.iso;*.wim;install.esd|{1} (*.iso)|*.iso|{2} (*.wim)|*.wim|{3} (install.wim/esd)|install.wim;install.esd' -f (T 'fltAll'), (T 'fltIso'), (T 'fltPeWim'), (T 'fltWim'))
    }
    if ($dlg.ShowDialog($Form) -ne 'OK') { return }
    Open-Image $dlg.FileName
}

# the Explorer style folder dialog; the old FolderBrowserDialog only when it cannot be made.
# It opens where the last folder was picked.
function Select-Folder([string]$Title, $Owner) {
    try {
        $r = [W10SD.FolderPicker]::Show($Owner, $Title, [string]$App.LastFolder)
    } catch {
        $f = New-Object System.Windows.Forms.FolderBrowserDialog -Property @{ Description = $Title; ShowNewFolderButton = $false; SelectedPath = [string]$App.LastFolder }
        $r = $null
        if ($f.ShowDialog($Owner) -eq 'OK') { $r = $f.SelectedPath }
        $f.Dispose()
    }
    if ($r) { $App.LastFolder = Split-Path $r -Parent; if (-not $App.LastFolder) { $App.LastFolder = $r } }
    return $r
}

# an extracted ISO as the source: the folder that holds \sources (Windows) or \bootmgr / \efi (WinPE)
function Select-ImageFolder {
    $p = Select-Folder (T 'pickFolder') $Form
    if ($p) { Open-Image $p }
}

# an ISO, a standalone WinPE .wim, install.wim / install.esd (its \sources folder's parent is the source) or a folder (an extracted ISO)
function Open-Image([string]$file) {
    if ($App.Busy) { return }
    $isDir = Test-Path -LiteralPath $file -PathType Container
    $ext = [IO.Path]::GetExtension($file)
    $fn  = [IO.Path]::GetFileName($file)
    if (-not $isDir -and $ext -notin '.iso', '.wim' -and $fn -ine 'install.esd') {
        [void](Show-Msg (T 'errDropType') 'error'); return
    }
    if ($tgEmpty.Checked) { $tgEmpty.Checked = $false }
    $App.Scan = $null; $App.XpMainName = $null; $App.IsWim = $false
    if ($isDir) {
        $App.IsIso = $false
        # a drive root keeps its backslash ("E:\"), a folder loses it
        if ($file -match '^[A-Za-z]:\\?$') { $App.ImagePath = $file.Substring(0, 2) + '\' } else { $App.ImagePath = $file.TrimEnd('\') }
        $fldImage.Text = $App.ImagePath
    } elseif ($ext -ieq '.iso') {
        $App.IsIso = $true; $App.ImagePath = $file
        $fldImage.Text = $fn
    } elseif ($fn -in 'install.wim', 'install.esd' -and (Split-Path (Split-Path $file -Parent) -Leaf) -ieq 'sources') {
        $App.IsIso = $false; $App.ImagePath = Split-Path (Split-Path $file -Parent) -Parent
        $fldImage.Text = $App.ImagePath
    } elseif ($fn -ieq 'install.esd') {
        $App.IsIso = $false; $App.ImagePath = Split-Path (Split-Path $file -Parent) -Parent
        $fldImage.Text = $App.ImagePath
    } else {
        $App.IsIso = $false; $App.IsWim = $true; $App.ImagePath = $file
        $fldImage.Text = $fn
    }
    $ToolTip.SetToolTip($fldImage.Box, $file)
    $lblInfo.Text = T 'stScan'
    Set-Busy $true
    Start-Worker $WorkerScan @{ ImagePath = $App.ImagePath; IsIso = $App.IsIso; IsWim = $App.IsWim } $OnScanDone
}

$OnScanDone = {
    Set-Busy $false
    $bar.Value = 0
    if ($sync.Result -eq 'ok') {
        $sc = $sync.Scan
        $App.Scan = $sc
        $lbl = ($sc.Label -replace '[^\w\-\. ]', '').Trim()
        if (-not $lbl) { $lbl = 'WINDOWS' }
        $fldLabel.Text = $lbl
        if ($sc.Arch -eq 'arm64') { $segScheme.SelectedIndex = 1 }
        elseif ($sc.IsWim) {
            if ($sc.HasBcdBios -and -not $sc.HasBcdUefi) { $segScheme.SelectedIndex = 0 }
            elseif ($sc.HasBcdUefi -and -not $sc.HasBcdBios) { $segScheme.SelectedIndex = 1 }
        }
        Write-Log (T 'logImage' $App.ImagePath $sc.Kind $sc.Label $sc.Editions.Count $sc.Arch $sc.Version)
        foreach ($ed in $sc.Editions) { Write-Log ('  [{0}] {1} ({2})' -f $ed.Index, $ed.Name, (Format-Size $ed.Size)) }
        Update-ImageInfo
        Set-Status (T 'scanOk' ([IO.Path]::GetFileName($App.ImagePath))) ([W10SD.Theme]::Ok)
        Show-Idle
    } else {
        $App.Scan = $null; $App.ImagePath = $null
        Update-ImageInfo
        Set-Status (T 'stFailed') ([W10SD.Theme]::Danger)
        [void](Show-Msg ([string]$sync.Error) 'error')
    }
    Update-Rules
    if ($App.CloseAfter) { $Form.Close() }
}

#region ---------------------------------------------------------------- USB -> ISO
# \WinBoot\WinBoot.id of a disk (written by WinBoot Studio as the last step of preparing it), checked against the disk:
# Ok = $true and Id, or Ok = $false and Err (the reason)
function Read-WbsId([int]$Disk, [string]$WtgKey = 'errIsoWtg', [string]$ChgKey = 'errIsoChanged') {
    $r = [pscustomobject]@{ Ok = $false; Err = (T 'errIsoNotWbs'); Id = $null; Root = $null; Dir = $null }
    $parts = @(Get-Partition -DiskNumber $Disk -ErrorAction SilentlyContinue)
    $id = $null; $host_ = $null
    foreach ($p in $parts) {
        if ([int]$p.DriveLetter -eq 0) { continue }
        $f = "$($p.DriveLetter):\WinBoot\WinBoot.id"
        if (-not (Test-Path -LiteralPath $f)) { continue }
        $id = @{}
        try {
            foreach ($l in [IO.File]::ReadAllLines($f, [Text.Encoding]::UTF8)) {
                $k = $l.IndexOf('='); if ($k -gt 0) { $id[$l.Substring(0, $k).Trim()] = $l.Substring($k + 1).Trim() }
            }
        } catch { $id = $null; continue }
        $host_ = $p; $r.Dir = "$($p.DriveLetter):\WinBoot"; break
    }
    if (-not $id -or -not $id.Mode -or -not $id.MainOffset) { return $r }
    if ($id.Mode -eq 'wtg') { $r.Err = T $WtgKey; return $r }
    $dk = Get-Disk -Number $Disk
    $did = '{0:X8}' -f [uint32]$dk.Signature
    if ([string]$dk.PartitionStyle -eq 'GPT') { $did = ([string]$dk.Guid).Trim('{}').ToUpperInvariant() }
    $offs = @($parts | ForEach-Object { [string]$_.Offset })
    if ($id.Disk -ne $did -or [string]$host_.Offset -ne $id.MainOffset -or ($id.BootOffset -and $offs -notcontains $id.BootOffset)) {
        $r.Err = T $ChgKey; return $r
    }
    $r.Ok = $true; $r.Err = $null; $r.Id = $id; $r.Root = "$($host_.DriveLetter):"
    return $r
}

# the boot menu wait and default entry of a drive (its UEFI store, else its BIOS one), $null when no store can be read
# (e.g. the boot partition has no drive letter)
function Get-DriveBcdInfo([int]$Disk) {
    $stores = @()
    foreach ($p in @(Get-Partition -DiskNumber $Disk -ErrorAction SilentlyContinue)) {
        if ([int]$p.DriveLetter -eq 0) { continue }
        $root = "$($p.DriveLetter):"
        if (Test-Path -LiteralPath "$root\efi\microsoft\boot\bcd" -PathType Leaf) { $stores += "$root\efi\microsoft\boot\bcd" }
        $b = $null; try { $b = Find-BiosBcd $root } catch {}
        if ($b) { $stores += "$root\$b" }
    }
    foreach ($s in $stores) {
        $out = (& "$env:windir\System32\bcdedit.exe" /store $s /enum '{bootmgr}' /v 2>&1 | Out-String)
        $ok = $LASTEXITCODE -eq 0
        Remove-Item "$s.*" -Force -ErrorAction SilentlyContinue
        if (-not $ok) { continue }
        $r = [pscustomobject]@{ Timeout = $null; Default = $null }
        if ($out -match '(?m)^timeout\s+(\d+)') { $r.Timeout = [int]$Matches[1] }
        if ($out -match '(?m)^default\s+(\{[^}]+\})') { $r.Default = $Matches[1].ToLowerInvariant() }
        return $r
    }
    return $null
}

function Show-IsoDialog {
    $d = New-Dialog (T 'isoTitle') (T 'isoSub') 640 360
    $capDev = New-Caption $d 24 80 592; $capDev.Text = T 'isoDevice'
    $dd = New-Ctl 'DropField' $d 24 100 592 34
    $info = New-Text $d 24 142 592 64 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
    $capOut = New-Caption $d 24 214 592; $capOut.Text = T 'isoOut'
    $fOut = New-Ctl 'Field' $d 24 234 464 34
    $br = New-Ctl 'FlatButton' $d 496 234 120 34; $br.Text = T 'btnBrowse'
    $ok = New-Ctl 'FlatButton' $d 476 298 140 38; $ok.Text = T 'btnIsoCreate'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d 328 298 140 38; $cn.Text = T 'btnCancelDlg'
    $ctx = @{ d = $d; r = $null; chk = $null; auto = $true }

    $check = {
        # the save place can be chosen only for a drive an ISO can be made from
        $ctx.chk = $null; $ok.Enabled = $false; $br.Enabled = $false; $fOut.Enabled = $false
        $i = $dd.SelectedIndex
        if ($i -lt 0 -or $i -ge $App.Devices.Count) { $info.Text = ''; return }
        $d.Cursor = 'WaitCursor'
        try { $c = Read-WbsId $App.Devices[$i].Number } catch { $c = [pscustomobject]@{ Ok = $false; Err = $_.Exception.Message; Id = $null } }
        $d.Cursor = 'Default'
        if (-not $c.Ok) { $info.ForeColor = [W10SD.Theme]::Danger; $info.Text = $c.Err; return }
        $id = $c.Id
        $mode = T 'isoModeWinpe'; if ($id.Mode -eq 'setup') { $mode = T 'isoModeSetup' }
        $lay = @{ dual = (T 'layDual'); uefintfs = (T 'layUefi') }[[string]$id.Layout]; if (-not $lay) { $lay = [string]$id.Layout }
        $content = [string]$id.Image; if ($id.Extras) { $content += '  +  ' + $id.Extras }
        $info.ForeColor = [W10SD.Theme]::Dim
        $when = [string]$id.Created; $dt = [datetime]::MinValue
        if ([datetime]::TryParseExact($when, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$dt)) { $when = $dt.ToString('g') }
        $info.Text = (T 'isoInfo' $id.Version $when) + "`n" + "$mode  ·  $lay" + "`n" + $content
        $ctx.chk = $c; $ok.Enabled = $true; $br.Enabled = $true; $fOut.Enabled = $true
        if ($ctx.auto) {
            $nm = ([string]$id.Label -replace '[\\/:*?"<>|]', '').Trim(); if (-not $nm) { $nm = 'WinBoot' }
            $fOut.Text = Join-Path ([Environment]::GetFolderPath('Desktop')) "$nm.iso"
        }
    }
    $sel = [math]::Max(0, $dropDevice.SelectedIndex)
    $dd.Placeholder = T 'devNoneItem'
    $dd.SetItems([string[]]@($App.Devices | ForEach-Object { $_.Display }), $sel)
    $dd.add_Changed({ & $check })
    $fOut.Box.add_TextChanged({ if ($fOut.Box.Focused) { $ctx.auto = $false } })
    $br.Add_Click({
        $f = New-Object System.Windows.Forms.SaveFileDialog -Property @{ Filter = 'ISO (*.iso)|*.iso'; OverwritePrompt = $false }
        $t = $fOut.Text.Trim()
        if ($t) { try { $f.InitialDirectory = [IO.Path]::GetDirectoryName($t); $f.FileName = [IO.Path]::GetFileName($t) } catch {} }
        if ($f.ShowDialog($d) -eq 'OK') { $fOut.Text = $f.FileName; $ctx.auto = $false }
        $f.Dispose()
    })
    $ok.Add_Click({
        $c = $ctx.chk; if (-not $c) { return }
        $out = $fOut.Text.Trim().Trim('"')
        if (-not $out) { [void](Show-Msg (T 'errIsoNoOut') 'error'); return }
        if ($out -notmatch '\.iso$') { $out += '.iso' }
        try { $out = [IO.Path]::GetFullPath($out) } catch { [void](Show-Msg (T 'errIsoNoOut') 'error'); return }
        if (-not (Test-Path -LiteralPath ([IO.Path]::GetDirectoryName($out)) -PathType Container)) { [void](Show-Msg (T 'errIsoNoOut') 'error'); return }
        $dev = $App.Devices[$dd.SelectedIndex]
        $q = [IO.Path]::GetPathRoot($out).TrimEnd('\')
        if ($q -cmatch '^[A-Za-z]:$') {
            try { if ((Get-Partition -DriveLetter $q[0] -ErrorAction Stop).DiskNumber -eq $dev.Number) { [void](Show-Msg (T 'errIsoSameDisk') 'error'); return } } catch {}
        }
        if ((Test-Path -LiteralPath $out) -and (Show-Msg (T 'isoOverwrite' $out) 'warn' 'YesNo') -ne 'Yes') { return }
        $ctx.r = @{ Disk = $dev.Number; Display = $dev.Display; BootOffset = [string]$c.Id.BootOffset; MainOffset = [string]$c.Id.MainOffset
                    Label = [string]$c.Id.Label; Id = $c.Id; Out = $out }
        $d.Close()
    })
    $cn.Add_Click({ $d.Close() })
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $d.Close() } })
    $d.Add_Shown({ & $check })
    [void]$d.ShowDialog($Form)
    $d.Dispose()
    return $ctx.r
}

function Start-IsoCreate {
    if ($App.Busy) { return }
    $r = Show-IsoDialog
    if (-not $r) { return }
    Write-Log '------------------------------------------------------------'
    Write-Log (T 'logIsoStart' $r.Display $r.Out)
    Set-Busy $true
    Set-Status (T 'stIsoRead')
    Start-Worker $WorkerIso $r $OnProcessDone
}
#endregion

#region ---------------------------------------------------------------- Add / remove ISOs on a prepared drive
function Show-ManageDialog {
    $max = 8
    $d = New-Dialog (T 'mgTitle') (T 'mgSub') 700 738
    $capDev = New-Caption $d 24 80 652; $capDev.Text = T 'isoDevice'
    $dd = New-Ctl 'DropField' $d 24 100 652 34
    $info = New-Text $d 24 140 652 38 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
    $card = New-Ctl 'Card' $d 20 186 660 372
    $cap = New-Caption $card 18 14 624; $cap.Text = T 'mgList'
    # list: the ISOs in boot menu order, those on the drive (Have = $true) and new ones; fixed: the first ones are ISOs
    # put on with v2 (no record, so their menu entries are not known): they can not be moved
    $ctx = @{ d = $d; dd = $dd; info = $info; max = $max; ok = $false; r = $null; chk = $null; fixed = 0; orig = ''
              list = [System.Collections.Generic.List[object]]::new(); rows = @(); bcd = $null; defKey = $null; defSel = $null
              defKeys = @() }
    # one row: an ISO on the drive (its name; X marks it to be taken off, undo takes that back) or a new one (name,
    # entries, X takes it out of the list); up / down for both
    for ($i = 0; $i -lt $max; $i++) {
        $y = 76 + $i * 36
        $tg = New-Text $card 18 ($y + 7) 388 20 ([W10SD.Theme]::Body) ([W10SD.Theme]::Text); $tg.AutoEllipsis = $true
        $f = New-Ctl 'Field' $card 18 $y 260 32; $f.MaxLength = 60
        $inf = New-Text $card 286 ($y + 7) 120 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim); $inf.AutoEllipsis = $true
        $up = New-Ctl 'FlatButton' $card 412 $y 32 32; $up.Font = [W10SD.Theme]::IconSmall; $up.Text = [string][char]0xE70E; $up.Tag = $i
        $dn = New-Ctl 'FlatButton' $card 448 $y 32 32; $dn.Font = [W10SD.Theme]::IconSmall; $dn.Text = [string][char]0xE70D; $dn.Tag = $i
        $pk = New-Ctl 'FlatButton' $card 486 $y 116 32; $pk.Font = [W10SD.Theme]::Small; $pk.Tag = $i
        $rm = New-Ctl 'FlatButton' $card 608 $y 34 32; $rm.Font = [W10SD.Theme]::Icon; $rm.Text = [string][char]0xE711; $rm.Tag = $i
        $ctx.rows += , @{ tg = $tg; f = $f; i = $inf; up = $up; dn = $dn; pk = $pk; rm = $rm }
    }
    # the main image: always on the drive and first in the boot menu (no X, no up / down)
    $ctx.main = New-Text $card 18 49 624 20 ([W10SD.Theme]::Body) ([W10SD.Theme]::Dim); $ctx.main.AutoEllipsis = $true; $ctx.main.Visible = $false
    $ctx.none = New-Text $card 18 84 624 20 ([W10SD.Theme]::Body) ([W10SD.Theme]::Dim); $ctx.none.Text = T 'mgNone'
    # default entry and wait of the boot menu (what the drive has now; empty when it could not be read = stays as it is)
    $capDef = New-Caption $d 24 570 380; $capDef.Text = T 'xpDefault'
    $capTo = New-Caption $d 414 570 266; $capTo.Text = T 'xpTimeout'
    $ctx.def = New-Ctl 'DropField' $d 24 590 380 34
    $ctx.to = New-Ctl 'Field' $d 414 590 60 34; $ctx.to.MaxLength = 3
    $px = 482
    foreach ($v in 5, 10, 30, 60) {
        $pb = New-Ctl 'FlatButton' $d $px 590 42 34; $pb.Text = [string]$v; $pb.Tag = $v
        $pb.Add_Click({ param($o, $e) $ctx.to.Text = [string]$o.Tag }.GetNewClosure())
        $px += 48
    }
    $ctx.by = New-Ctl 'Toggle' $d 20 638 660 26; $ctx.by.Text = T 'mgBypass'; $ctx.by.Checked = [bool]$App.UX.Req
    $add = New-Ctl 'FlatButton' $d 20 680 180 38; $add.Text = T 'xpAdd'
    $addDir = New-Ctl 'FlatButton' $d 208 680 180 38; $addDir.Text = T 'xpAddDir'
    $ok = New-Ctl 'FlatButton' $d 560 680 120 38; $ok.Text = T 'btnMgApply'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d 432 680 120 38; $cn.Text = T 'btnCancelDlg'
    $ctx.add = $add; $ctx.addDir = $addDir; $ctx.okb = $ok

    $ctx.save = {
        for ($i = 0; $i -lt $ctx.list.Count -and $i -lt $ctx.max; $i++) {
            $e = $ctx.list[$i]
            if (-not $e.Have -or ($e.Man -and $e.On)) { $e.Name = $ctx.rows[$i].f.Text }
        }
    }.GetNewClosure()
    $ctx.show = {
        $n = $ctx.list.Count
        for ($i = 0; $i -lt $ctx.max; $i++) {
            $r = $ctx.rows[$i]
            $on = $i -lt $n; $e = $null; if ($on) { $e = $ctx.list[$i] }
            $isHave = $on -and [bool]$e.Have; $isNew = $on -and -not $e.Have
            # an ISO with a record: its name can be changed (the field), the source file next to it
            $isMan = $isHave -and [bool]$e.Man
            $r.tg.Visible = $isHave -and -not $isMan
            $r.f.Visible = $isNew -or $isMan; $r.i.Visible = $r.f.Visible; $r.pk.Visible = $isNew
            # X for a new ISO and for one on the drive with a record; undo for one marked to be taken off
            $r.rm.Visible = $isNew -or ($isHave -and [bool]$e.Man)
            $r.rm.Text = [string][char]0xE711
            $r.up.Visible = $on; $r.dn.Visible = $on
            $r.up.Enabled = $i -gt $ctx.fixed; $r.dn.Enabled = $i -ge $ctx.fixed -and $i -lt $n - 1
            $r.i.ForeColor = [W10SD.Theme]::Dim; $r.f.Enabled = $true
            if ($isHave) {
                $h = $e
                if (-not $h.Man) { $r.tg.Text = T 'mgOld' $h.Name; $r.tg.ForeColor = [W10SD.Theme]::Dim }
                else {
                    $r.f.Text = $h.Name; $r.i.Text = $h.Source
                    if (-not $h.On) {
                        $r.f.Text = $h.Orig; $r.f.Enabled = $false
                        $r.i.Text = T 'mgRemoving'; $r.i.ForeColor = [W10SD.Theme]::Danger
                        $r.rm.Text = [string][char]0xE7A7
                    }
                }
            }
            if ($isNew) {
                $x = $e
                $r.f.Text = $x.Name
                $r.i.Text = '{0}  ·  {1}' -f $x.Arch, (Format-Size $x.Total)
                $all = @($x.Entries).Count + @($x.Tools | Where-Object { $_ }).Count
                $sel = @(Get-XpChosen $x 'Entries' 'e').Count + @(Get-XpChosen $x 'Tools' 't').Count
                $r.pk.Text = T 'xpPick' $sel $all
            }
        }
        $live = [bool]$ctx.chk
        $ctx.none.Visible = $live -and $n -eq 0
        $ctx.add.Enabled = $live -and $n -lt $ctx.max
        $ctx.addDir.Enabled = $ctx.add.Enabled
        $ctx.okb.Enabled = $live
        $ctx.by.Enabled = $live
        $ctx.to.Enabled = $live
        & $ctx.fillDef
        if ($ctx.d.IsHandleCreated) { [W10SD.FileDrop]::Enable($ctx.d) }
    }.GetNewClosure()

    # the default entry list: "stays as it is" when the drive's default could not be read, the main image, then the ISOs
    # with a record that stay and the new ones (keys as in Order)
    $ctx.fillDef = {
        $keys = @(); $names = @()
        if (-not $ctx.defKey) { $keys += 'keep'; $names += T 'mgKeep' }
        $keys += 'main'; $names += T 'xpDefMain'
        $k = 0
        foreach ($e in $ctx.list) {
            if ($e.Have) { if ($e.Man -and $e.On) { $keys += 'f:' + $e.File; $names += $e.Name } }
            else { $keys += "n:$k"; $k++; $nm = $e.Name; if (-not $nm) { $nm = [IO.Path]::GetFileName($e.Path) }; $names += $nm }
        }
        $want = $ctx.defSel; if (-not $want) { $want = $ctx.defKey }
        $sel = [array]::IndexOf([string[]]$keys, [string]$want); if ($sel -lt 0) { $sel = 0 }
        $ctx.defKeys = $keys
        $ctx.def.SetItems([string[]]$names, $sel)
        $ctx.def.Enabled = [bool]$ctx.chk
    }.GetNewClosure()
    $ctx.def.add_Changed({
        & $ctx.save
        $i = $ctx.def.SelectedIndex
        if ($i -ge 0 -and $i -lt @($ctx.defKeys).Count) { $ctx.defSel = $ctx.defKeys[$i] }
    }.GetNewClosure())

    # the drive: made by WinBoot Studio, not Windows To Go; its extra ISOs from the records (extras) and, for
    # ISOs put on with v2 (no record, can not be taken off), from WinBoot.id
    $ctx.check = {
        # the new ISOs stay when another drive is chosen
        $news = @($ctx.list | Where-Object { -not $_.Have })
        $ctx.chk = $null; $ctx.list.Clear(); $ctx.fixed = 0; $ctx.orig = ''; $ctx.info.ForeColor = [W10SD.Theme]::Dim
        $ctx.bcd = $null; $ctx.defKey = $null; $ctx.defSel = $null; $ctx.to.Text = ''
        $i = $ctx.dd.SelectedIndex
        if ($i -ge 0 -and $i -lt $App.Devices.Count) {
            $ctx.d.Cursor = 'WaitCursor'
            try { $c = Read-WbsId $App.Devices[$i].Number 'errMgWtg' 'errMgChanged' } catch { $c = [pscustomobject]@{ Ok = $false; Err = $_.Exception.Message; Id = $null } }
            $ctx.d.Cursor = 'Default'
            if (-not $c.Ok) { $ctx.info.ForeColor = [W10SD.Theme]::Danger; $ctx.info.Text = $c.Err }
            else {
                $id = $c.Id
                $mans = @(foreach ($f in @(Get-ChildItem -LiteralPath "$($c.Dir)\extras" -Filter '*.lst' -File -Force -ErrorAction SilentlyContinue)) {
                    try { Read-XpManifest $f.FullName } catch {}
                }) | Sort-Object Order, Added
                $old = New-Object System.Collections.Generic.List[string]
                foreach ($n in @(([string]$id.Extras) -split ';\s*' | Where-Object { $_.Trim() })) { $old.Add($n.Trim()) }
                foreach ($m in $mans) { $k = $old.IndexOf(([string]$m.Name).Replace(';', ',')); if ($k -ge 0) { $old.RemoveAt($k) } }
                foreach ($n in $old) { $ctx.list.Add([pscustomobject]@{ Have = $true; Man = $false; Name = $n; Source = ''; File = $null; On = $true }) }
                $ctx.fixed = $old.Count
                foreach ($m in $mans) {
                    $ctx.list.Add([pscustomobject]@{ Have = $true; Man = $true; Name = $m.Name; Orig = $m.Name; Source = $m.Source
                                                     File = [IO.Path]::GetFileName($m.Path); On = $true; Ids = @($m.Bcd | ForEach-Object { ([string]$_.Id).ToLowerInvariant() }) })
                }
                # the boot menu's wait and default entry now (the main image when it is none of the ISOs with a record)
                try { $ctx.bcd = Get-DriveBcdInfo $App.Devices[$i].Number } catch { $ctx.bcd = $null }
                if ($ctx.bcd) {
                    if ($null -ne $ctx.bcd.Timeout) { $ctx.to.Text = [string]$ctx.bcd.Timeout }
                    if ($ctx.bcd.Default) {
                        $ctx.defKey = 'main'
                        foreach ($e in $ctx.list) { if ($e.Man -and @($e.Ids) -contains $ctx.bcd.Default) { $ctx.defKey = 'f:' + $e.File } }
                    }
                }
                $ctx.orig = (@($mans | ForEach-Object { [IO.Path]::GetFileName($_.Path) }) -join '|')
                $mode = T 'isoModeWinpe'; if ($id.Mode -eq 'setup') { $mode = T 'isoModeSetup' }
                $lay = @{ dual = (T 'layDual'); uefintfs = (T 'layUefi') }[[string]$id.Layout]; if (-not $lay) { $lay = [string]$id.Layout }
                $when = [string]$id.Created; $dt = [datetime]::MinValue
                if ([datetime]::TryParseExact($when, 'yyyy-MM-dd HH:mm', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$dt)) { $when = $dt.ToString('g') }
                $ctx.info.Text = (T 'isoInfo' $id.Version $when) + "`n" + "$mode  ·  $lay"
                # the main image's row: its file name (WinBoot.id Image=), its kind and architecture (Arch=, since 3.0)
                $img = [string]$id.Image; if (-not $img) { $img = [string]$id.Label }
                $mt = @($img, $mode, [string]$id.Arch) | Where-Object { $_ }
                $ctx.main.Text = T 'mgMain' ($mt -join '  ·  ')
                $ctx.chk = $c; $ctx.old = @($old)
            }
        } else { $ctx.info.Text = '' }
        $ctx.main.Visible = [bool]$ctx.chk
        # the new ISOs after the drive's ones; those over the free rows are dropped
        foreach ($x in $news) { if ($ctx.list.Count -lt $ctx.max) { $ctx.list.Add($x) } }
        & $ctx.show
    }.GetNewClosure()

    $ctx.addPaths = {
        param($paths)
        if (-not $ctx.chk) { return }
        & $ctx.save
        $have = @($ctx.list | Where-Object { -not $_.Have } | ForEach-Object { $_.Path })
        foreach ($x in @(Add-XpSources $paths $have $ctx.d ($ctx.max - $ctx.list.Count) $ctx.max)) { $ctx.list.Add($x) }
        & $ctx.show
    }.GetNewClosure()
    # a row and its neighbour change places (= their order in the boot menu)
    $ctx.swap = {
        param([int]$a, [int]$b)
        if ($a -lt $ctx.fixed -or $b -lt $ctx.fixed -or $a -ge $ctx.list.Count -or $b -ge $ctx.list.Count) { return }
        & $ctx.save
        $t = $ctx.list[$a]; $ctx.list[$a] = $ctx.list[$b]; $ctx.list[$b] = $t
        & $ctx.show
    }.GetNewClosure()
    foreach ($r in $ctx.rows) {
        $r.up.Add_Click({ param($o, $e) & $ctx.swap ([int]$o.Tag) ([int]$o.Tag - 1) }.GetNewClosure())
        $r.dn.Add_Click({ param($o, $e) & $ctx.swap ([int]$o.Tag) ([int]$o.Tag + 1) }.GetNewClosure())
        $r.rm.Add_Click({
            param($o, $e)
            & $ctx.save
            $x = $ctx.list[[int]$o.Tag]
            # one on the drive is only marked (taken off when Apply is pressed); a new one leaves the list
            if ($x.Have) { $x.On = -not $x.On } else { $ctx.list.RemoveAt([int]$o.Tag) }
            & $ctx.show
        }.GetNewClosure())
        $r.pk.Add_Click({
            param($o, $e)
            & $ctx.save
            $x = $ctx.list[[int]$o.Tag]
            $off = Show-XpPickDialog $x $ctx.d
            if ($off -is [array]) { $x | Add-Member -NotePropertyName Off -NotePropertyValue ([string[]]$off) -Force }
            & $ctx.show
        }.GetNewClosure())
    }
    $add.Add_Click({
        $f = New-Object System.Windows.Forms.OpenFileDialog -Property @{ Title = (T 'xpAdd'); Filter = ('{0} (*.iso;*.wim)|*.iso;*.wim|{1} (*.iso)|*.iso|{2} (*.wim)|*.wim' -f (T 'fltPe'), (T 'fltIso'), (T 'fltPeWim')); Multiselect = $true }
        if ($f.ShowDialog($ctx.d) -eq 'OK') { & $ctx.addPaths $f.FileNames }
    }.GetNewClosure())
    $addDir.Add_Click({
        $p = Select-Folder (T 'xpPickDir') $ctx.d
        if ($p) { & $ctx.addPaths @($p) }
    }.GetNewClosure())
    $dd.add_Changed({ & $ctx.check }.GetNewClosure())
    $ok.Add_Click({
        & $ctx.save
        $c = $ctx.chk; if (-not $c) { return }
        $err = { param($t) [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), [string]$t, [string[]]@((T 'btnOK')), 0, 2, 0) }
        $rm = @($ctx.list | Where-Object { $_.Have -and $_.Man -and -not $_.On })
        $items = @($ctx.list | Where-Object { -not $_.Have })
        # the wanted order of the ISOs with a record that stay and of the new ones
        $order = @(); $k = 0
        foreach ($e in $ctx.list) {
            if ($e.Have) { if ($e.Man -and $e.On) { $order += 'f:' + $e.File } } else { $order += "n:$k"; $k++ }
        }
        $moved = (@($ctx.list | Where-Object { $_.Have -and $_.Man } | ForEach-Object { $_.File }) -join '|') -ne $ctx.orig
        # new names of ISOs on the drive
        $ren = @()
        foreach ($e in @($ctx.list | Where-Object { $_.Have -and $_.Man -and $_.On })) {
            $e.Name = Get-XpCleanName $e.Name
            if (-not $e.Name) { & $err (T 'errXpName'); & $ctx.show; return }
            if ($e.Name -cne $e.Orig) { $ren += @{ File = $e.File; Name = $e.Name } }
        }
        # wait and default entry: sent only when changed
        $tv = -1; $tt = $ctx.to.Text.Trim(); $tmo = $null
        if ($tt) {
            if (-not [int]::TryParse($tt, [ref]$tv) -or $tv -lt 0 -or $tv -gt 999) { & $err (T 'errXpTimeout'); return }
            if (-not $ctx.bcd -or $tv -ne $ctx.bcd.Timeout) { $tmo = $tv }
        }
        $dk = $null; $di = $ctx.def.SelectedIndex
        if ($di -ge 0 -and $di -lt @($ctx.defKeys).Count) { $dk = $ctx.defKeys[$di] }
        if ($dk -eq 'keep' -or $dk -eq $ctx.defKey) { $dk = $null }
        if (-not $rm.Count -and -not $items.Count -and -not $moved -and -not $ren.Count -and $null -eq $tmo -and -not $dk) { & $err (T 'errMgNothing'); return }
        foreach ($x in $items) {
            $x.Name = Get-XpCleanName $x.Name
            if (-not $x.Name) { & $err (T 'errXpName'); & $ctx.show; return }
            if (-not @(Get-XpChosen $x 'Entries' 'e').Count -and -not @(Get-XpChosen $x 'Tools' 't').Count) { & $err (T 'errXpNone' $x.Name); & $ctx.show; return }
            if (-not (Test-Path -LiteralPath $x.Path)) { & $err (T 'errXpGone' $x.Path); return }
        }
        $dev = $App.Devices[$ctx.dd.SelectedIndex]
        # the new ISOs are read while the drive is written: none of them may be on it
        foreach ($x in $items) {
            try {
                $q = [IO.Path]::GetPathRoot($x.Path).TrimEnd('\')
                if ($q -cmatch '^[A-Za-z]:$' -and (Get-Partition -DriveLetter $q[0] -ErrorAction Stop).DiskNumber -eq $dev.Number) { & $err (T 'errSameDisk'); return }
            } catch {}
        }
        if ($rm.Count) {
            $list = ($rm | ForEach-Object { '    • ' + $_.Name }) -join "`n"
            $a = [W10SD.Dialogs]::Msg($ctx.d, (T 'warnTitle'), (T 'warnMgRemove' $list), [string[]]@((T 'btnYes'), (T 'btnNo')), 0, 1, 1)
            if ($a -ne 0) { return }
        }
        $add = @(ConvertTo-XpParams $items $null)
        Set-XpMenuNames $add @($ctx.list | Where-Object { $_.Have -and $_.On } | ForEach-Object { $_.Name })
        $names = @(@($rm | ForEach-Object { '-' + $_.Name }) + @($add | ForEach-Object { '+' + $_.Name }))
        foreach ($q in $ren) { $o = @($ctx.list | Where-Object { $_.File -eq $q.File })[0]; $names += '{0} > {1}' -f $o.Orig, $q.Name }
        if ($dk) { $names += (T 'mgLogDef') + ' ' + $ctx.def.SelectedText }
        if ($null -ne $tmo) { $names += (T 'mgLogWait') + " $tmo" }
        if ($moved -or $items.Count) {
            $names += [string][char]0x2195 + ' ' + (@($ctx.list | Where-Object { -not $_.Have -or ($_.Man -and $_.On) } | ForEach-Object { $_.Name }) -join ' > ')
        }
        $ctx.r = @{ Disk = $dev.Number; Display = $dev.Display; BootOffset = [string]$c.Id.BootOffset; MainOffset = [string]$c.Id.MainOffset
                    Layout = [string]$c.Id.Layout; Mode = [string]$c.Id.Mode; Remove = [string[]]@($rm | ForEach-Object { $_.File })
                    Add = $add; Order = [string[]]$order; Bypass = $ctx.by.Checked; Old = [string[]]@($ctx.old)
                    Rename = @($ren); Default = $dk; Timeout = $tmo; Names = $names }
        $ctx.d.Close()
    }.GetNewClosure())
    $cn.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    $dd.Placeholder = T 'devNoneItem'
    $dd.SetItems([string[]]@($App.Devices | ForEach-Object { $_.Display }), [math]::Max(0, $dropDevice.SelectedIndex))
    $d.Add_Shown({ & $ctx.check; [W10SD.FileDrop]::Enable($ctx.d) }.GetNewClosure())
    & $ctx.show
    $App.DropTo = @{ Form = $d; Add = $ctx.addPaths }
    try { [void]$d.ShowDialog($Form) } finally { $App.DropTo = $null }
    $d.Dispose()
    return $ctx.r
}

function Start-Manage {
    if ($App.Busy) { return }
    $r = Show-ManageDialog
    if (-not $r) { return }
    Write-Log '------------------------------------------------------------'
    Write-Log (T 'logMgStart' $r.Display (@($r.Names) -join ', '))
    Set-Busy $true
    Set-Status (T 'stIsoRead')
    Start-Worker $WorkerManage $r $OnProcessDone
}
#endregion

#region ---------------------------------------------------------------- Back to a normal drive
function Show-RestoreDialog {
    $d = New-Dialog (T 'rsTitle') (T 'rsSub') 600 328
    $capDev = New-Caption $d 24 80 552; $capDev.Text = T 'lblDevice'
    $dd = New-Ctl 'DropField' $d 24 100 552 34
    $info = New-Text $d 24 140 552 40 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
    $capRsFs = New-Caption $d 24 192 268; $capRsFs.Text = T 'rsFs'
    $capLb = New-Caption $d 308 192 268; $capLb.Text = T 'lblLabel'
    $seg = New-Ctl 'Segmented' $d 24 212 268 34; $seg.SetOptions([string[]]@('FAT32', 'exFAT', 'NTFS'))
    $fl = New-Ctl 'Field' $d 308 212 268 34; $fl.MaxLength = 32; $fl.Text = 'USB'
    $ok = New-Ctl 'FlatButton' $d 456 270 120 38; $ok.Text = T 'btnRsStart'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d 328 270 120 38; $cn.Text = T 'btnCancelDlg'
    $ctx = @{ d = $d; dd = $dd; info = $info; seg = $seg; fl = $fl; r = $null }
    $ctx.check = {
        $i = $ctx.dd.SelectedIndex
        if ($i -lt 0 -or $i -ge $App.Devices.Count) { $ctx.info.Text = ''; return }
        $dv = $App.Devices[$i]
        $t = T 'rsOther'
        # any WinBoot.id (also of a Windows To Go drive or one changed afterwards)
        try { $c = Read-WbsId $dv.Number; if ($c.Ok -or $c.Err -ne (T 'errIsoNotWbs')) { $t = T 'rsWbs' } } catch {}
        $p = T 'noParts'; if ($dv.Parts.Count) { $p = $dv.Parts -join '  ·  ' }
        $ctx.info.Text = $t + "`n" + (T 'lblParts') + ' ' + $p
        # FAT32 is offered first up to 32 GB; over that it is written by WinBoot Studio (files up to 4 GB)
        if ($dv.Size -le 32GB) { $ctx.seg.SelectedIndex = 0 } else { $ctx.seg.SelectedIndex = 1 }
    }.GetNewClosure()
    $dd.add_Changed({ & $ctx.check }.GetNewClosure())
    $ok.Add_Click({
        $i = $ctx.dd.SelectedIndex
        if ($i -lt 0 -or $i -ge $App.Devices.Count) { return }
        $dv = $App.Devices[$i]
        $fs = @('FAT32', 'exFAT', 'NTFS')[$ctx.seg.SelectedIndex]
        # FAT32 up to 2 TB (2^32 sectors of 512 bytes); over 32 GB one more word on the 4 GB file limit
        if ($fs -eq 'FAT32' -and $dv.Size -ge 2TB) { [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), (T 'errRsFat32'), [string[]]@((T 'btnOK')), 0, 2, 0); return }
        if ($fs -eq 'FAT32' -and $dv.Size -gt 32GB) {
            if ([W10SD.Dialogs]::Msg($ctx.d, (T 'warnTitle'), (T 'askRsFat32'), [string[]]@((T 'btnYes'), (T 'btnNo')), 0, 1, 1) -ne 0) { return }
        }
        # characters a volume label can not have; FAT32: 11 characters, exFAT: 15
        $lb = $ctx.fl.Text.Trim() -replace '["*?/\\|<>:]', ''
        if ($fs -eq 'FAT32') { $lb = $lb -replace '[.,;+=\[\]]', '' }
        $mx = @{ FAT32 = 11; exFAT = 15; NTFS = 32 }[$fs]
        if ($lb.Length -gt $mx) { $lb = $lb.Substring(0, $mx).Trim() }
        if (-not $lb) { $lb = 'USB' }
        $ctx.r = @{ Disk = $dv.Number; Display = $dv.Display; FS = $fs; Label = $lb; Dev = $dv }
        $ctx.d.Close()
    }.GetNewClosure())
    $cn.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    $dd.Placeholder = T 'devNoneItem'
    $dd.SetItems([string[]]@($App.Devices | ForEach-Object { $_.Display }), [math]::Max(0, $dropDevice.SelectedIndex))
    & $ctx.check
    [void]$d.ShowDialog($Form)
    $d.Dispose()
    return $ctx.r
}

function Start-Restore {
    if ($App.Busy) { return }
    $r = Show-RestoreDialog
    if (-not $r) { return }
    if ((Show-Msg (T 'warnErase' (Get-EraseText $r.Dev)) 'warn' 'OKCancel' (T 'btnContinue')) -ne 'OK') { return }
    $r.Remove('Dev')
    Write-Log '------------------------------------------------------------'
    Write-Log (T 'logRsStart' $r.Display $r.FS $r.Label)
    Set-Busy $true
    Set-Status (T 'stRestore')
    Start-Worker $WorkerRestore $r $OnProcessDone
}
#endregion

#region ---------------------------------------------------------------- Checksums of a file
# MD5, SHA-1 and SHA-256 in one read of the file (in a runspace of its own, so the window stays usable), and a field
# for a published value that is compared with all three
function Show-HashDialog {
    $d = New-Dialog (T 'hsTitle') (T 'hsSub') 640 548
    $c = New-Caption $d 24 80 592; $c.Text = T 'hsFile'
    $ff = New-Ctl 'Field' $d 24 100 460 34; $ff.ReadOnly = $true
    $br = New-Ctl 'FlatButton' $d 492 100 124 34; $br.Text = T 'btnBrowse'
    $gb = New-Ctl 'GlowBar' $d 24 146 592 8
    $st = New-Text $d 24 160 592 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
    $ctx = @{ d = $d; ff = $ff; gb = $gb; st = $st; f = @(); hs = $null; ps = $null; rs = $null; h = $null; path = '' }
    $y = 192
    foreach ($a in 'MD5', 'SHA-1', 'SHA-256') {
        $cp = New-Caption $d 24 $y 592; $cp.Text = $a
        $fl = New-Ctl 'Field' $d 24 ($y + 20) 592 34; $fl.ReadOnly = $true; $fl.Box.Font = [W10SD.Theme]::Mono
        $ctx.f += $fl; $y += 62
    }
    $cc = New-Caption $d 24 $y 592; $cc.Text = T 'hsCompare'
    $ctx.cmp = New-Ctl 'Field' $d 24 ($y + 20) 592 34; $ctx.cmp.Box.Font = [W10SD.Theme]::Mono; $ctx.cmp.MaxLength = 200
    $ctx.res = New-Text $d 24 ($y + 60) 592 20 ([W10SD.Theme]::Body) ([W10SD.Theme]::Dim)
    $ctx.calc = New-Ctl 'FlatButton' $d 368 490 120 38; $ctx.calc.Text = T 'hsCalc'; $ctx.calc.Primary = $true
    $cl = New-Ctl 'FlatButton' $d 496 490 120 38; $cl.Text = T 'btnCloseDlg'

    $ctx.compare = {
        $v = ($ctx.cmp.Text -replace '[\s:-]', '').ToLowerInvariant()
        $ctx.res.Text = ''
        if (-not $v -or -not $ctx.f[0].Text) { return }
        $i = [array]::IndexOf([string[]]@($ctx.f | ForEach-Object { $_.Text }), $v)
        if ($i -ge 0) { $ctx.res.ForeColor = [W10SD.Theme]::Ok; $an = @('MD5', 'SHA-1', 'SHA-256')[$i]; $ctx.res.Text = T 'hsMatch' $an }
        else { $ctx.res.ForeColor = [W10SD.Theme]::Danger; $ctx.res.Text = T 'hsNoMatch' }
    }.GetNewClosure()
    $ctx.stop = {
        if ($ctx.hs) { $ctx.hs.Cancel = $true }
        $ctx.timer.Stop()
        if ($ctx.ps) { try { [void]$ctx.ps.EndInvoke($ctx.h) } catch {}; $ctx.ps.Dispose(); $ctx.rs.Close(); $ctx.rs.Dispose() }
        $ctx.ps = $null; $ctx.hs = $null
        $ctx.gb.Marquee = $false
        $ctx.calc.Enabled = [bool]$ctx.path; $ctx.calc.Text = T 'hsCalc'
    }.GetNewClosure()
    $ctx.timer = New-Object System.Windows.Forms.Timer -Property @{ Interval = 150 }
    $ctx.timer.Add_Tick({
        $hs = $ctx.hs; if (-not $hs) { return }
        $ctx.gb.Marquee = $false; $ctx.gb.Value = $hs.Pct
        $ctx.st.Text = '{0:N0}%   {1:N0} MB/s' -f $hs.Pct, $hs.Speed
        if (-not $hs.Done) { return }
        $err = $hs.Err; $res = $hs.Res
        & $ctx.stop
        if ($err) { $ctx.st.ForeColor = [W10SD.Theme]::Danger; $ctx.st.Text = $err; return }
        for ($i = 0; $i -lt 3; $i++) { $ctx.f[$i].Text = $res[$i] }
        $ctx.st.ForeColor = [W10SD.Theme]::Dim; $ctx.st.Text = T 'hsDone' $hs.Secs
        & $ctx.compare
    }.GetNewClosure())
    $ctx.start = {
        if ($ctx.ps) { & $ctx.stop; $ctx.st.Text = ''; $ctx.gb.Value = 0; return }
        foreach ($x in $ctx.f) { $x.Text = '' }
        $ctx.res.Text = ''; $ctx.st.ForeColor = [W10SD.Theme]::Dim; $ctx.st.Text = ''
        $ctx.hs = [hashtable]::Synchronized(@{ Pct = 0.0; Speed = 0.0; Done = $false; Cancel = $false; Res = $null; Err = $null; Secs = 0 })
        $ctx.rs = [runspacefactory]::CreateRunspace(); $ctx.rs.Open()
        $ctx.ps = [powershell]::Create(); $ctx.ps.Runspace = $ctx.rs
        [void]$ctx.ps.AddScript({
            param($hs, $path)
            $fs = $null; $al = @()
            try {
                $al = @([Security.Cryptography.MD5]::Create(), [Security.Cryptography.SHA1]::Create(), [Security.Cryptography.SHA256]::Create())
                $fs = New-Object IO.FileStream($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read, 1MB, [IO.FileOptions]::SequentialScan)
                $buf = New-Object byte[] (4MB); $tot = [double][math]::Max(1, $fs.Length); $done = 0.0; $t0 = Get-Date
                while (($n = $fs.Read($buf, 0, $buf.Length)) -gt 0) {
                    if ($hs.Cancel) { return }
                    foreach ($a in $al) { [void]$a.TransformBlock($buf, 0, $n, $null, 0) }
                    $done += $n; $hs.Pct = $done / $tot * 100
                    $hs.Speed = $done / 1MB / [math]::Max(0.1, ((Get-Date) - $t0).TotalSeconds)
                }
                foreach ($a in $al) { [void]$a.TransformFinalBlock((New-Object byte[] 0), 0, 0) }
                $hs.Res = @($al | ForEach-Object { [BitConverter]::ToString($_.Hash).Replace('-', '').ToLowerInvariant() })
                $hs.Secs = [int]((Get-Date) - $t0).TotalSeconds
            } catch { $hs.Err = $_.Exception.Message }
            finally { if ($fs) { $fs.Dispose() }; foreach ($a in $al) { $a.Dispose() }; $hs.Done = $true }
        }).AddArgument($ctx.hs).AddArgument($ctx.path)
        $ctx.h = $ctx.ps.BeginInvoke()
        $ctx.gb.Marquee = $true; $ctx.calc.Text = T 'btnCancelDlg'
        $ctx.timer.Start()
    }.GetNewClosure()
    $ctx.pick = {
        param([string]$p)
        if ($ctx.ps) { & $ctx.stop }
        $ctx.path = $p; $ctx.ff.Text = $p
        foreach ($x in $ctx.f) { $x.Text = '' }
        $ctx.res.Text = ''; $ctx.gb.Value = 0
        $ctx.st.ForeColor = [W10SD.Theme]::Dim; $ctx.st.Text = Format-Size (Get-Item -LiteralPath $p -Force).Length
        $ctx.calc.Enabled = $true
    }.GetNewClosure()
    $br.Add_Click({
        $f = New-Object System.Windows.Forms.OpenFileDialog -Property @{ Filter = ((T 'fltHash') + ' (*.iso;*.wim;*.esd;*.img;*.vhd;*.vhdx)|*.iso;*.wim;*.esd;*.img;*.vhd;*.vhdx|* (*.*)|*.*') }
        if ($ctx.path) { $f.InitialDirectory = [IO.Path]::GetDirectoryName($ctx.path) }
        if ($f.ShowDialog($ctx.d) -eq 'OK') { & $ctx.pick $f.FileName; & $ctx.start }
    }.GetNewClosure())
    $ctx.calc.Add_Click({ & $ctx.start }.GetNewClosure())
    $ctx.cmp.Box.add_TextChanged({ & $ctx.compare }.GetNewClosure())
    $cl.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_FormClosing({ & $ctx.stop }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    $ctx.calc.Enabled = $false
    # the image of the main window, when it is a file
    if ($App.ImagePath -and (Test-Path -LiteralPath $App.ImagePath -PathType Leaf)) { & $ctx.pick $App.ImagePath }
    [void]$d.ShowDialog($Form)
    $ctx.timer.Dispose()
    $d.Dispose()
}
#endregion

#region ---------------------------------------------------------------- Capacity and write test of a USB drive
function Show-TestDialog {
    $d = New-Dialog (T 'tsTitle') (T 'tsSub') 600 382
    $capDev = New-Caption $d 24 80 552; $capDev.Text = T 'lblDevice'
    $dd = New-Ctl 'DropField' $d 24 100 552 34
    $info = New-Text $d 24 140 552 40 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
    $capM = New-Caption $d 24 192 552; $capM.Text = T 'tsMode'
    $seg = New-Ctl 'Segmented' $d 24 212 552 34; $seg.SetOptions([string[]]@((T 'tsQuick'), (T 'tsFull')))
    $note = New-Text $d 24 256 552 60 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
    $ok = New-Ctl 'FlatButton' $d 456 324 120 38; $ok.Text = T 'btnTsStart'; $ok.Primary = $true
    $cn = New-Ctl 'FlatButton' $d 328 324 120 38; $cn.Text = T 'btnCancelDlg'
    $ctx = @{ d = $d; dd = $dd; info = $info; seg = $seg; note = $note; r = $null }
    $ctx.check = {
        $i = $ctx.dd.SelectedIndex
        $nk = @('tsNoteQuick', 'tsNoteFull')[$ctx.seg.SelectedIndex]; $ctx.note.Text = T $nk
        if ($i -lt 0 -or $i -ge $App.Devices.Count) { $ctx.info.Text = ''; return }
        $dv = $App.Devices[$i]
        $p = T 'noParts'; if ($dv.Parts.Count) { $p = $dv.Parts -join '  ·  ' }
        $ctx.info.Text = (T 'lblParts') + ' ' + $p
    }.GetNewClosure()
    $dd.add_Changed({ & $ctx.check }.GetNewClosure())
    $seg.add_Changed({ & $ctx.check }.GetNewClosure())
    $ok.Add_Click({
        $i = $ctx.dd.SelectedIndex
        if ($i -lt 0 -or $i -ge $App.Devices.Count) { return }
        $dv = $App.Devices[$i]
        $ctx.r = @{ Disk = $dv.Number; Display = $dv.Display; Full = ($ctx.seg.SelectedIndex -eq 1); Dev = $dv }
        $ctx.d.Close()
    }.GetNewClosure())
    $cn.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())
    $dd.Placeholder = T 'devNoneItem'
    $dd.SetItems([string[]]@($App.Devices | ForEach-Object { $_.Display }), [math]::Max(0, $dropDevice.SelectedIndex))
    & $ctx.check
    [void]$d.ShowDialog($Form)
    $d.Dispose()
    return $ctx.r
}

function Start-Test {
    if ($App.Busy) { return }
    $r = Show-TestDialog
    if (-not $r) { return }
    if ((Show-Msg (T 'warnErase' (Get-EraseText $r.Dev)) 'warn' 'OKCancel' (T 'btnContinue')) -ne 'OK') { return }
    $r.Remove('Dev')
    $m = T 'tsQuick'; if ($r.Full) { $m = T 'tsFull' }
    Write-Log '------------------------------------------------------------'
    Write-Log (T 'logTsStart' $r.Display $m)
    Set-Busy $true
    Set-Status (T 'stTsClean')
    Start-Worker $WorkerTest $r $OnProcessDone
}
#endregion

#region ---------------------------------------------------------------- WinPE in the boot menu of this PC
function Get-PeBootFw {
    if ($env:firmware_type -eq 'UEFI') { return 'uefi' }
    if ($env:firmware_type -eq 'Legacy') { return 'bios' }
    try { if ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control' -Name PEFirmwareType -ErrorAction Stop).PEFirmwareType -eq 2) { return 'uefi' } } catch {}
    return 'bios'
}

function Get-PeBootHostArch {
    if ($env:PROCESSOR_ARCHITECTURE -eq 'ARM64') { return 'arm64' }
    if ($env:PROCESSOR_ARCHITECTURE -eq 'x86' -and -not $env:PROCESSOR_ARCHITEW6432) { return 'x86' }
    return 'amd64'
}

# UEFI starts only its own architecture; BIOS on a 64-bit PC starts 32-bit WinPE too
function Test-PeBootArch([string]$Arch, [string]$Fw, [string]$HostArch = '') {
    $h = $HostArch; if (-not $h) { $h = Get-PeBootHostArch }
    return ($Arch -eq $h -or ($Fw -eq 'bios' -and $h -eq 'amd64' -and $Arch -eq 'x86'))
}

# the architecture of a Windows on another disk (its kernel's PE header): its boot manager is the same one
function Get-PeBootWinArch([string]$Root) {
    try {
        $fs = [IO.File]::OpenRead("$Root\Windows\System32\ntoskrnl.exe")
        try { $h = New-Object byte[] 1024; [void]$fs.Read($h, 0, 1024) } finally { $fs.Dispose() }
        $pe = [BitConverter]::ToInt32($h, 0x3C)
        if ($pe -gt 0 -and $pe -lt 1018) {
            switch ([int][BitConverter]::ToUInt16($h, $pe + 4)) { 0x8664 { return 'amd64' } 0x14C { return 'x86' } 0xAA64 { return 'arm64' } }
        }
    } catch {}
    return 'amd64'
}

# where WinPE can be added: the boot menu of this PC, or of another disk with Windows on it (a Windows To Go drive,
# an attached VHD); the stores of a disk are looked at when it is chosen
function Get-PeBootTargets {
    $fw = Get-PeBootFw
    $t = @([pscustomobject]@{ Kind = 'pc'; Disk = -1; Fws = @($fw); Arch = (Get-PeBootHostArch); Win = ''; Display = (T 'pbThisPc' $fw.ToUpperInvariant()) })
    foreach ($d in @(Get-Disk -ErrorAction SilentlyContinue | Sort-Object Number)) {
        if ($d.IsBoot -or $d.IsSystem -or -not $d.Size) { continue }
        $win = $null
        foreach ($p in @(Get-Partition -DiskNumber $d.Number -ErrorAction SilentlyContinue | Sort-Object Offset)) {
            if ([int]$p.DriveLetter -eq 0) { continue }
            $L = "$($p.DriveLetter):"
            if ((Test-Path -LiteralPath "$L\Windows\System32\winload.efi") -or (Test-Path -LiteralPath "$L\Windows\System32\winload.exe")) { $win = $L; break }
        }
        if (-not $win) { continue }
        $model = ([string]$d.FriendlyName).Trim()
        $t += [pscustomobject]@{ Kind = 'disk'; Disk = [int]$d.Number; Fws = @(); Arch = (Get-PeBootWinArch $win); Win = $win
                                 Display = ('{0} {1}  ·  {2}  ·  {3}  ·  Windows {4}' -f (T 'disk'), $d.Number, $model, (Format-Size $d.Size), $win) }
    }
    return $t
}

function Get-PeBootTimeout {
    $bm = @(Get-BcdBlocks (& "$env:windir\System32\bcdedit.exe" /enum '{bootmgr}' /v 2>$null))
    if ($bm.Count -and $bm[0].ContainsKey('timeout')) { return [int]@($bm[0]['timeout'])[0] }
    return $null
}

# partitions the boot manager can read: NTFS or FAT32, not encrypted with BitLocker; on an internal disk for this PC's
# menu, on the disk itself for another disk's menu
function Get-PeBootParts([int]$Disk = -1) {
    $enc = @{}
    try {
        foreach ($v in @(Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume -ErrorAction Stop)) {
            if ($v.DriveLetter -and [int]$v.ConversionStatus -ne 0) { $enc[([string]$v.DriveLetter).ToUpperInvariant()] = $true }
        }
    } catch {}
    $ok = @(); $locked = @()
    foreach ($p in @(Get-Partition -ErrorAction SilentlyContinue | Where-Object { [int]$_.DriveLetter -ne 0 } | Sort-Object DriveLetter)) {
        $L = "$($p.DriveLetter):"
        if ($Disk -ge 0) {
            if ([int]$p.DiskNumber -ne $Disk) { continue }
        } else {
            $dk = Get-Disk -Number $p.DiskNumber -ErrorAction SilentlyContinue
            if (-not $dk -or [string]$dk.BusType -in 'USB', 'SD', 'MMC' -or [string]$dk.BusType -match 'Virtual|File Backed') { continue }
        }
        $v = $null; try { $v = $p | Get-Volume -ErrorAction Stop } catch {}
        if (-not $v -or [string]$v.FileSystemType -notin 'NTFS', 'FAT32') { continue }
        if ($enc[$L]) { $locked += $L; continue }
        $lb = ([string]$v.FileSystemLabel).Trim(); if ($lb) { $lb = "  $lb" }
        $ok += [pscustomobject]@{ Letter = $L; Free = [double]$v.SizeRemaining
                                  Display = '{0}{1}  ·  {2}  ·  {3}' -f $L, $lb, $v.FileSystemType, (T 'pbFree' (Format-Size $v.SizeRemaining)) }
    }
    return @{ Ok = $ok; Locked = $locked }
}

# the sources added with WinBoot Studio: one record (\WinBoot\<id>.lst; \WinBootPE\ with an earlier version) per source on the partitions. Bcd kinds
# os / dev: this PC's menu; uefi.os, bios.dev ...: the menus of the disk the record is on.
function Get-PeBootGroups {
    foreach ($v in @(Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveLetter -and $_.DriveType -in 'Fixed', 'Removable' } | Sort-Object DriveLetter)) {
        $dirs = @("$($v.DriveLetter):\WinBoot", "$($v.DriveLetter):\WinBootPE" | Where-Object { Test-Path -LiteralPath $_ })
        if (-not $dirs.Count) { continue }
        $dn = -1; try { $dn = [int](Get-Partition -DriveLetter $v.DriveLetter -ErrorAction Stop).DiskNumber } catch {}
        foreach ($f in @(foreach ($dir in $dirs) { Get-ChildItem -LiteralPath $dir -Filter '*.lst' -File -Force -ErrorAction SilentlyContinue })) {
            $m = Read-XpManifest $f.FullName
            $m | Add-Member -NotePropertyName Letter -NotePropertyValue "$($v.DriveLetter):" -Force
            $m | Add-Member -NotePropertyName Disk -NotePropertyValue $dn -Force
            $m | Add-Member -NotePropertyName OnDisk -NotePropertyValue ([bool]@($m.Bcd | Where-Object { $_.Fw.Contains('.') }).Count) -Force
            $m
        }
    }
}

# what is known of a WIM: the image the boot manager starts (boot index of the header), its architecture and name;
# Err when it can not be started from the boot menu of this PC
function Get-PeBootWim([string]$Path, $Tg) {
    $r = [pscustomobject]@{ Path = $Path; Size = 0.0; Index = 0; Arch = ''; Name = ''; Err = $null; Fws = @() }
    try {
        $fs = [IO.File]::OpenRead($Path)
        try { $hd = New-Object byte[] 124; [void]$fs.Read($hd, 0, 124); $r.Size = [double]$fs.Length } finally { $fs.Dispose() }
        if ([Text.Encoding]::ASCII.GetString($hd, 0, 5) -ne 'MSWIM') { $r.Err = T 'errPbWim'; return $r }
        $r.Index = [int][BitConverter]::ToUInt32($hd, 0x78)
        if ($r.Index -lt 1) { $r.Err = T 'errPbBoot'; return $r }
        $im = Get-WindowsImage -ImagePath $Path -Index $r.Index -ErrorAction Stop
        $r.Arch = switch ([int]$im.Architecture) { 0 { 'x86' } 9 { 'amd64' } 12 { 'arm64' } default { '?' } }
        $r.Name = [string]$im.ImageName
    } catch { $r.Err = $_.Exception.Message; return $r }
    # the menus (firmwares) of the target that can start it
    $r.Fws = @($Tg.Fws | Where-Object { Test-PeBootArch $r.Arch $_ $Tg.Arch })
    if (-not $r.Fws.Count) {
        $fs = (@($Tg.Fws) -join ' + ').ToUpperInvariant()
        if ($Tg.Kind -eq 'pc') { $r.Err = T 'errPbArch' $r.Arch $Tg.Arch $fs } else { $r.Err = T 'errPbArchD' $r.Arch $Tg.Arch $fs }
    }
    return $r
}

# a source taken off: its boot entries, and the files it brought or used that no other source uses (a file it shared
# with a source removed before it goes with the last one), then the folders left empty
function Remove-PeBootGroup($m) {
    $exe = "$env:windir\System32\bcdedit.exe"
    $bdir = Join-Path $env:ProgramData 'WinBoot Studio'
    if (-not (Test-Path -LiteralPath $bdir)) { New-Item -ItemType Directory -Path $bdir -Force | Out-Null }
    if ($m.OnDisk) {
        # the menus of the disk the record is on
        $ps = Open-PeStores $m.Disk
        try {
            foreach ($fw in 'uefi', 'bios') {
                $sp = $ps.Uefi; if ($fw -eq 'bios') { $sp = $ps.Bios }
                $bs = @($m.Bcd | Where-Object { $_.Fw -like "$fw.*" })
                if (-not $sp -or -not $bs.Count) { continue }
                $bak = Join-Path $bdir ('BCD_disk{0}_{1}_{2:yyyyMMdd_HHmmss}.bak' -f $m.Disk, $fw, (Get-Date))
                Copy-Item -LiteralPath $sp -Destination $bak -Force
                Write-Log (T 'logPbBackup' $bak)
                foreach ($kind in 'tool', 'os', 'dev') { foreach ($b in @($bs | Where-Object { $_.Fw -eq "$fw.$kind" })) { [void](& $exe /store $sp /delete $b.Id /f 2>&1) } }
            }
        } finally { Close-PeStores $ps }
    } else {
        $bak = Join-Path $bdir ('BCD_{0:yyyyMMdd_HHmmss}.bak' -f (Get-Date))
        $o = & $exe /export $bak 2>&1
        if ($LASTEXITCODE -ne 0) { throw (T 'errPbBcd' ([string]($o -join ' ')).Trim()) }
        Write-Log (T 'logPbBackup' $bak)
        # entries first, then their RAM disk devices; one that is gone already (removed by hand) is no error
        foreach ($kind in 'tool', 'os', 'dev') { foreach ($b in @($m.Bcd | Where-Object { $_.Fw -eq $kind })) { [void](& $exe /delete $b.Id /f 2>&1) } }
    }
    # the folder of the record (\WinBoot; \WinBootPE when it was added with an earlier version)
    $L = $m.Letter; $dir = [IO.Path]::GetDirectoryName($m.Path)
    $keep = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($f in @(foreach ($q in "$L\WinBoot", "$L\WinBootPE") { Get-ChildItem -LiteralPath $q -Filter '*.lst' -File -Force -ErrorAction SilentlyContinue })) {
        if ($f.FullName -ieq $m.Path) { continue }
        $o2 = Read-XpManifest $f.FullName
        foreach ($x in @($o2.Files) + @($o2.Shared)) { [void]$keep.Add($x.Rel) }
    }
    $dirs = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($x in @($m.Files) + @($m.Shared)) {
        if ($keep.Contains($x.Rel)) { continue }
        $p = "$L\$($x.Rel)"
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue }
        $q = [IO.Path]::GetDirectoryName($p); while ($q -and $q.Length -gt 3) { [void]$dirs.Add($q); $q = [IO.Path]::GetDirectoryName($q) }
    }
    foreach ($q in @($dirs | Sort-Object Length -Descending)) {
        if ($q -ieq $dir) { continue }
        if ((Test-Path -LiteralPath $q) -and -not @(Get-ChildItem -LiteralPath $q -Force -ErrorAction SilentlyContinue).Count) { Remove-Item -LiteralPath $q -Force -ErrorAction SilentlyContinue }
    }
    Remove-Item -LiteralPath $m.Path -Force -ErrorAction SilentlyContinue
    # the last one: boot.sdi goes too, and the folder when nothing else is in it (WinBoot.id of the drive stays)
    if (-not @(Get-ChildItem -LiteralPath $dir -Filter '*.lst' -File -Force -ErrorAction SilentlyContinue).Count) {
        Remove-Item -LiteralPath "$dir\boot.sdi" -Force -ErrorAction SilentlyContinue
        if (-not @(Get-ChildItem -LiteralPath $dir -Force -ErrorAction SilentlyContinue).Count) { Remove-Item -LiteralPath $dir -Force -ErrorAction SilentlyContinue }
    }
    Write-Log (T 'logPbRemoved' $m.Name)
}

function Show-PeBootDialog {
    $max = 5
    $d = New-Dialog (T 'pbTitle') (T 'pbSub') 700 720
    $cg = New-Caption $d 24 80 652; $cg.Text = T 'pbTarget'
    $gd = New-Ctl 'DropField' $d 24 100 652 34
    $card = New-Ctl 'Card' $d 20 146 660 244
    $cap = New-Caption $card 18 14 624; $cap.Text = T 'pbList'
    $ctx = @{ d = $d; gd = $gd; tgs = @(Get-PeBootTargets); tg = $null; rows = @(); list = @(); src = $null; parts = $null; r = $null; max = $max }
    $d.Tag = $ctx
    for ($i = 0; $i -lt $max; $i++) {
        $y = 42 + $i * 38
        $nm = New-Text $card 18 ($y + 7) 380 20 ([W10SD.Theme]::Body) ([W10SD.Theme]::Text); $nm.AutoEllipsis = $true
        $inf = New-Text $card 404 ($y + 8) 192 20 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim); $inf.AutoEllipsis = $true
        $rm = New-Ctl 'FlatButton' $card 604 $y 38 32; $rm.Font = [W10SD.Theme]::Icon; $rm.Text = [string][char]0xE74D; $rm.Tag = $i
        $ctx.rows += , @{ nm = $nm; inf = $inf; rm = $rm }
    }
    $ctx.none = New-Text $card 18 48 624 40 ([W10SD.Theme]::Body) ([W10SD.Theme]::Dim); $ctx.none.Text = T 'pbNone'
    $cw = New-Caption $d 24 406 652; $cw.Text = T 'pbWim'
    $ctx.wf = New-Ctl 'Field' $d 24 426 470 34; $ctx.wf.ReadOnly = $true
    $br = New-Ctl 'FlatButton' $d 502 426 124 34; $br.Text = T 'btnBrowse'
    $bd = New-Ctl 'FlatButton' $d 634 426 42 34; $bd.Font = [W10SD.Theme]::Icon; $bd.Text = [string][char]0xE8B7
    $ToolTip.SetToolTip($bd, (T 'xpPickDir'))
    $ctx.wi = New-Text $d 24 466 652 38 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
    $cn1 = New-Caption $d 24 510 220; $cn1.Text = T 'pbName'
    $cp1 = New-Caption $d 254 510 296; $cp1.Text = T 'pbPart'
    $ct1 = New-Caption $d 560 510 116; $ct1.Text = T 'pbTimeout'
    $ctx.nf = New-Ctl 'Field' $d 24 530 220 34; $ctx.nf.MaxLength = 60
    $ctx.pd = New-Ctl 'DropField' $d 254 530 296 34
    $ctx.tf = New-Ctl 'Field' $d 560 530 116 34; $ctx.tf.MaxLength = 3
    $ctx.pn = New-Text $d 24 570 652 86 ([W10SD.Theme]::Small) ([W10SD.Theme]::Dim)
    $ctx.add = New-Ctl 'FlatButton' $d 560 662 120 38; $ctx.add.Text = T 'pbAdd'; $ctx.add.Primary = $true
    $cl = New-Ctl 'FlatButton' $d 432 662 120 38; $cl.Text = T 'btnCloseDlg'

    $ctx.ready = { [bool]($ctx.tg -and -not $ctx.tg.Err -and $ctx.src -and -not $ctx.src.Err -and $ctx.parts.Ok.Count -and $ctx.list.Count -lt $ctx.max) }.GetNewClosure()
    # the records of the chosen menu: this PC's, or those on the chosen disk
    $ctx.load = {
        $tg = $ctx.tg
        $ctx.list = @(Get-PeBootGroups | Where-Object { if ($tg.Kind -eq 'pc') { -not $_.OnDisk } else { $_.OnDisk -and $_.Disk -eq $tg.Disk } })
        for ($i = 0; $i -lt $ctx.max; $i++) {
            $r = $ctx.rows[$i]; $on = $i -lt $ctx.list.Count
            $r.nm.Visible = $on; $r.inf.Visible = $on; $r.rm.Visible = $on
            if ($on) {
                $m = $ctx.list[$i]
                # entries in the menu that has the most of them (a disk's UEFI and BIOS menus get the same ones)
                $n = [int](@($m.Bcd | Where-Object { $_.Fw -match '(^|\.)os$' } | Group-Object Fw | ForEach-Object { $_.Count }) | Measure-Object -Maximum).Maximum
                $r.nm.Text = $m.Name; $r.inf.Text = T 'pbRowInfo' $n $m.Letter
            }
        }
        $ctx.none.Visible = -not $ctx.list.Count
        $ctx.add.Enabled = & $ctx.ready
    }.GetNewClosure()
    $ctx.check = {
        $s = $ctx.src
        $ctx.add.Enabled = & $ctx.ready
        if ($ctx.tg.Err) { $ctx.wi.ForeColor = [W10SD.Theme]::Danger; $ctx.wi.Text = $ctx.tg.Err; return }
        # nothing chosen yet: what the two buttons are for
        if (-not $s) { $ctx.wi.ForeColor = [W10SD.Theme]::Dim; $ctx.wi.Text = T 'pbSrcHint'; return }
        if ($s.Err) { $ctx.wi.ForeColor = [W10SD.Theme]::Danger; $ctx.wi.Text = $s.Err; return }
        $ctx.wi.ForeColor = [W10SD.Theme]::Dim; $ctx.wi.Text = $s.Info
    }.GetNewClosure()
    # a WIM: copied to \WinBoot; an ISO or folder: its WIM entries the chosen menu can start are chosen
    $ctx.pick = {
        param([string]$p)
        $tg = $ctx.tg
        $ctx.d.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
        try {
            $s = [pscustomobject]@{ Mode = 'wim'; Path = $p; IsDir = $false; Err = $null; Info = ''; Name = ''; Size = 0.0; Entries = @(); Skip = @(); Wim = $null }
            if (-not (Test-Path -LiteralPath $p -PathType Container) -and [IO.Path]::GetExtension($p) -ieq '.wim') {
                $w = Get-PeBootWim $p $tg
                $s.Err = $w.Err; $s.Wim = $w; $s.Size = $w.Size; $s.Name = [IO.Path]::GetFileNameWithoutExtension($p)
                if (-not $w.Err) { $s.Info = T 'pbWimInfo' $w.Name $w.Arch (Format-Size $w.Size) $w.Index }
            } else {
                $s.Mode = 'iso'; $s.IsDir = Test-Path -LiteralPath $p -PathType Container
                $x = $null
                try { $x = Get-XpInfo $p } catch { $s.Err = $_.Exception.Message }
                if ($x) {
                    $s.Name = $x.Name
                    $fit = @($x.Entries | Where-Object { @($tg.Fws) -contains $_.Fw -and (Test-PeBootArch $_.Arch $_.Fw $tg.Arch) })
                    $fs = (@($tg.Fws) -join ' + ').ToUpperInvariant()
                    if ($x.IsWin) { $s.Err = T 'errPbWin' }
                    elseif (-not $fit.Count) { if ($tg.Kind -eq 'pc') { $s.Err = T 'errPbNoEnt' $fs $tg.Arch } else { $s.Err = T 'errPbNoEntD' $fs $tg.Arch } }
                    else {
                        $off = Show-XpPickDialog ([pscustomobject]@{ Name = $x.Name; Entries = $fit; Tools = @(); Off = [string[]]@() }) $ctx.d
                        if ($null -eq $off) { return }
                        $on = @(for ($i = 0; $i -lt $fit.Count; $i++) { if ($off -notcontains "e$i") { $fit[$i] } })
                        if (-not $on.Count) { return }
                        # the WIM files of the entries left out are not copied (unless a chosen entry uses the same file)
                        $use = @($on | ForEach-Object { $_.Wim.TrimStart('\').ToLowerInvariant() })
                        $s.Skip = @($x.Entries | ForEach-Object { $_.Wim.TrimStart('\') } | Where-Object { $use -notcontains $_.ToLowerInvariant() } | Sort-Object -Unique)
                        $s.Entries = $on; $s.Size = $x.Total
                        $s.Info = T 'pbIsoInfo' $x.Name $on.Count (Format-Size $x.Total)
                    }
                }
            }
            $ctx.src = $s
            $ctx.wf.Text = $p
            $ctx.nf.Text = $s.Name
        } finally { $ctx.d.Cursor = [System.Windows.Forms.Cursors]::Default }
        & $ctx.check
    }.GetNewClosure()
    # another menu chosen: its partitions, wait and records; a disk's stores are looked for now (its EFI system
    # partition gets a letter for a moment)
    $ctx.target = {
        $i = $gd.SelectedIndex; if ($i -lt 0) { $i = 0 }
        $tg = $ctx.tgs[$i]
        $tg | Add-Member -NotePropertyName Err -NotePropertyValue $null -Force
        $tg | Add-Member -NotePropertyName Timeout -NotePropertyValue $null -Force
        $ctx.d.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
        try {
            if ($tg.Kind -eq 'pc') { $tg.Timeout = Get-PeBootTimeout }
            else {
                $st = $null
                try {
                    $st = Open-PeStores $tg.Disk
                    $tg.Fws = @(@('uefi', $st.Uefi), @('bios', $st.Bios) | Where-Object { $_[1] } | ForEach-Object { $_[0] })
                    $tg.Timeout = $st.Timeout
                } catch { $tg.Err = $_.Exception.Message } finally { Close-PeStores $st }
                if (-not $tg.Err -and -not $tg.Fws.Count) { $tg.Err = T 'errPbStore' }
            }
            $ctx.tg = $tg
            $ctx.parts = Get-PeBootParts $tg.Disk
            $ctx.pd.Placeholder = T 'pbNoPart'
            # a disk's own Windows partition is chosen first (not its small boot partition)
            $pi = 0; $ok = @($ctx.parts.Ok)
            for ($k = 0; $k -lt $ok.Count; $k++) { if ($tg.Win -and $ok[$k].Letter -eq $tg.Win) { $pi = $k } }
            $ctx.pd.SetItems([string[]]@($ok | ForEach-Object { $_.Display }), $pi)
            $n = T 'pbNote'
            if ($ctx.parts.Locked.Count) { $n = (T 'pbLocked' ($ctx.parts.Locked -join ', ')) + "`n" + $n }
            $ctx.pn.Text = $n
            if ($tg.Timeout -and $tg.Timeout -ge 5) { $ctx.tf.Text = [string]$tg.Timeout } else { $ctx.tf.Text = '10' }
        } finally { $ctx.d.Cursor = [System.Windows.Forms.Cursors]::Default }
        & $ctx.load
        # what the source has for this menu is read again
        $p = $ctx.wf.Text; $ctx.src = $null
        if ($p -and -not $tg.Err -and (Test-Path -LiteralPath $p)) { & $ctx.pick $p } else { if (-not $p) { $ctx.nf.Text = '' }; & $ctx.check }
    }.GetNewClosure()
    foreach ($r in $ctx.rows) {
        $r.rm.Add_Click({
            param($o, $e)
            $m = $ctx.list[[int]$o.Tag]
            if ([W10SD.Dialogs]::Msg($ctx.d, (T 'warnTitle'), (T 'askPbRemove' $m.Name), [string[]]@((T 'btnNo'), (T 'btnYes')), 1, 1, 0) -ne 1) { return }
            $ctx.d.Cursor = [System.Windows.Forms.Cursors]::WaitCursor
            $ok = $false
            try { Remove-PeBootGroup $m; $ok = $true } catch { [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), $_.Exception.Message, [string[]]@((T 'btnOK')), 0, 2, 0) }
            finally { $ctx.d.Cursor = [System.Windows.Forms.Cursors]::Default }
            # said in a window too, not only in the log
            if ($ok) { [void][W10SD.Dialogs]::Msg($ctx.d, $AppName, (T 'msgPbRemoved' $m.Name), [string[]]@((T 'btnOK')), 0, 0, 0) }
            & $ctx.load
        }.GetNewClosure())
    }
    $gd.add_Changed({ & $ctx.target }.GetNewClosure())
    $br.Add_Click({
        $f = New-Object System.Windows.Forms.OpenFileDialog -Property @{ Filter = ((T 'fltPe') + ' (*.wim;*.iso)|*.wim;*.iso') }
        if ($f.ShowDialog($ctx.d) -eq 'OK') { & $ctx.pick $f.FileName }
    }.GetNewClosure())
    $bd.Add_Click({ $p = Select-Folder (T 'xpPickDir') $ctx.d; if ($p) { & $ctx.pick $p } }.GetNewClosure())
    $ctx.add.Add_Click({
        $s = $ctx.src; $tg = $ctx.tg; if (-not $s -or $s.Err -or -not $tg -or $tg.Err) { return }
        $i = $ctx.pd.SelectedIndex; if ($i -lt 0 -or $i -ge $ctx.parts.Ok.Count) { return }
        $pt = $ctx.parts.Ok[$i]
        $msg = { param($t) [void][W10SD.Dialogs]::Msg($ctx.d, (T 'errTitle'), $t, [string[]]@((T 'btnOK')), 0, 2, 0) }
        if ($pt.Free -lt $s.Size + 64MB) { & $msg (T 'errPbSpace' $pt.Letter (Format-Size $s.Size)); return }
        # boot.sdi of this PC's Windows; for another disk's Windows its own one is taken when it has it
        $sdis = @("$env:windir\Boot\DVD\EFI\boot.sdi", "$env:windir\Boot\DVD\PCAT\boot.sdi")
        if ($tg.Win) { $sdis = @("$($tg.Win)\Windows\Boot\DVD\EFI\boot.sdi", "$($tg.Win)\Windows\Boot\DVD\PCAT\boot.sdi") + $sdis }
        $sdi = $sdis | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if (-not $sdi) { & $msg (T 'errPbSdi'); return }
        $nm = ($ctx.nf.Text -replace '["\r\n]', '').Trim(); if (-not $nm) { $nm = $s.Name }
        $to = $null; $t = $ctx.tf.Text.Trim()
        if ($t) { $v = 0; if (-not [int]::TryParse($t, [ref]$v) -or $v -lt 0 -or $v -gt 999) { & $msg (T 'errXpTimeout'); return }; $to = $v }
        $id = [guid]::NewGuid().ToString('N').Substring(0, 12)
        $r = @{ Mode = $s.Mode; Target = $tg.Kind; Disk = $tg.Disk; Letter = $pt.Letter; Name = $nm; Fw = @($tg.Fws)[0]; Timeout = $to; Sdi = $sdi; Id = $id
                Src = ''; Wim = ''; IsDir = $s.IsDir; Skip = @($s.Skip) }
        if ($s.Mode -eq 'wim') {
            # a file name the BCD path can hold, not taken yet
            $base = ([IO.Path]::GetFileNameWithoutExtension($s.Path) -creplace '[^A-Za-z0-9_.-]', '_').Trim('_.'); if (-not $base) { $base = 'winpe' }
            $fn = "$base.wim"; $k = 2
            while (Test-Path -LiteralPath "$($pt.Letter)\WinBoot\$fn") { $fn = "${base}_$k.wim"; $k++ }
            $r.Wim = $s.Path; $r.File = $fn
            # one entry for each menu that can start it
            $r.Entries = @(foreach ($fw in @($s.Wim.Fws)) {
                $ld = '\windows\system32\boot\winload.exe'; if ($fw -eq 'uefi') { $ld = '\windows\system32\boot\winload.efi' }
                [pscustomobject]@{ Name = $nm; Fw = $fw; Wim = "WinBoot\$fn"; Path = $ld; SysRoot = '\windows'; Opts = @() }
            })
        } else {
            $r.Src = $s.Path
            # one chosen entry per menu: the name of the field; more: the names they have in the ISO
            $many = [int](@($s.Entries | Group-Object Fw | ForEach-Object { $_.Count }) | Measure-Object -Maximum).Maximum -gt 1
            $r.Entries = @(foreach ($e in $s.Entries) {
                $en = $nm
                if ($many) { $en = Get-XpCleanName $e.Desc; if (-not $en) { $en = "$nm ($([IO.Path]::GetFileNameWithoutExtension($e.Wim)))" } }
                $sr = $e.SysRoot; if (-not $sr) { $sr = '\windows' }
                [pscustomobject]@{ Name = $en; Fw = $e.Fw; Wim = $e.Wim; Path = $e.Path; SysRoot = $sr; Opts = @($e.Opts) }
            })
        }
        $ctx.r = $r
        $ctx.d.Close()
    }.GetNewClosure())
    $cl.Add_Click({ $ctx.d.Close() }.GetNewClosure())
    $d.Add_KeyDown({ param($o, $e) if ($e.KeyCode -eq 'Escape') { $ctx.d.Close() } }.GetNewClosure())

    $gd.SetItems([string[]]@($ctx.tgs | ForEach-Object { $_.Display }), 0)
    & $ctx.target
    [void]$d.ShowDialog($Form)
    $d.Dispose()
    return $ctx.r
}

function Start-PeBoot {
    if ($App.Busy) { return }
    $r = Show-PeBootDialog
    if (-not $r) { return }
    Write-Log '------------------------------------------------------------'
    Write-Log (T 'logPbStart' $r.Name ($r.Src + $r.Wim) $r.Letter)
    Set-Busy $true
    Set-Status (T 'stPbCopy')
    Start-Worker $WorkerPeBoot $r $OnProcessDone
}
#endregion

function Start-Create {
    if ($App.Busy) { return }
    $sc = $App.Scan
    $di = $dropDevice.SelectedIndex
    if ($tgEmpty.Checked) {
        if ($di -lt 0 -or $di -ge $App.Devices.Count) { [void](Show-Msg (T 'errNoDevice') 'error'); return }
        Start-CreateEmpty $App.Devices[$di]
        return
    }
    if (-not $sc) { [void](Show-Msg (T 'errNoImage') 'error'); return }
    if ($di -lt 0 -or $di -ge $App.Devices.Count) { [void](Show-Msg (T 'errNoDevice') 'error'); return }
    $dev  = $App.Devices[$di]
    $mode = Get-Mode
    $layout = Get-EffectiveLayout

    $extras = @(Get-ActiveExtras)

    # never write to the disk that holds the source image (or an extra WinPE ISO)
    foreach ($ip in @($App.ImagePath) + @($extras | ForEach-Object { $_.Path })) {
        try {
            $q = [IO.Path]::GetPathRoot($ip).TrimEnd('\')
            if ($q -cmatch '^[A-Za-z]:$') {
                $pn = (Get-Partition -DriveLetter $q[0] -ErrorAction Stop).DiskNumber
                if ($pn -eq $dev.Number) { [void](Show-Msg (T 'errSameDisk') 'error'); return }
            }
        } catch {}
    }
    foreach ($x in $extras) { if (-not (Test-Path -LiteralPath $x.Path)) { [void](Show-Msg (T 'errXpGone' $x.Path) 'error'); return } }

    if ($mode -eq 'wtg' -and $sc.Kind -eq 'winpe') { [void](Show-Msg (T 'errWtgNeedsWin') 'error'); return }
    if ($mode -eq 'setup' -and $sc.Kind -eq 'wimonly') { [void](Show-Msg (T 'errNeedsBoot') 'error'); return }
    $scheme = 'MBR'; if ($segScheme.SelectedIndex -eq 1) { $scheme = 'GPT' }
    if ($layout -eq 'dual' -and -not (Test-DualPossible)) { [void](Show-Msg (T 'errFat32Big') 'error'); return }
    if ($sc.IsWim -and $scheme -eq 'GPT' -and -not $sc.HasBcdUefi) { [void](Show-Msg (T 'errWimNoUefi' $sc.Arch $sc.WimInfo.HostArch) 'error'); return }

    $ed = $null
    if ($sc.Editions.Count) { $ed = $sc.Editions[0] }
    if ($mode -eq 'wtg') {
        if ($sc.Editions.Count -le 1 -and $sc.Build -gt 0 -and $sc.Build -lt 9200) {
            $nm = $sc.Version; if ($ed -and $ed.Name) { $nm = $ed.Name }
            [void](Show-Msg (T 'errWtgOldWin' $nm) 'error'); return
        }
        if ($sc.Editions.Count -gt 1) {
            $ed = Show-EditionDialog; if (-not $ed) { return }
            if (($ed.Index -eq $sc.Editions[0].Index -and $sc.Build -gt 0 -and $sc.Build -lt 9200) -or ($ed.Name -match '(?i)\bWindows\s+(7|Vista)\b')) {
                [void](Show-Msg (T 'errWtgOldWin' $ed.Name) 'error'); return
            }
        }
        if ($dev.Removable -and (Show-Msg (T 'wtgRemovable') 'warn' 'YesNo') -ne 'Yes') { return }
    }

    # Windows Setup ISOs among the extras: they get the setup options of a main Windows image. One AutoUnattend.xml
    # serves them all: the newest build decides the options shown, and it holds a section for each architecture.
    $winX = @($extras | Where-Object { $_.IsWin })
    $uxBuild = 0; $uxArchs = @()
    if ($sc.Kind -ne 'winpe') { $uxBuild = [int]$sc.Build; $uxArchs += [string]$sc.Arch }
    foreach ($x in $winX) {
        $uxBuild = [math]::Max($uxBuild, [int]$x.Build)
        $uxArchs += @(([string]$x.Arch) -split '\+' | Where-Object { $_ })
    }
    $uxArch = (@($uxArchs | Where-Object { $_ } | Sort-Object -Unique) -join '+'); if (-not $uxArch) { $uxArch = 'amd64' }

    $ux = $null
    if ($sc.Kind -ne 'winpe' -or $winX.Count) {
        $ux = Show-UXDialog $mode $uxBuild
        if (-not $ux) { return }
        # the driver folder and an AutoUnattend.xml of one's own are read after the drive is erased: not from that drive
        $cp = $null; if ($ux.Custom) { $cp = $ux.CustomPath }
        $dp = $null; if ($ux.Drivers) { $dp = $ux.DrvPath }
        foreach ($ip in @($dp, $cp)) {
            if (-not $ip) { continue }
            try {
                $q = [IO.Path]::GetPathRoot($ip).TrimEnd('\')
                if ($q -cmatch '^[A-Za-z]:$' -and (Get-Partition -DriveLetter $q[0] -ErrorAction Stop).DiskNumber -eq $dev.Number) { [void](Show-Msg (T 'errSameDisk') 'error'); return }
            } catch {}
        }
    }

    if ((Show-Msg (T 'warnErase' (Get-EraseText $dev)) 'warn' 'OKCancel' (T 'btnContinue')) -ne 'OK') { return }

    $fs = 'NTFS'; if ($segFS.SelectedIndex -eq 1 -and $mode -ne 'wtg') { $fs = 'exFAT' }
    $label = $fldLabel.Text.Trim()
    if (-not $label) { if ($mode -eq 'wtg') { $label = 'WTG' } else { $label = 'WINSETUP' } }
    $maxLen = 32; if ($fs -eq 'exFAT') { $maxLen = 15 }
    if ($label.Length -gt $maxLen) { $label = $label.Substring(0, $maxLen) }

    $xml = $null; $off = $null; $custom = $null
    if ($ux) {
        if ($ux.Custom) { $custom = $ux.CustomPath } else { $xml = New-UnattendXml $ux $uxArch $mode }
        if ($mode -eq 'wtg' -and $ux.San) { $off = New-SanPolicyXml $sc.Arch }
    }

    $prm = @{
        Disk = $dev.Number; Layout = $layout; Kind = $sc.Kind; Scheme = $scheme; FS = $fs
        Cluster = $ClusterVals[[math]::Max(0, $dropCluster.SelectedIndex)]; Label = $label; Quick = $tgQuick.Checked
        ImagePath = $App.ImagePath; IsIso = $App.IsIso; IsWim = [bool]$sc.IsWim; WimInfo = $sc.WimInfo; InstallRel = $sc.InstallRel
        Index = 0; ImageSize = 0
        UnattendXml = $xml; OfflineXml = $off; CustomXml = $custom
        AutoCmd = [bool]($ux -and $mode -eq 'setup' -and $ux.Req); AutoCmdB64 = $AutoCmdB64
        BootWimBypass = [bool]($ux -and $mode -eq 'setup' -and $ux.Req)
        UefiB64 = $UefiNtfsB64; UefiSha = $UefiNtfsSha256
        Arch = $sc.Arch; AppVersion = $AppVersion; Extras = $null; XpTimeout = [int]$App.XpTimeout; XpMainName = (Get-XpMainName)
        DrvOn = [bool]($ux -and $ux.Drivers); DrvHost = [bool]($ux -and $ux.Drivers -and $ux.DrvHost); DrvPath = $null
    }
    if ($prm.DrvOn -and -not $prm.DrvHost) { $prm.DrvPath = $ux.DrvPath }
    if ($ed) { $prm.Index = $ed.Index; $prm.ImageSize = $ed.Size }
    if ($extras.Count) {
        $prm.Extras = @(ConvertTo-XpParams $extras $App.XpDefault)
        Set-XpMenuNames $prm.Extras
    }

    $opts = @()
    if ($ux) {
        $opts = @(foreach ($k in 'Req', 'MSA', 'Local', 'Regional', 'Privacy', 'BitLocker', 'San', 'Drivers', 'Custom') { if ($ux[$k]) { $k } })
        if ($ux.Local) { $opts = $opts -replace '^Local$', ('Local(' + $ux.LocalName + ')') }
        if ($ux.Drivers) { $dn = 'host'; if (-not $ux.DrvHost) { $dn = $ux.DrvPath }; $opts = $opts -replace '^Drivers$', ('Drivers(' + $dn + ')') }
    }
    if (-not $opts.Count) { $opts = @(T 'logNone') }
    $layName = @{ dual = (T 'layDual'); uefintfs = (T 'layUefi'); wtg = (T 'modeWTG') }[$layout]
    Write-Log '------------------------------------------------------------'
    Write-Log (T 'logDev' $dev.Display)
    Write-Log (T 'logMode' $segMode.SelectedIndex $layName $scheme $fs $dropCluster.SelectedText $label $prm.Quick)
    if ($mode -eq 'wtg' -and $ed) { Write-Log (T 'logEdition' $ed.Name $ed.Index) }
    Write-Log (T 'logUx' ($opts -join ', '))
    foreach ($x in @($prm.Extras)) { if ($x) { foreach ($e in $x.Entries) { Write-Log (T 'logXpPlan' $e.Menu $e.Fw.ToUpperInvariant() $e.Arch $e.Wim $x.Path) } } }

    Set-Busy $true
    Set-Status (T 'stPrepare')
    Start-Worker $WorkerProcess $prm $OnProcessDone
}

# empty drive: the UEFI:NTFS layout (hidden UEFI:NTFS partition + empty NTFS/exFAT partition), nothing copied
function Start-CreateEmpty($Dev) {
    if ((Show-Msg (T 'warnErase' (Get-EraseText $Dev)) 'warn' 'OKCancel' (T 'btnContinue')) -ne 'OK') { return }
    $fs = 'NTFS'; if ($segFS.SelectedIndex -eq 1) { $fs = 'exFAT' }
    $label = $fldLabel.Text.Trim(); if (-not $label) { $label = 'WINBOOT' }
    $maxLen = 32; if ($fs -eq 'exFAT') { $maxLen = 15 }
    if ($label.Length -gt $maxLen) { $label = $label.Substring(0, $maxLen) }
    $scheme = 'MBR'; if ($segScheme.SelectedIndex -eq 1) { $scheme = 'GPT' }
    $prm = @{
        Disk = $Dev.Number; Layout = 'uefintfs'; Kind = 'empty'; Scheme = $scheme; FS = $fs
        Cluster = $ClusterVals[[math]::Max(0, $dropCluster.SelectedIndex)]; Label = $label; Quick = $tgQuick.Checked
        ImagePath = $null; IsIso = $false; InstallRel = $null; Index = 0; ImageSize = 0
        UnattendXml = $null; OfflineXml = $null; CustomXml = $null; AutoCmd = $false; AutoCmdB64 = $null; BootWimBypass = $false
        UefiB64 = $UefiNtfsB64; UefiSha = $UefiNtfsSha256
        Arch = $null; AppVersion = $AppVersion; Extras = $null; XpTimeout = 0; XpMainName = $null
    }
    Write-Log '------------------------------------------------------------'
    Write-Log (T 'logDev' $Dev.Display)
    Write-Log (T 'logMode' (T 'tgEmpty') (T 'layUefi') $scheme $fs $dropCluster.SelectedText $label $prm.Quick)
    Set-Busy $true
    Set-Status (T 'stPrepare')
    Start-Worker $WorkerProcess $prm $OnProcessDone
}

$OnProcessDone = {
    $elapsed = ((Get-Date) - $App.JobStart).ToString('hh\:mm\:ss')
    Set-Busy $false
    $lblDetail.Text = ''
    switch ($sync.Result) {
        'ok' {
            $bar.Value = 100
            Write-Log (T 'logDone' $elapsed)
            [System.Media.SystemSounds]::Asterisk.Play()
            Refresh-Devices -KeepStatus
            $txt = T 'stDone'; if ($sync.DoneText) { $txt = [string]$sync.DoneText }
            $col = [W10SD.Theme]::Ok; if ($sync.DoneWarn) { $col = [W10SD.Theme]::Warn }
            Set-Status $txt $col
            $lblTime.Text = $elapsed
            if ($sync.DoneMsg) { $k = 'info'; if ($sync.DoneWarn) { $k = 'warn' }; [void](Show-Msg ([string]$sync.DoneMsg) $k) }
        }
        'cancel' {
            $bar.Value = 0
            Refresh-Devices -KeepStatus
            Set-Status (T 'stCancelled') ([W10SD.Theme]::Warn)
        }
        default {
            $bar.Error = $true
            Refresh-Devices -KeepStatus
            Set-Status (T 'stFailed') ([W10SD.Theme]::Danger)
            $lblDetail.Text = [string]$sync.Error
            [void](Show-Msg ([string]$sync.Error) 'error')
        }
    }
    if ($App.CloseAfter) { $Form.Close() }
}
#endregion

#region ---------------------------------------------------------------- Timers and events
$JobTimer = New-Object System.Windows.Forms.Timer -Property @{ Interval = 100 }
$JobTimer.Add_Tick({
    Read-LogQueue
    $pct = [double]$sync.Percent
    if ($pct -lt 0) { $bar.Marquee = $true }
    else { $bar.Marquee = $false; $bar.Value = $pct }
    if ($sync.Status -and -not $sync.Cancel) { Set-Status $sync.Status }
    if (-not $sync.Cancel) { $lblDetail.Text = [string]$sync.Detail }
    $t = ((Get-Date) - $App.JobStart).ToString('hh\:mm\:ss')
    if ($pct -ge 0) { $t = ('{0:N1}%   {1}' -f $pct, $t) }
    $lblTime.Text = $t
    if ($sync.Done) {
        $JobTimer.Stop()
        $w = $App.Worker
        try { [void]$w.PS.EndInvoke($w.Handle) } catch { Write-Log $_.Exception.Message }
        foreach ($er in $w.PS.Streams.Error) { Write-Log ('PS: ' + $er) }
        $w.PS.Dispose(); $w.RS.Close(); $w.RS.Dispose()
        $App.Worker = $null
        Read-LogQueue
        & $App.OnDone
    }
})

$DevTimer = New-Object System.Windows.Forms.Timer -Property @{ Interval = 700 }
$DevTimer.Add_Tick({
    $ev = @(Get-Event -SourceIdentifier 'W10SDDevChange' -ErrorAction SilentlyContinue)
    if ($ev.Count) { $ev | Remove-Event -ErrorAction SilentlyContinue; $App.DevPending = Get-Date }
    if ($App.DevPending -and -not $App.Busy -and ((Get-Date) - $App.DevPending).TotalMilliseconds -gt 1500) {
        $App.DevPending = $null
        Refresh-Devices
    }
})

$btnBrowse.Add_Click({ Select-Image })
$btnFolder.Add_Click({ Select-ImageFolder })
$btnTools.Add_Click({ $ToolsMenu.Show($btnTools, (New-Object System.Drawing.Point(0, ($btnTools.Height + (P 2))))) })

# files dropped from Explorer: on the main window the source image (one ISO, install.wim/esd or folder), on an open
# dialog that takes them (extra ISOs) its list
[W10SD.FileDrop]::add_Dropped({
    param($s, $e)
    $files = @($e.Files)
    if ($App.DropTo -and $e.Form -eq $App.DropTo.Form) { & $App.DropTo.Add $files; return }
    if ($e.Form -ne $Form -or $App.Busy) { return }
    # a dialog is open over the main window
    foreach ($f in @([System.Windows.Forms.Application]::OpenForms)) { if ($f -ne $Form -and $f.Modal) { return } }
    if ($files.Count -ne 1) { [void](Show-Msg (T 'errDropOne') 'error'); return }
    $Form.Activate()
    Open-Image $files[0]
})
$Form.Add_Shown({ [W10SD.FileDrop]::Enable($Form) })
$btnRefresh.Add_Click({ Refresh-Devices })
$btnExtras.Add_Click({ Show-XpDialog })
$btnIso.Add_Click({ Start-IsoCreate })
$dropDevice.add_Changed({ Update-DeviceInfo; Update-Rules })
$tgHDD.add_CheckedChanged({ Set-Setting 'ListHDD' ([int]$tgHDD.Checked); if ($Form.IsHandleCreated) { Refresh-Devices } })
$tgVHD.add_CheckedChanged({ Set-Setting 'ListVHD' ([int]$tgVHD.Checked); if ($Form.IsHandleCreated) { Refresh-Devices } })
$segMode.add_Changed({ Update-Rules })
$segLayout.add_Changed({ Update-Rules })
$tgEmpty.add_CheckedChanged({
    if ($tgEmpty.Checked -and -not $fldLabel.Text.Trim()) { $fldLabel.Text = 'WINBOOT' }
    if (-not $App.Busy) {
        if ($tgEmpty.Checked -or -not $App.Scan) { Set-Status (T 'ready') ([W10SD.Theme]::Ok) }
        else { Set-Status (T 'scanOk' ([IO.Path]::GetFileName([string]$App.ImagePath))) ([W10SD.Theme]::Ok) }
    }
    Update-ImageInfo; Update-Rules
})
$btnStart.Add_Click({ Start-Create })
$btnClose.Add_Click({ if ($App.Busy) { [void](Request-Cancel) } else { $Form.Close() } })
$btnLang.Add_Click({ $LangMenu.Show($btnLang, (New-Object System.Drawing.Point(0, ($btnLang.Height + (P 2))))) })
$btnAbout.Add_Click({ Show-About })
$btnTheme.Add_Click({
    $light = -not [W10SD.Theme]::Light
    [W10SD.Theme]::Switch($light, [System.Windows.Forms.Control[]]@($Form, $LogForm, $LangMenu, $ToolsMenu))
    Set-ThemeGlyph
    Set-Setting 'Theme' $(if ($light) { 'light' } else { 'dark' })
})
$btnLog.Add_Click({
    if ($LogForm.Visible) { $LogForm.Hide(); return }
    if (-not $App.LogShown) {
        $wa = [System.Windows.Forms.Screen]::FromControl($Form).WorkingArea
        $x = [math]::Min($Form.Right + 6, $wa.Right - $LogForm.Width)
        $LogForm.Location = New-Object System.Drawing.Point($x, $Form.Top)
        $App.LogShown = $true
    }
    $LogForm.Show()
    $LogBox.SelectionStart = $LogBox.TextLength; $LogBox.ScrollToCaret()
})

$Form.Add_FormClosing({
    param($o, $e)
    if ($App.Busy) {
        $e.Cancel = $true
        if (Request-Cancel) { $App.CloseAfter = $true }
        return
    }
    $DevTimer.Stop(); $JobTimer.Stop()
    try { Unregister-Event -SourceIdentifier 'W10SDDevChange' -ErrorAction SilentlyContinue } catch {}
})
#endregion

#region ---------------------------------------------------------------- Start
Apply-Language
Refresh-Devices

try {
    Register-WmiEvent -Query 'SELECT * FROM Win32_DeviceChangeEvent WHERE EventType = 2 OR EventType = 3' -SourceIdentifier 'W10SDDevChange' -ErrorAction Stop | Out-Null
} catch {}
$DevTimer.Start()

Write-Log (T 'logStart' $AppName $AppVersion ([Environment]::OSVersion.Version))

[void]$Form.ShowDialog()
$Form.Dispose()
#endregion
