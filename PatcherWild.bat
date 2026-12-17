@echo off
chcp 65001 >nul 2>&1
title PatcherWild [LibreWolf + Antigravity]
color 0B
if not "%~1"=="" (
  set "CHOICE=%~1"
  set "WILD_NO_PAUSE=1"
  goto RUN_MODE
)

:MENU
cls
echo ============================================================
echo              PATCHERWILD (LibreWolf + Antigravity)
echo ============================================================
echo.
echo   [1] Пропатчить LibreWolf (автопоиск/установка, скорость, uBlock, SponsorBlock)
echo   [2] Пропатчить Antigravity (фоновый режим, анти-утечки, без поломок)
echo   [3] Пропатчить ВСЁ сразу (1 + 2)
echo   [4] Диагностика LibreWolf + Antigravity
echo   [0] Выход
echo.
set "CHOICE=0"
set /p "CHOICE=Выберите пункт [0-4]: "

if "%CHOICE%"=="1" goto RUN_MODE
if "%CHOICE%"=="2" goto RUN_MODE
if "%CHOICE%"=="3" goto RUN_MODE
if "%CHOICE%"=="4" goto RUN_MODE
if "%CHOICE%"=="0" exit /b 0
goto MENU

:RUN_MODE
echo.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$lines=[System.IO.File]::ReadAllLines('%~f0',[System.Text.Encoding]::UTF8);$idx=[Array]::IndexOf($lines,'###POWERSHELL_START###');$sb=[scriptblock]::Create(($lines[($idx+1)..($lines.Length-1)]-join [Environment]::NewLine));& $sb '%CHOICE%'"
set "RC=%ERRORLEVEL%"
echo.
if not defined WILD_NO_PAUSE pause
if defined WILD_NO_PAUSE exit /b %RC%
goto MENU
goto :EOF

###POWERSHELL_START###
param([string]$Mode)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)

function Write-SafeJsonFile {
    param(
        [Parameter(Mandatory)][string]$TargetPath,
        [Parameter(Mandatory)]$Object
    )
    $json = $Object | ConvertTo-Json -Depth 100 -Compress
    $null = $json | ConvertFrom-Json
    $tmpPath = Join-Path $env:TEMP ("pw_json_" + [Guid]::NewGuid().ToString("N") + ".tmp")
    [System.IO.File]::WriteAllText($tmpPath, $json, (New-Object System.Text.UTF8Encoding($false)))
    $verify = Get-Content -Path $tmpPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($null -eq $verify) {
        Remove-Item -Path $tmpPath -Force -ErrorAction SilentlyContinue
        throw "JSON verification failed for $TargetPath"
    }
    Move-Item -Path $tmpPath -Destination $TargetPath -Force
}

function Find-LibreWolfExe {
    $proc = Get-Process -Name "librewolf" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($proc -and $proc.Path -and (Test-Path $proc.Path)) { return $proc.Path }

    $candidates = @(
        (Join-Path $env:ProgramFiles "LibreWolf\librewolf.exe"),
        (Join-Path ${env:ProgramFiles(x86)} "LibreWolf\librewolf.exe"),
        (Join-Path $env:LOCALAPPDATA "Programs\LibreWolf\librewolf.exe"),
        (Join-Path $env:LOCALAPPDATA "LibreWolf\librewolf.exe")
    )

    $regPaths = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\librewolf.exe",
        "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\librewolf.exe",
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )
    foreach ($rp in $regPaths) {
        Get-ItemProperty -Path $rp -ErrorAction SilentlyContinue | ForEach-Object {
            if ($_.PSObject.Properties['(default)'] -and $_.'(default)' -like '*librewolf.exe') {
                $candidates += $_.'(default)'
            }
            if ($_.DisplayName -like '*LibreWolf*' -and $_.InstallLocation) {
                $candidates += (Join-Path $_.InstallLocation "librewolf.exe")
            }
        }
    }

    $cmd = Get-Command "librewolf.exe" -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source) { $candidates += $cmd.Source }

    foreach ($c in $candidates) {
        if ($c -and (Test-Path $c)) { return $c }
    }
    return $null
}

