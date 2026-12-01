@echo off
chcp 65001 >nul
title Dong goi tien ich Tom tat CLS
set "BAT_FILE=%~f0"
set "ROOT_DIR=%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$c = Get-Content -LiteralPath $env:BAT_FILE -Raw -Encoding UTF8; $i = $c.IndexOf('#___PS_' + 'START___'); if ($i -lt 0) { Write-Host 'Loi: khong tim thay doan script PowerShell!' -ForegroundColor Red; exit 1 }; & ([scriptblock]::Create($c.Substring($i)))"
echo.
pause
exit /b

#___PS_START___
$ErrorActionPreference = 'Stop'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[Console]::InputEncoding  = $utf8NoBom
[Console]::OutputEncoding = $utf8NoBom

try {
    $rootDir = $env:ROOT_DIR.TrimEnd('\')
    $clsDir  = Join-Path $rootDir 'cls-auto'

    # Neu dat DongGoi_CLS.bat truc tiep ben trong thu muc cls-auto
    if (-not (Test-Path -LiteralPath (Join-Path $clsDir 'manifest.json'))) {
        if (Test-Path -LiteralPath (Join-Path $rootDir 'manifest.json')) {
            $clsDir  = $rootDir
            $rootDir = Split-Path -Parent $rootDir
        } else {
            throw "Khong tim thay 'cls-auto\manifest.json' tai: $rootDir"
        }
    }

    $manifestPath = Join-Path $clsDir 'manifest.json'
    $popupPath    = Join-Path $clsDir 'popup.html'
    $mainJsPath   = Join-Path $rootDir 'main.js'
    $zipPath      = Join-Path $rootDir 'cls-auto.zip'
    $backupDir    = Join-Path $rootDir '_backup_cls'

    Write-Host '=====================================================' -ForegroundColor Cyan
    Write-Host '          DONG GOI TIEN ICH TOM TAT CLS              ' -ForegroundColor Cyan
    Write-Host '=====================================================' -ForegroundColor Cyan
    Write-Host "Thu muc nguon : $clsDir"
    Write-Host "Tep dich      : $zipPath"
    Write-Host ''

    # 1. Kiem tra cac tep cot loi trong cls-auto
    $requiredFiles = @(
        'manifest.json',
        'background.js',
        'shared_cls.js',
        'his_xhr_hook.js',
        'his_watcher.js',
        'offscreen.html',
        'offscreen.js',
        'lib\pdf.min.js',
        'lib\pdf.worker.min.js',
        'popup.html',
        'bridge.js',
        'icon.png'
    )

    $missing = @()
    foreach ($rel in $requiredFiles) {
        if (-not (Test-Path -LiteralPath (Join-Path $clsDir $rel))) {
            $missing += $rel
        }
    }

    if ($missing.Count -gt 0) {
        Write-Host '[CANH BAO] Thieu cac tep sau trong cls-auto:' -ForegroundColor Yellow
        foreach ($m in $missing) { Write-Host "  - $m" -ForegroundColor Yellow }
        $ansMiss = Read-Host 'Van tiep tuc dong goi? (Y/N)'
        if ($ansMiss -notmatch '^[Yy]$') {
            Write-Host 'Da huy dong goi.' -ForegroundColor Yellow
            exit 0
        }
    }

    # 2. Doc va kiem tra phien ban hien tai
    $manifestRaw = [System.IO.File]::ReadAllText($manifestPath, $utf8NoBom)
    try {
        $manifestObj = $manifestRaw | ConvertFrom-Json
    } catch {
        throw "manifest.json bi loi cu phap JSON: $($_.Exception.Message)"
    }

    $oldVer = [string]$manifestObj.version
    if (-not $oldVer) { throw 'Khong doc duoc truong "version" trong manifest.json.' }

    # Goi y tang so phien ban cuoi (vd 2.0.9 -> 2.0.10)
    $parts = $oldVer.Split('.')
    $suggestedVer = $oldVer
    $lastNum = 0
    if ([int]::TryParse($parts[$parts.Length - 1], [ref]$lastNum)) {
        $parts[$parts.Length - 1] = [string]($lastNum + 1)
        $suggestedVer = $parts -join '.'
    }

    Write-Host "Phien ban hien tai : $oldVer" -ForegroundColor Green
    $inputVer = (Read-Host "Nhap phien ban moi (Enter = giu $oldVer, go 'n' = $suggestedVer)").Trim()

    if ([string]::IsNullOrWhiteSpace($inputVer)) {
        $newVer = $oldVer
    } elseif ($inputVer -match '^[Nn]$') {
        $newVer = $suggestedVer
    } else {
        $newVer = $inputVer
    }

    if ($newVer -notmatch '^\d+(\.\d+){1,3}$') {
        throw "Phien ban '$newVer' khong hop le (can dang X.Y hoac X.Y.Z)."
    }

    # Chong ha cap phien ban ngoai y muon
    if ([version]$newVer -lt [version]$oldVer) {
        Write-Host "[CANH BAO] Phien ban moi ($newVer) NHO HON hien tai ($oldVer)!" -ForegroundColor Red
        $ansDown = Read-Host 'Ban co chac chan muon ha cap? (Y/N)'
        if ($ansDown -notmatch '^[Yy]$') {
            Write-Host 'Da huy dong goi.' -ForegroundColor Yellow
            exit 0
        }
    }

    # 3. Dong bo phien ban vao manifest.json, popup.html va main.js
    if ($newVer -ne $oldVer) {
        $escOld = [regex]::Escape($oldVer)

        # 3a. manifest.json
        $newManifestRaw = [regex]::Replace(
            $manifestRaw,
            '("version"\s*:\s*")([^"]+)(")',
            { param($m) $m.Groups[1].Value + $newVer + $m.Groups[3].Value },
            1
        )
        $null = $newManifestRaw | ConvertFrom-Json
        [System.IO.File]::WriteAllText($manifestPath, $newManifestRaw, $utf8NoBom)
        Write-Host "  [OK] Cap nhat manifest.json -> $newVer" -ForegroundColor Green

        # 3b. popup.html
        if (Test-Path -LiteralPath $popupPath) {
            $popupRaw = [System.IO.File]::ReadAllText($popupPath, $utf8NoBom)
            $popupNew = [regex]::Replace($popupRaw, "(?<![0-9.])$escOld(?![0-9.])", $newVer)
            if ($popupNew -ne $popupRaw) {
                [System.IO.File]::WriteAllText($popupPath, $popupNew, $utf8NoBom)
                Write-Host "  [OK] Cap nhat popup.html -> $newVer" -ForegroundColor Green
            }
        }

        # 3c. main.js (chi sua tren cac dong khai bao phien ban / link cls-auto.zip)
        if (Test-Path -LiteralPath $mainJsPath) {
            $mainLines = [System.IO.File]::ReadAllLines($mainJsPath, $utf8NoBom)
            $mainChanged = $false
            for ($idx = 0; $idx -lt $mainLines.Length; $idx++) {
                $ln = $mainLines[$idx]
                if ($ln -match "(?i)(version|ext_ver|cls-auto|\.zip|v$escOld)") {
                    $updatedLn = [regex]::Replace($ln, "(?<![0-9.])$escOld(?![0-9.])", $newVer)
                    if ($updatedLn -ne $ln) {
                        $mainLines[$idx] = $updatedLn
                        $mainChanged = $true
                    }
                }
            }
            if ($mainChanged) {
                [System.IO.File]::WriteAllText($mainJsPath, ($mainLines -join "`r`n"), $utf8NoBom)
                Write-Host "  [OK] Cap nhat main.js -> $newVer" -ForegroundColor Green
            }
        }
    }

    # 4. Sao luu cls-auto.zip cu (neu co)
    if (Test-Path -LiteralPath $zipPath) {
        if (-not (Test-Path -LiteralPath $backupDir)) {
            $null = New-Item -ItemType Directory -Path $backupDir -Force
        }
        $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
        $bakFile = Join-Path $backupDir "cls-auto_v${oldVer}_${stamp}.zip"
        Copy-Item -LiteralPath $zipPath -Destination $bakFile -Force
        Write-Host "  [OK] Da sao luu ban cu: _backup_cls\$(Split-Path -Leaf $bakFile)" -ForegroundColor DarkGray
    }

    # 5. Quet toan bo tep trong cls-auto (bao gom thu muc con nhu lib\) va loai tep rac
    $skipExts   = @('.bak', '.tmp', '.log', '.zip', '.bat', '.cmd', '.ps1')
    $skipNames  = @('thumbs.db', '.ds_store', 'desktop.ini')
    $skipDirRe  = '(^|\\)(\.git|node_modules|_backup[^\\]*)(\\|$)'
    $skipNameRe = '(?i)(_backup|_old| - copy\b)'

    $allFiles = Get-ChildItem -LiteralPath $clsDir -Recurse -File | Where-Object {
        $rel = $_.FullName.Substring($clsDir.Length).TrimStart('\')
        $ext = $_.Extension.ToLowerInvariant()
        $nm  = $_.Name.ToLowerInvariant()
        (-not ($rel -match $skipDirRe)) -and
        (-not ($skipExts -contains $ext)) -and
        (-not ($skipNames -contains $nm)) -and
        (-not ($_.Name -match $skipNameRe))
    } | Sort-Object FullName

    if ($allFiles.Count -eq 0) {
        throw "Khong co tep nao hop le trong '$clsDir' de dong goi."
    }

    # 6. Nen thanh cls-auto.zip (giu nguyen cau truc thu muc, dung dau '/' chuan)
    Add-Type -AssemblyName System.IO.Compression
    Add-Type -AssemblyName System.IO.Compression.FileSystem

    if (Test-Path -LiteralPath $zipPath) {
        Remove-Item -LiteralPath $zipPath -Force
    }

    # Doi thanh $true neu muon ben trong cls-auto.zip co them thu muc boc ngoai "cls-auto/"
    $wrapInFolder = $false

    Write-Host ''
    Write-Host "Dang nen $($allFiles.Count) tep vao cls-auto.zip..." -ForegroundColor Cyan

    $zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($f in $allFiles) {
            $rel = $f.FullName.Substring($clsDir.Length).TrimStart('\').Replace('\', '/')
            $entryName = if ($wrapInFolder) { "cls-auto/$rel" } else { $rel }
            $null = [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $zip,
                $f.FullName,
                $entryName,
                [System.IO.Compression.CompressionLevel]::Optimal
            )
            Write-Host "  + $entryName" -ForegroundColor Gray
        }
    } finally {
        $zip.Dispose()
    }

    $zipSizeKB = [math]::Round((Get-Item -LiteralPath $zipPath).Length / 1KB, 1)
    Write-Host ''
    Write-Host "HOAN TAT! Da dong goi cls-auto.zip (v$newVer - $($allFiles.Count) tep - $zipSizeKB KB)" -ForegroundColor Green

    # 7. Tuy chon day len GitHub
    $gitCmd = Get-Command git -ErrorAction SilentlyContinue
    if ($gitCmd -and (Test-Path -LiteralPath (Join-Path $rootDir '.git'))) {
        Write-Host ''
        $ansGit = Read-Host 'Day ban cap nhat len GitHub luon khong? (Y/N)'
        if ($ansGit -match '^[Yy]$') {
            Push-Location -LiteralPath $rootDir
            try {
                $toStage = @('cls-auto', 'cls-auto.zip')
                if (Test-Path -LiteralPath $mainJsPath) { $toStage += 'main.js' }

                & git add -- @toStage
                $status = & git status --porcelain -- @toStage
                if (-not $status) {
                    Write-Host 'Khong co thay doi moi de commit.' -ForegroundColor Yellow
                } else {
                    $defMsg = "Release CLS extension v$newVer"
                    $msg = (Read-Host "Nhap mo ta commit (Enter = '$defMsg')").Trim()
                    if (-not $msg) { $msg = $defMsg }

                    & git commit -m $msg
                    if ($LASTEXITCODE -ne 0) { throw 'git commit that bai.' }

                    & git push
                    if ($LASTEXITCODE -ne 0) { throw 'git push that bai.' }

                    Write-Host '[OK] Da day len GitHub thanh cong!' -ForegroundColor Green
                }
            } finally {
                Pop-Location
            }
        }
    }
} catch {
    Write-Host ''
    Write-Host "[LOI] $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}