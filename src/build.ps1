# Builds WinBoot-Studio.bat from the parts in this folder.
#
#   WinBoot-Studio.bat is a GENERATED file. To change the program, edit the parts in src\ and run this script:
#       launcher.bat         batch start-up lines (hybrid batch + PowerShell)
#       app.ps1              the program (PowerShell): window logic, worker, unattend files
#       ui.cs                window controls and theme (C#, compiled in memory when the program starts)
#       lang\*.ini           the texts, one file per language (en.ini is the base); all of them are embedded
#       data\auto.cmd        Windows 11 upgrade helper (AveYo / lzw29107, MediaCreationTool.bat)
#       data\uefi-ntfs.img   UEFI:NTFS boot partition image (Pete Batard, GPLv2+), unmodified copy from Rufus
#
#   Adding a language: copy lang\en.ini to lang\<code>.ini (de.ini, fr.ini, pt-br.ini ...), translate the values, run this script.
#   Usage:  powershell -ExecutionPolicy Bypass -File src\build.ps1 [-Out <path>] [-NoPause]
param([string]$Out = '', [switch]$NoPause)
$ErrorActionPreference = 'Stop'
$d = Split-Path -Parent $MyInvocation.MyCommand.Path
if (-not $Out) { $Out = Join-Path (Split-Path -Parent $d) 'WinBoot-Studio.bat' }

# SHA-256 of https://github.com/pbatard/rufus/raw/master/res/uefi/uefi-ntfs.img that this program was tested with
$UefiNtfsSha256 = '72683fa1250eeea772d3399277b434d4e55ba8dd0dc926e52d817e701fc2eb9e'

# keeps the window open when started by double-click (parent = Explorer), so the messages can be read
function Wait-IfDoubleClicked {
    if ($NoPause) { return }
    $fromExplorer = $true
    try {
        $me = Get-CimInstance Win32_Process -Filter "ProcessId=$PID"
        $parent = Get-CimInstance Win32_Process -Filter "ProcessId=$($me.ParentProcessId)"
        if ($parent -and $parent.Name -ne 'explorer.exe') { $fromExplorer = $false }
    } catch { }
    if ($fromExplorer) {
        Write-Host
        Write-Host 'Press any key to close this window...'
        try { [void][Console]::ReadKey($true) } catch { }
    }
}

function Read-Src([string]$Name) {
    $f = Join-Path $d $Name
    if (-not (Test-Path -LiteralPath $f)) { throw "Missing source file: $f" }
    Write-Host ('  read    {0,-20} {1,9:N0} bytes' -f $Name, (Get-Item -LiteralPath $f).Length)
    return [IO.File]::ReadAllText($f, [Text.Encoding]::UTF8)
}

function To-Base64Lines([byte[]]$Bytes) { return [Convert]::ToBase64String($Bytes, [Base64FormattingOptions]::InsertLineBreaks) }

# lang\<code>.ini -> ordered key/value table
function Read-LangFile([IO.FileInfo]$File) {
    $map = [ordered]@{}
    $lines = [IO.File]::ReadAllLines($File.FullName, [Text.Encoding]::UTF8)
    $n = 0
    while ($n -lt $lines.Count) {
        $line = $lines[$n]; $n++
        $l = $line.Trim()
        if ($l.Length -eq 0 -or $l.StartsWith(';') -or $l.StartsWith('#')) { continue }
        $i = $l.IndexOf('=')
        if ($i -lt 1) { throw "$($File.Name) line ${n}: expected 'key = value'" }
        $key = $l.Substring(0, $i).Trim()
        $val = $l.Substring($i + 1).Trim()
        if ($key -cnotmatch '^[A-Za-z0-9_]+$') { throw "$($File.Name) line ${n}: bad key '$key' (letters, digits and _ only)" }
        if ($map.Contains($key)) { throw "$($File.Name) line ${n}: key '$key' appears twice" }
        if ($val -eq '<<<') {
            # multi-line value, up to a line that holds only >>>
            $start = $n; $buf = New-Object Collections.Generic.List[string]
            while ($true) {
                if ($n -ge $lines.Count) { throw "$($File.Name) line ${start}: '$key = <<<' is not closed with a '>>>' line" }
                $ml = $lines[$n]; $n++
                if ($ml.Trim() -eq '>>>') { break }
                $buf.Add($ml.TrimEnd())
            }
            $map[$key] = ($buf -join "`n")
            continue
        }
        if ($val.Length -ge 2 -and $val.StartsWith('"') -and $val.EndsWith('"')) { $val = $val.Substring(1, $val.Length - 2) }
        $map[$key] = $val.Replace('\n', "`n")
    }
    return $map
}

# the {0} {1} ... placeholders used in a text
function Get-Holes([string]$s) { return @([regex]::Matches($s, '\{(\d+)[^}]*\}') | ForEach-Object { [int]$_.Groups[1].Value } | Sort-Object -Unique) }