function Install-LibreWolfIfMissing {
    $exe = Find-LibreWolfExe
    if ($exe) { return $exe }

    Write-Host "[LibreWolf] Не найден на ПК. Пробую автоустановку через winget..." -ForegroundColor Yellow
    $winget = Get-Command "winget.exe" -ErrorAction SilentlyContinue
    if (-not $winget) {
        Write-Host "[!] winget не найден. Установите LibreWolf вручную: https://librewolf.net/installation/windows/" -ForegroundColor Red
        return $null
    }

    & winget install -e --id LibreWolf.LibreWolf --accept-package-agreements --accept-source-agreements --silent
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[!] Ошибка установки LibreWolf через winget (код $LASTEXITCODE)." -ForegroundColor Red
        return $null
    }
    Start-Sleep -Seconds 2
    return (Find-LibreWolfExe)
}

function Update-LibreWolfPolicies {
    param([Parameter(Mandatory)][string]$LwExePath)

    $lwDir = Split-Path -Parent $LwExePath
    $distDir = Join-Path $lwDir "distribution"
    if (-not (Test-Path $distDir)) {
        New-Item -Path $distDir -ItemType Directory -Force | Out-Null
    }
    $polPath = Join-Path $distDir "policies.json"

    $polObj = $null
    if (Test-Path $polPath) {
        try {
            $polObj = Get-Content -Path $polPath -Raw -Encoding UTF8 | ConvertFrom-Json
        } catch {
            $polObj = $null
        }
    }
    if ($null -eq $polObj) {
        $polObj = [PSCustomObject]@{
            policies = [PSCustomObject]@{}
        }
    }
    if (-not $polObj.policies) {
        $polObj | Add-Member -NotePropertyName "policies" -NotePropertyValue ([PSCustomObject]@{}) -Force
    }

    $p = $polObj.policies
    $baseBoolPrefs = @{
        "DisableFirefoxStudies"   = $true
        "DisableTelemetry"        = $true
        "DisableFeedbackCommands" = $true
        "DisablePocket"           = $true
        "NoDefaultBookmarks"      = $true
    }
    foreach ($kv in $baseBoolPrefs.GetEnumerator()) {
        if (-not $p.PSObject.Properties[$kv.Key]) {
            $p | Add-Member -NotePropertyName $kv.Key -NotePropertyValue $kv.Value -Force
        }
    }

    if (-not $p.PSObject.Properties["ExtensionSettings"]) {
        $p | Add-Member -NotePropertyName "ExtensionSettings" -NotePropertyValue ([PSCustomObject]@{}) -Force
    }
    $ext = $p.ExtensionSettings
    $ext | Add-Member -NotePropertyName "uBlock0@raymondhill.net" -NotePropertyValue ([PSCustomObject]@{
        install_url       = "https://addons.mozilla.org/firefox/downloads/latest/uBlock0@raymondhill.net/latest.xpi"
        installation_mode = "normal_installed"
        private_browsing  = $true
    }) -Force
    $ext | Add-Member -NotePropertyName "sponsorBlocker@ajay.app" -NotePropertyValue ([PSCustomObject]@{
        install_url       = "https://addons.mozilla.org/firefox/downloads/latest/sponsorBlocker@ajay.app/latest.xpi"
        installation_mode = "normal_installed"
        private_browsing  = $true
    }) -Force

    if (-not $p.PSObject.Properties["3rdparty"]) {
        $p | Add-Member -NotePropertyName "3rdparty" -NotePropertyValue ([PSCustomObject]@{}) -Force
    }
    if (-not $p.'3rdparty'.PSObject.Properties["Extensions"]) {
        $p.'3rdparty' | Add-Member -NotePropertyName "Extensions" -NotePropertyValue ([PSCustomObject]@{}) -Force
    }
    $tpExt = $p.'3rdparty'.Extensions

    $existingFilters = ""
    $existingImported = @()
    $existingExternal = @()
    if ($tpExt.PSObject.Properties["uBlock0@raymondhill.net"] -and $tpExt.'uBlock0@raymondhill.net'.toOverwrite) {
        $prev = $tpExt.'uBlock0@raymondhill.net'.toOverwrite
        if ($prev.filters) { $existingFilters = [string]$prev.filters }
        if ($prev.importedLists) { $existingImported = @($prev.importedLists) }
        if ($prev.externalFilterLists) { $existingExternal = @($prev.externalFilterLists) }
    }

    $ytBlockStart = "! === WILD YOUTUBE & GLOBAL ADBLOCK START ==="
    $ytBlockEnd   = "! === WILD YOUTUBE & GLOBAL ADBLOCK END ==="
    $ytRules = @(
        $ytBlockStart,
        "! YouTube: полная вырезка рекламы, баннеров, промо и анти-адблок заглушек",
        "youtube.com##ytd-ad-slot-renderer",
        "youtube.com##ytd-in-feed-ad-layout-renderer",
        "youtube.com##ytd-banner-promo-renderer",
        "youtube.com##ytd-statement-banner-renderer",
        "youtube.com##ytd-primetime-promo-renderer",
        "youtube.com##ytd-merch-shelf-renderer",
        "youtube.com##ytd-enforcement-message-view-model",
        "youtube.com##tp-yt-paper-dialog:has(ytd-enforcement-message-view-model)",
        "youtube.com##.ytd-player-legacy-desktop-watch-ads-renderer",
        "youtube.com###player-ads",
        "youtube.com###masthead-ad",
        "youtube.com##.ytp-ad-module",
        "youtube.com##.ytp-ad-overlay-container",
        "youtube.com##.ytp-ad-text-overlay",
        "youtube.com##ytd-engagement-panel-section-list-renderer[target-id=`"engagement-panel-ads`"]",
        "youtube.com##ytd-reel-video-renderer:has(ytd-ad-slot-renderer)",
        "m.youtube.com##ytm-promoted-sparkles-web-renderer",
        "m.youtube.com##ytm-companion-ad-renderer",
        "||doubleclick.net^",
        "||googlesyndication.com^",
        "||googleadservices.com^",
        "||youtube.com/api/stats/ads",
        "||youtube.com/pagead/",
        "||youtube.com/ptracking",
        $ytBlockEnd
    ) -join "`n"

    $cleanPrevFilters = [regex]::Replace($existingFilters, "(?s)\r?\n?! === WILD YOUTUBE & GLOBAL ADBLOCK START ===.*?! === WILD YOUTUBE & GLOBAL ADBLOCK END ===", "").Trim()
    $finalFilters = if ($cleanPrevFilters) { $cleanPrevFilters + "`n`n" + $ytRules + "`n" } else { $ytRules + "`n" }

    $filterLists = @(
        "user-filters",
        "ublock-filters",
        "ublock-badware",
        "ublock-privacy",
        "ublock-quick-fixes",
        "ublock-unbreak",
        "ublock-annoyances",
        "easylist",
        "easyprivacy",
        "urlhaus-1",
        "plowe-0",
        "RUS-0",
        "adguard-generic",
        "adguard-annoyance",
        "adguard-popup-overlays",
        "adguard-cookies"
    )

    $uboOverwrite = [PSCustomObject]@{
        filters             = $finalFilters
        selectedFilterLists = $filterLists
    }
    if ($existingImported.Count -gt 0) { $uboOverwrite | Add-Member -NotePropertyName "importedLists" -NotePropertyValue $existingImported -Force }
    if ($existingExternal.Count -gt 0) { $uboOverwrite | Add-Member -NotePropertyName "externalFilterLists" -NotePropertyValue $existingExternal -Force }

    $tpExt | Add-Member -NotePropertyName "uBlock0@raymondhill.net" -NotePropertyValue ([PSCustomObject]@{
        toOverwrite = $uboOverwrite
    }) -Force

    $prettyJson = $polObj | ConvertTo-Json -Depth 100
    $null = $prettyJson | ConvertFrom-Json
    $tmpPol = Join-Path $env:TEMP ("pw_pol_" + [Guid]::NewGuid().ToString("N") + ".tmp")
    [System.IO.File]::WriteAllText($tmpPol, $prettyJson, (New-Object System.Text.UTF8Encoding($false)))
    Move-Item -Path $tmpPol -Destination $polPath -Force
    Write-Host "  [OK] Обновлён policies.json (uBlock Origin + SponsorBlock + YouTube фильтры)" -ForegroundColor Green
}

function Patch-LibreWolf {
    Write-Host "[LibreWolf] Поиск установки и профилей..." -ForegroundColor Cyan
    $lwExe = Install-LibreWolfIfMissing
    if (-not $lwExe) { return }
    Write-Host ("  [OK] Найден бинарник: " + $lwExe) -ForegroundColor Green

    Update-LibreWolfPolicies -LwExePath $lwExe

    $lwProfilesDir = Join-Path $env:APPDATA "librewolf\Profiles"
    if (-not (Test-Path $lwProfilesDir)) {
        Write-Host "  [INFO] Профили не найдены (чистый ПК). Инициализация профиля..." -ForegroundColor Yellow
        $p = Start-Process -FilePath $lwExe -ArgumentList '-CreateProfile "default-default" -headless' -PassThru -WindowStyle Hidden
        $null = $p.WaitForExit(15000)
    }

    if (-not (Test-Path $lwProfilesDir)) {
        Write-Host "[!] Не удалось создать папку профилей LibreWolf." -ForegroundColor Yellow
        return
    }

    $profiles = @(Get-ChildItem -Path $lwProfilesDir -Directory | Where-Object {
        (Test-Path (Join-Path $_.FullName "prefs.js")) -or
        (Test-Path (Join-Path $_.FullName "times.json")) -or
        ($_.Name -like "*default*")
    })

    if ($profiles.Count -eq 0) {
        Write-Host "[!] Профили LibreWolf не найдены." -ForegroundColor Yellow
        return
    }

    $markerStart = "// === PATCHERWILD LIBREWOLF START ==="
    $markerEnd   = "// === PATCHERWILD LIBREWOLF END ==="
    $patchLines = @(
        $markerStart,
        'user_pref("ui.prefersReducedMotion", 1);',
        'user_pref("toolkit.cosmeticAnimations.enabled", false);',
        'user_pref("browser.tabs.animate", false);',
        'user_pref("browser.fullscreen.animateUp", 0);',
        'user_pref("browser.download.animateNotifications", false);',
        'user_pref("general.smoothScroll", false);',
        'user_pref("layout.css.prefers-reduced-motion.content-override", 1);',
        'user_pref("browser.tabs.hoverPreview.enabled", false);',
        'user_pref("browser.tabs.hoverPreview.showThumbnails", false);',
        'user_pref("findbar.highlightAll", false);',
        'user_pref("gfx.webrender.all", true);',
        'user_pref("gfx.webrender.software", false);',
        'user_pref("gfx.canvas.accelerated", true);',
        'user_pref("layers.gpu-process.enabled", true);',
        'user_pref("layers.gpu-process.force-enabled", true);',
        'user_pref("layers.acceleration.force-enabled", true);',
        'user_pref("media.hardware-video-decoding.enabled", true);',
        'user_pref("media.ffvpx.enabled", true);',
        'user_pref("nglayout.initialpaint.delay", 0);',
        'user_pref("nglayout.initialpaint.delay_in_oopif", 0);',
        'user_pref("content.notify.interval", 100000);',
        'user_pref("content.notify.ontimer", true);',
        'user_pref("content.switch.threshold", 250000);',
        'user_pref("javascript.options.wasm_simd", true);',
        'user_pref("javascript.options.baselinejit", true);',
        'user_pref("javascript.options.ion", true);',
        'user_pref("network.http.http3.enable", true);',
        'user_pref("network.http.http3.enable_0rtt", true);',
        'user_pref("network.http.speculative-parallel-limit", 8);',
        'user_pref("network.http.max-connections", 1800);',
        'user_pref("network.http.max-persistent-connections-per-server", 10);',
        'user_pref("network.dnsCacheEntries", 4000);',
        'user_pref("network.dnsCacheExpiration", 3600);',
        'user_pref("network.predictor.enabled", true);',
        'user_pref("network.predictor.enable-prefetch", true);',
        'user_pref("network.dns.disablePrefetch", false);',
        'user_pref("network.prefetch-next", true);',
        'user_pref("browser.cache.disk.enable", true);',
        'user_pref("browser.cache.disk.smart_size.enabled", false);',
        'user_pref("browser.cache.disk.capacity", 2097152);',
        'user_pref("browser.cache.memory.enable", true);',
        'user_pref("browser.cache.memory.capacity", 524288);',
        'user_pref("browser.cache.memory.max_entry_size", 65536);',
        'user_pref("media.memory_cache_max_size", 131072);',
        'user_pref("dom.ipc.processCount", 8);',
        'user_pref("dom.ipc.processCount.webIsolated", 4);',
        'user_pref("dom.ipc.processPrelaunch.enabled", true);',
        'user_pref("browser.tabs.remote.warmup.enabled", true);',
        'user_pref("browser.tabs.min_inactive_duration_before_unload", 1800000);',
        $markerEnd
    )
    $patchBlock = $patchLines -join "`r`n"

    $patched = 0
    foreach ($prof in $profiles) {
        $ujs = Join-Path $prof.FullName "user.js"
        $content = if (Test-Path $ujs) { Get-Content -Path $ujs -Raw -Encoding UTF8 } else { "" }
        if ($null -eq $content) { $content = "" }
        $oldPattern = "(?s)\r?\n?// === WILD OPTIMIZER PATCH START ===.*?// === WILD OPTIMIZER PATCH END ==="
        $newPattern = "(?s)\r?\n?// === PATCHERWILD LIBREWOLF START ===.*?// === PATCHERWILD LIBREWOLF END ==="
        $cleaned = [regex]::Replace($content, $oldPattern, "")
        $cleaned = [regex]::Replace($cleaned, $newPattern, "").TrimEnd()
        $newContent = if ($cleaned) { $cleaned + "`r`n`r`n" + $patchBlock + "`r`n" } else { $patchBlock + "`r`n" }
        [System.IO.File]::WriteAllText($ujs, $newContent, (New-Object System.Text.UTF8Encoding($false)))
        $patched++
        Write-Host ("  [OK] Профиль пропатчен: " + $prof.Name) -ForegroundColor Green
    }
    Write-Host ("[DONE] LibreWolf: пропатчено профилей: " + $patched + ". Перезапустите браузер для применения.") -ForegroundColor Cyan
}

function Find-AntigravityExe {
    $proc = Get-Process -Name "Antigravity" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($proc -and $proc.Path -and (Test-Path $proc.Path)) { return $proc.Path }

    $candidates = @(
        (Join-Path $env:LOCALAPPDATA "Programs\antigravity\Antigravity.exe"),
        (Join-Path $env:ProgramFiles "Antigravity\Antigravity.exe"),
        (Join-Path ${env:ProgramFiles(x86)} "Antigravity\Antigravity.exe")
    )

    $regPaths = @(
        "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )
    foreach ($rp in $regPaths) {
        Get-ItemProperty -Path $rp -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like "*Antigravity*" } | ForEach-Object {
            if ($_.InstallLocation) { $candidates += (Join-Path $_.InstallLocation "Antigravity.exe") }
        }
    }

    foreach ($c in $candidates) {
        if ($c -and (Test-Path $c)) { return $c }
    }

    $found = Get-ChildItem -Path $env:LOCALAPPDATA, $env:ProgramFiles -Filter "Antigravity.exe" -Recurse -Depth 3 -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { return $found.FullName }
    return $null
}

function Patch-Antigravity {
    Write-Host "[Antigravity] Поиск установки и данных..." -ForegroundColor Cyan
    $agyExe = Find-AntigravityExe
    if (-not $agyExe) {
        Write-Host "[!] Antigravity.exe не найден на этом ПК." -ForegroundColor Yellow
        return
    }
    Write-Host ("  [OK] Найден бинарник: " + $agyExe) -ForegroundColor Green

    $agyDir = Split-Path -Parent $agyExe
    $lsExe = Join-Path $agyDir "resources\bin\language_server.exe"
    if (-not (Test-Path $lsExe)) {
        $lsFound = Get-ChildItem -Path $agyDir -Filter "language_server*.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($lsFound) { $lsExe = $lsFound.FullName } else { $lsExe = $null }
    }

    & powercfg /powerthrottling disable /path "$agyExe" 2>$null | Out-Null
    Write-Host "  [OK] Отключен Windows Power Throttling (EcoQoS) для Antigravity.exe" -ForegroundColor Green
    if ($lsExe) {
        & powercfg /powerthrottling disable /path "$lsExe" 2>$null | Out-Null
        Write-Host ("  [OK] Отключен Power Throttling для " + (Split-Path -Leaf $lsExe)) -ForegroundColor Green
    }

    $runningAgy = @(Get-Process -Name "Antigravity", "language_server" -ErrorAction SilentlyContinue)
    $dataDir = Join-Path $env:APPDATA "Antigravity"
    if (Test-Path $dataDir) {
        if ($runningAgy.Count -gt 0) {
            Write-Host "  [WARN] Antigravity запущен: Preferences и Local State не изменялись во избежание повреждения." -ForegroundColor Yellow
        } else {
            $prefPath = Join-Path $dataDir "Preferences"
            $prefObj = $null
            if (Test-Path $prefPath) {
                try { $prefObj = Get-Content -Path $prefPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { $prefObj = $null }
            }
            if ($null -eq $prefObj) { $prefObj = New-Object PSObject }
            $prefObj | Add-Member -NotePropertyName "background_mode" -NotePropertyValue ([PSCustomObject]@{ enabled = $true }) -Force
            $prefObj | Add-Member -NotePropertyName "hardware_acceleration_mode" -NotePropertyValue ([PSCustomObject]@{ enabled = $true }) -Force
            Write-SafeJsonFile -TargetPath $prefPath -Object $prefObj
            Write-Host "  [OK] Безопасно обновлён Preferences (background_mode + hardware_acceleration_mode)" -ForegroundColor Green

            $lsPath = Join-Path $dataDir "Local State"
            if (Test-Path $lsPath) {
                try {
                    $lsObj = Get-Content -Path $lsPath -Raw -Encoding UTF8 | ConvertFrom-Json
                    if ($null -ne $lsObj) {
                        $lsObj | Add-Member -NotePropertyName "background_mode" -NotePropertyValue ([PSCustomObject]@{ enabled = $true }) -Force
                        if ($lsObj.PSObject.Properties["uninstall_metrics"]) {
                            $lsObj.uninstall_metrics = [PSCustomObject]@{ enabled = $false }
                        }
                        Write-SafeJsonFile -TargetPath $lsPath -Object $lsObj
                        Write-Host "  [OK] Безопасно обновлён Local State (фоновый режим, откл. метрики, os_crypt сохранён)" -ForegroundColor Green
                    }
                } catch {
                    Write-Host ("  [WARN] Local State пропущен: " + $_.Exception.Message) -ForegroundColor Yellow
                }
            }
        }
    }

    $lnkDirs = @((Join-Path $env:USERPROFILE "Desktop"), (Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs"))
    $wsh = New-Object -ComObject WScript.Shell
    $reqFlags = @(
        "--disable-background-timer-throttling",
        "--disable-backgrounding-occluded-windows",
        "--disable-renderer-backgrounding",
        "--disable-features=CalculateNativeWinOcclusion",
        "--force-webrtc-ip-handling-policy=disable_non_proxied_udp",
        "--disable-quic",
        "--disable-crash-reporter",
        "--disable-breakpad"
    )
    foreach ($d in $lnkDirs) {
        if (-not (Test-Path $d)) { continue }
        Get-ChildItem -Path $d -Filter "*Antigravity*.lnk" -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
            $sc = $wsh.CreateShortcut($_.FullName)
            if ($sc.TargetPath -and ($sc.TargetPath -like "*Antigravity.exe")) {
                $curArgs = [string]$sc.Arguments
                $changed = $false
                foreach ($flag in $reqFlags) {
                    $flagName = ($flag -split '=')[0]
                    if ($curArgs -notmatch [regex]::Escape($flagName)) {
                        $curArgs = ($curArgs + " " + $flag).Trim()
                        $changed = $true
                    }
                }
                if ($changed) {
                    $sc.Arguments = $curArgs
                    $sc.Save()
                    Write-Host ("  [OK] Обновлены флаги (фон + анти-утечки) в ярлыке: " + $_.Name) -ForegroundColor Green
                } else {
                    Write-Host ("  [OK] Ярлык уже актуален: " + $_.Name) -ForegroundColor DarkGreen
                }
            } elseif ($sc.TargetPath -like "*ag_launch.exe*") {
                Write-Host ("  [INFO] Ярлык использует ag_launch.exe (не трогаем): " + $_.Name) -ForegroundColor DarkGray
            }
        }
    }
    Write-Host "[DONE] Antigravity оптимизирован (фон + защита от утечек/телеметрии)." -ForegroundColor Cyan
}

function Test-PatcherDiagnostics {
    Write-Host "=== ДИАГНОСТИКА PATCHERWILD ===" -ForegroundColor Cyan
    $lwExe = Find-LibreWolfExe
    Write-Host ("LibreWolf Exe: " + $(if ($lwExe) { $lwExe } else { "НЕ НАЙДЕН" }))
    if ($lwExe) {
        $polPath = Join-Path (Split-Path -Parent $lwExe) "distribution\policies.json"
        if (Test-Path $polPath) {
            try {
                $pol = Get-Content $polPath -Raw -Encoding UTF8 | ConvertFrom-Json
                $hasUbo = [bool]$pol.policies.ExtensionSettings.'uBlock0@raymondhill.net'
                $hasSb  = [bool]$pol.policies.ExtensionSettings.'sponsorBlocker@ajay.app'.install_url
                Write-Host ("policies.json: OK (uBlock=" + $hasUbo + ", SponsorBlock_URL=" + $hasSb + ")") -ForegroundColor Green
            } catch {
                Write-Host ("policies.json: ОШИБКА JSON") -ForegroundColor Red
            }
        } else {
            Write-Host "policies.json: ОТСУТСТВУЕТ" -ForegroundColor Yellow
        }
    }

    $agyExe = Find-AntigravityExe
    Write-Host ("Antigravity Exe: " + $(if ($agyExe) { $agyExe } else { "НЕ НАЙДЕН" }))
    $lsPath = Join-Path $env:APPDATA "Antigravity\Local State"
    if (Test-Path $lsPath) {
        try {
            $ls = Get-Content $lsPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $hasCrypt = [bool]$ls.os_crypt
            Write-Host ("Local State: OK (os_crypt=" + $hasCrypt + ")") -ForegroundColor Green
        } catch {
            Write-Host "Local State: ОШИБКА JSON" -ForegroundColor Red
        }
    }
    $prefPath = Join-Path $env:APPDATA "Antigravity\Preferences"
    if (Test-Path $prefPath) {
        try {
            $pr = Get-Content $prefPath -Raw -Encoding UTF8 | ConvertFrom-Json
            Write-Host ("Preferences: OK (bg=" + [bool]$pr.background_mode.enabled + ")") -ForegroundColor Green
        } catch {
            Write-Host "Preferences: ОШИБКА JSON" -ForegroundColor Red
        }
    }
}

if ($Mode -eq "1") { Patch-LibreWolf }
elseif ($Mode -eq "2") { Patch-Antigravity }
elseif ($Mode -eq "3") { Patch-LibreWolf; Write-Host ""; Patch-Antigravity }
elseif ($Mode -eq "4") { Test-PatcherDiagnostics }