$warnings = 0
try {
    Write-Host 'WinBoot Studio build'
    Write-Host '--------------------'
    Write-Host "Sources : $d"
    Write-Host "Output  : $Out"
    Write-Host

    Write-Host '[1/5] Reading the parts'
    $launcher = Read-Src 'launcher.bat'
    $app      = Read-Src 'app.ps1'
    $ui       = Read-Src 'ui.cs'
    if ($ui -match "(?m)^'@") { throw "ui.cs: a line must not start with '@ (it would end the PowerShell here-string)" }
    $verMatch = [regex]::Match($app, "(?m)^\`$AppVersion\s*=\s*'([^']+)'")
    if (-not $verMatch.Success) { throw 'app.ps1: $AppVersion not found' }

    Write-Host '[2/5] Reading the language files'
    $langDir = Join-Path $d 'lang'
    $files = @(Get-ChildItem -LiteralPath $langDir -Filter '*.ini' -File | Sort-Object Name)
    if (-not ($files | Where-Object { $_.Name -eq 'en.ini' })) { throw "Missing language file: $langDir\en.ini (English is the base language)" }
    $langs = [ordered]@{}
    foreach ($f in @($files | Where-Object { $_.Name -eq 'en.ini' }) + @($files | Where-Object { $_.Name -ne 'en.ini' })) {
        $code = $f.BaseName.ToLowerInvariant()
        if ($code -cnotmatch '^[a-z]{2,3}(-[a-z0-9]{2,8})?$') { throw "Bad language file name '$($f.Name)' (use a language code such as en.ini, tr.ini, de.ini, pt-br.ini)" }
        $langs[$code] = Read-LangFile $f
    }
    $en = $langs['en']
    foreach ($code in $langs.Keys) {
        $m = $langs[$code]
        if (-not $m.Contains('langName') -or -not $m['langName']) { throw "$code.ini: 'langName' (the name of the language, shown in the menu) is missing" }
        $missing = @($en.Keys | Where-Object { -not $m.Contains($_) })
        $unknown = @($m.Keys | Where-Object { -not $en.Contains($_) })
        foreach ($k in $unknown) { throw "$code.ini: unknown key '$k' (not in en.ini)" }
        foreach ($k in $m.Keys) {
            $a = (Get-Holes $en[$k]) -join ','; $b = (Get-Holes $m[$k]) -join ','
            if ($a -ne $b) { Write-Host "  WARNING $code.ini: '$k' uses {$b} but en.ini uses {$a}" -ForegroundColor Yellow; $warnings++ }
        }
        $note = ''
        if ($missing.Count) { $note = "  ($($missing.Count) missing, English is used for: $(($missing | Select-Object -First 6) -join ', ')$(if ($missing.Count -gt 6) { ' ...' }))"; $warnings++ }
        Write-Host ('  {0,-6} {1,-16} {2,4} texts{3}' -f $code, $m['langName'], $m.Count, $note)
    }

    Write-Host '[3/5] Reading the embedded data'
    $auto = [IO.File]::ReadAllBytes((Join-Path $d 'data\auto.cmd'))
    Write-Host ('  read    {0,-20} {1,9:N0} bytes' -f 'data\auto.cmd', $auto.Length)
    $img = [IO.File]::ReadAllBytes((Join-Path $d 'data\uefi-ntfs.img'))
    Write-Host ('  read    {0,-20} {1,9:N0} bytes' -f 'data\uefi-ntfs.img', $img.Length)
    $sha = -join ([Security.Cryptography.SHA256]::Create().ComputeHash($img) | ForEach-Object { $_.ToString('x2') })
    if ($sha -ne $UefiNtfsSha256) {
        throw "data\uefi-ntfs.img is not the tested UEFI:NTFS image (SHA-256 $sha). If you updated it on purpose, test it and change `$UefiNtfsSha256 in build.ps1."
    }
    $ms = New-Object IO.MemoryStream
    $gz = New-Object IO.Compression.GZipStream($ms, [IO.Compression.CompressionMode]::Compress)
    $gz.Write($img, 0, $img.Length); $gz.Dispose()
    $imgB64 = To-Base64Lines $ms.ToArray()

    Write-Host '[4/5] Putting it together'
    $sb = New-Object Text.StringBuilder
    foreach ($code in $langs.Keys) {
        [void]$sb.Append("`$Lang['$code'] = @{`n")
        foreach ($k in $langs[$code].Keys) {
            $v = ([string]$langs[$code][$k]).Replace("'", "''")
            [void]$sb.Append("    $k = '$v'`n")
        }
        [void]$sb.Append("}`n")
    }
    $parts = [ordered]@{
        '@@LANGUAGES@@'        = $sb.ToString().TrimEnd("`n")
        '@@UI_CS@@'            = $ui.TrimEnd("`r", "`n")
        '@@AUTOCMD_BASE64@@'   = (To-Base64Lines $auto)
        '@@UEFINTFS_SHA256@@'  = $sha
        '@@UEFINTFS_BASE64@@'  = $imgB64
    }
    $outText = $app
    foreach ($k in $parts.Keys) {
        $hits = ([regex]::Matches($outText, [regex]::Escape($k))).Count
        if ($hits -ne 1) { throw "app.ps1: placeholder $k found $hits time(s), expected exactly once" }
        $outText = $outText.Replace($k, $parts[$k])
    }
    # Build pure-ASCII escaped hashtable of errIntegrity messages for all languages (safe for cmd.exe on any codepage)
    $imParts = New-Object Collections.Generic.List[string]
    foreach ($code in $langs.Keys) {
        $raw = if ($langs[$code].Contains('errIntegrity')) { [string]$langs[$code]['errIntegrity'] } else { [string]$en['errIntegrity'] }
        $eb = New-Object Text.StringBuilder
        foreach ($ch in $raw.ToCharArray()) {
            $cp = [int]$ch
            if ($ch -eq '\')     { [void]$eb.Append('\\') }
            elseif ($ch -eq "`n") { [void]$eb.Append('\n') }
            elseif ($ch -eq "`r") { }
            elseif ($ch -eq "'") { [void]$eb.Append("''") }
            elseif ($ch -eq '"' -or $ch -eq '%' -or $cp -gt 127) { [void]$eb.Append(('\u{0:x4}' -f $cp)) }
            else { [void]$eb.Append($ch) }
        }
        $imParts.Add("'$code'='$($eb.ToString())'")
    }
    $imLiteral = '@{' + ($imParts -join ';') + '}'

    $bodyNorm = ("`n" + $outText) -replace "`r`n", "`n" -replace "`r", "`n"
    $scriptSha = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($bodyNorm))).Replace('-', '').ToLowerInvariant()
    if (([regex]::Matches($launcher, '@@SCRIPT_SHA256@@')).Count -ne 1) { throw 'launcher.bat: placeholder @@SCRIPT_SHA256@@ expected exactly once' }
    if (([regex]::Matches($launcher, '@@INTEGRITY_MSGS@@')).Count -ne 1) { throw 'launcher.bat: placeholder @@INTEGRITY_MSGS@@ expected exactly once' }
    $launcherOut = $launcher.TrimEnd("`r", "`n").Replace('@@SCRIPT_SHA256@@', $scriptSha).Replace('@@INTEGRITY_MSGS@@', $imLiteral)
    $l3Len = ($launcherOut -split "`r?`n")[2].Length
    if ($l3Len -gt 7500) { throw "launcher.bat line 3 is too long ($l3Len chars; cmd.exe limit is 8191)" }
    $outText = $launcherOut + "`n" + $outText
    $outText = ($outText -replace "`r`n", "`n" -replace "`r", "`n") -replace "`n", "`r`n"

    # Self-verify that the launcher's integrity check matches the assembled file
    $mi = $outText.IndexOf('#>')
    if ($mi -lt 0) { throw 'Internal error: launcher closing #> marker not found' }
    $vb = $outText.Substring($mi + 2).Replace("`r`n", "`n").Replace("`r", "`n")
    $vh = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($vb))).Replace('-', '').ToLowerInvariant()
    if ($vh -ne $scriptSha) { throw "Internal error: self-check SHA-256 mismatch ($vh != $scriptSha)" }

    $tok = $null; $errs = $null
    [void][Management.Automation.Language.Parser]::ParseInput($outText, [ref]$tok, [ref]$errs)
    if ($errs.Count) {
        foreach ($e in ($errs | Select-Object -First 10)) { Write-Host ("  line {0}: {1}" -f $e.Extent.StartLineNumber, $e.Message) -ForegroundColor Red }
        throw "The result has $($errs.Count) PowerShell syntax error(s); nothing was written."
    }

    Write-Host '[5/5] Writing'
    [IO.File]::WriteAllText($Out, $outText, (New-Object Text.UTF8Encoding $false))
    Write-Host ('  wrote   {0}  ({1:N0} bytes, version {2}, {3} language(s))' -f $Out, (Get-Item -LiteralPath $Out).Length, $verMatch.Groups[1].Value, $langs.Count)
    Write-Host ('  sha256  {0}' -f $scriptSha)
    Write-Host
    if ($warnings) { Write-Host "Done with $warnings warning(s)." -ForegroundColor Yellow } else { Write-Host 'Done.' -ForegroundColor Green }
    Wait-IfDoubleClicked
} catch {
    Write-Host
    Write-Host ('BUILD FAILED: ' + $_.Exception.Message) -ForegroundColor Red
    Wait-IfDoubleClicked
    exit 1
}
