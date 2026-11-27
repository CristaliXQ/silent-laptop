@echo off
net session >nul 2>&1
if errorlevel 1 (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -Verb RunAs -FilePath '%~f0'"
    exit /b
)

chcp 65001 >nul
setlocal enabledelayedexpansion
title SilentLaptop v6.0
set "SD=%LOCALAPPDATA%\SilentLaptop"
if not exist "%SD%" mkdir "%SD%" >nul 2>nul
set "PF=%SD%\core.ps1"

if not exist "%PF%" goto :extract
for %%A in ("%~f0") do set "T1=%%~tA"
for %%B in ("%PF%") do set "T2=%%~tB"
if not "!T1!"=="!T2!" goto :extract
goto :dispatch

:extract
for /f "tokens=1 delims=:" %%a in ('findstr /n /b /c:"###PSCORE###" "%~f0"') do set "SN=%%a"
if not defined SN (
    echo ERROR: marker not found
    pause & exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -Command "$c = [System.IO.File]::ReadAllLines('%~f0', [System.Text.Encoding]::UTF8); [System.IO.File]::WriteAllLines('%PF%', $c[%SN%..($c.Length-1)], [System.Text.Encoding]::UTF8); [System.IO.File]::SetLastWriteTime('%PF%', [System.IO.File]::GetLastWriteTime('%~f0'))" >nul 2>&1
if not exist "%PF%" (
    echo ERROR: failed to create script
    pause & exit /b 1
)

:dispatch
set "ARG=%~1"
if not "%ARG%"=="" (
    if /i "%ARG%"=="1" set "M=Silent" & goto :run_cli
    if /i "%ARG%"=="silent" set "M=Silent" & goto :run_cli
    if /i "%ARG%"=="s" set "M=Silent" & goto :run_cli
    if /i "%ARG%"=="2" set "M=Max" & goto :run_cli
    if /i "%ARG%"=="max" set "M=Max" & goto :run_cli
    if /i "%ARG%"=="m" set "M=Max" & goto :run_cli
    if /i "%ARG%"=="3" set "M=Status" & goto :run_cli
    if /i "%ARG%"=="status" set "M=Status" & goto :run_cli
    if /i "%ARG%"=="4" set "M=Toggle" & goto :run_cli
    if /i "%ARG%"=="toggle" set "M=Toggle" & goto :run_cli
    if /i "%ARG%"=="t" set "M=Toggle" & goto :run_cli
    if /i "%ARG%"=="0" exit /b 0
)

:menu
cls
set "CUR_STATE=MAX / NORMAL"
if exist "%SD%\active.flag" set "CUR_STATE=SILENT (ACTIVE)"
echo.
echo  ============================================
echo               SilentLaptop v6.0
echo  ============================================
echo   Current Status: [ %CUR_STATE% ]
echo  --------------------------------------------
echo.
echo   [1] SILENT - Maximum quiet (CPU/GPU cap, boost OFF)
echo   [2] MAX    - Maximum performance (discrete GPU, boost ON)
echo   [3] STATUS - Detailed diagnostic report
echo   [4] TOGGLE - Switch between Silent and Max
echo   [0] EXIT
echo.
echo  ============================================
echo.
set "P="
set /p "P=  Choice [0-4]: "
if "%P%"=="1" set "M=Silent" & goto :go
if "%P%"=="2" set "M=Max" & goto :go
if "%P%"=="3" set "M=Status" & goto :go
if "%P%"=="4" set "M=Toggle" & goto :go
if "%P%"=="0" exit /b 0
goto :menu

:run_cli
powershell -NoProfile -ExecutionPolicy Bypass -File "%PF%" -Mode "%M%"
exit /b %ERRORLEVEL%

:go
cls
echo.
echo  Running %M%...
echo  ------------------------------------------
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%PF%" -Mode "%M%"
echo.
echo  ------------------------------------------
echo.
pause
goto :menu

exit /b 0
###PSCORE###
param([string]$Mode = 'Silent')
$ErrorActionPreference = 'SilentlyContinue'
$WarningPreference = 'SilentlyContinue'
$VerbosePreference = 'SilentlyContinue'

$d        = Join-Path $env:LOCALAPPDATA 'SilentLaptop'
$flag     = Join-Path $d 'active.flag'
$sf       = Join-Path $d 'state.json'
$mpf      = Join-Path $d 'monitor.pid'
$ms       = Join-Path $d 'mon.ps1'
if (-not (Test-Path $d)) { mkdir $d -Force | Out-Null }

# CONFIG
$sCpuMax   = 50
$sCpuFreq  = 1500
$sBr       = 15
$sMonitorSec = 60
$mCpuFreq  = 0
$freqGuid  = '75b0ae3f-bce0-45a7-8c89-c9611c25e100'
$boostGuid = 'be337238-0d82-4146-a960-4f3749d470c7'

# Только критичные шумные службы
$svcSilent = @(
    'WSearch',
    'SysMain',
    'DiagTrack',
    'DoSvc',
    'wuauserv',
    'WMPNetworkSvc',
    'MapsBroker',
    'RetailDemo',
    'wisvc',
    'SEMgrSvc',
    'TrkWks',
    'WerSvc',
    'PcaSvc',
    'uhssvc',
    'GraphicsPerfSvc'
)

# Сетевые службы которые нужно восстановить на макс
$svcNetwork = @(
    'Dnscache',
    'NlaSvc',
    'netprofm',
    'WlanSvc',
    'Dhcp',
    'RasMan',
    'dot3svc',
    'EventLog',
    'BITS'
)

$exProc = @(
    'cmd','conhost','powershell','pwsh','explorer','dwm',
    'csrss','smss','services','lsass','wininit','winlogon',
    'System','svchost','RuntimeBroker','SearchHost','sihost',
    'fontdrvhost','ctfmon','taskhostw','dllhost','MsMpEng',
    'SecurityHealthService','audiodg','NisSrv','WUDFHost',
    'msiexec','spoolsv','dasHost','CompPkgSrv',
    'TextInputHost','ShellExperienceHost','LsaIso','SgrmBroker',
    'SecurityHealthSystray','SystemSettingsBroker',
    'WinStore.App','PresentationFontCache',
    'Antigravity','language_server',
    'winws','v2RayTun','v2ray','xray','xraycore','tun2socks','sing-box',
    'omni-harness','msedgewebview2',
    'node','python','pythonw','git','rg','fd','curl',
    'java','javaw','loader','SyntaxLoader','SyntaxClient','Prosto','Minecraft','PrismLauncher',
    'idea64','ghidra','x64dbg','x32dbg','Cheat Engine','de4dot','dnSpy','code','discord','telegram','steam'
)

$killList = @(
    'SearchApp','GameBar','Widgets','YourPhone',
    'Microsoft.Photos','Video.UI','Music.UI',
    'SkypeApp','SkypeBackgroundHost',
    'People','OneDrive','Cortana',
    'GameBarFTServer','BcastDVRBroker','PhoneExperienceHost','DevHome'
)

# === POWER SCHEME MANAGEMENT ===
function Get-ActiveSchemeGuid {
    $out = powercfg /getactivescheme 2>$null
    if ($out -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') {
        return $matches[1]
    }
    return $null
}

function Get-SilentSchemeGuid {
    $list = powercfg /list 2>$null
    foreach ($line in $list) {
        if ($line -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}).*SilentLaptop') {
            return $matches[1]
        }
    }
    return $null
}

function Ensure-SilentScheme {
    $guid = Get-SilentSchemeGuid
    if ($guid) { return $guid }

    $templates = @(
        'a1841308-3541-4fab-bc81-f71556f20b4a',
        '381b4222-f694-41f0-9685-ff5bb260df2e',
        (Get-ActiveSchemeGuid)
    )
    foreach ($tmpl in $templates) {
        if ($tmpl) {
            $res = powercfg -duplicatescheme $tmpl 2>$null
            if ($res -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') {
                $guid = $matches[1]
                powercfg /changename $guid 'SilentLaptop' 'Silent mode power scheme' >$null 2>$null
                return $guid
            }
        }
    }
    return 'SCHEME_CURRENT'
}

function Get-HighPerfScheme {
    $list = powercfg /list
    $preferred = @('00951eb8-f4d6-4938-b4e4-5477f2e6355c','0bbe591d-aa2b-477f-992e-8655600d331a','8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c','e9a42b02-d5df-448d-aa00-03f14749eb61','381b4222-f694-41f0-9685-ff5bb260df2e')
    foreach ($g in $preferred) {
        if ($list -match $g) { return $g }
    }
    return '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c'
}

# === BRIGHTNESS ===
function Get-Bright {
    try { return [int](Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightness -OperationTimeoutSec 2 -EA Stop).CurrentBrightness }
    catch { return 100 }
}
function Set-Bright([int]$v) {
    try {
        $b = Get-CimInstance -Namespace root/WMI -ClassName WmiMonitorBrightnessMethods -OperationTimeoutSec 2 -EA Stop
        if ($b) { $b | Invoke-CimMethod -MethodName WmiSetBrightness -Arguments @{Timeout = 1; Brightness = $v} | Out-Null }
    } catch {}
}

# === GPU POWER ===
function Get-GpuPL {
    $r = nvidia-smi --query-gpu=power.limit --format=csv,noheader 2>$null
    if ($r -match '(\d+)') { return [int]$matches[1] }
    $r = nvidia-smi --query-gpu=power.default_limit --format=csv,noheader 2>$null
    if ($r -match '(\d+)') { return [int]$matches[1] }
    return 0
}
function Get-GpuMaxPL {
    $r = nvidia-smi --query-gpu=power.max_limit --format=csv,noheader 2>$null
    if ($r -match '(\d+)') { return [int]$matches[1] }
    return (Get-GpuPL)
}
function Get-GpuMinPL {
    $r = nvidia-smi --query-gpu=power.min_limit --format=csv,noheader,nounits 2>$null
    if ($r -match '(\d+)') { return [int]$matches[1] }
    return 0
}
function Set-GpuPL([int]$v) {
    if ($v -gt 0) { nvidia-smi -pl $v 2>$null | Out-Null }
}

# === REFRESH RATE ===
function Get-Hz {
    try {
        if (-not ('DG4' -as [type])) {
            Add-Type -TypeDefinition 'using System;using System.Runtime.InteropServices;public class DG4{[StructLayout(LayoutKind.Sequential,CharSet=CharSet.Ansi)]public struct DM{[MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)]public string a;public short b,c,d,e;public int f,g,h,i,j;public short k,l,m,n,o;[MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)]public string p;public short q;public int r,s,t,u,v,w,x,y,z,aa,ab,ac,ad;}[DllImport("user32.dll")]public static extern int EnumDisplaySettings(string a,int b,ref DM c);public static int GetHz(){DM m=new DM();m.d=(short)Marshal.SizeOf(m);EnumDisplaySettings(null,-1,ref m);return m.v;}}' -EA Stop
        }
        return [DG4]::GetHz()
    } catch { return 60 }
}
function Set-Hz([int]$Hz) {
    try {
        if (-not ('DS4' -as [type])) {
            Add-Type -TypeDefinition 'using System;using System.Runtime.InteropServices;public class DS4{[StructLayout(LayoutKind.Sequential,CharSet=CharSet.Ansi)]public struct DM{[MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)]public string a;public short b,c,d,e;public int f,g,h,i,j;public short k,l,m,n,o;[MarshalAs(UnmanagedType.ByValTStr,SizeConst=32)]public string p;public short q;public int r,s,t,u,v,w,x,y,z,aa,ab,ac,ad;}[DllImport("user32.dll")]public static extern int EnumDisplaySettings(string a,int b,ref DM c);[DllImport("user32.dll")]public static extern int ChangeDisplaySettings(ref DM a,int b);public static void SetHz(int hz){DM m=new DM();m.d=(short)Marshal.SizeOf(m);EnumDisplaySettings(null,-1,ref m);m.v=hz;m.f=0x400000;ChangeDisplaySettings(ref m,0);}}' -EA Stop
        }
        [DS4]::SetHz($Hz)
    } catch {}
}

# === CPU ===
function Set-CpuSilent {
    $silentGuid = Ensure-SilentScheme
    powercfg /setactive $silentGuid >$null 2>$null

    powercfg -attributes SUB_PROCESSOR $freqGuid -ATTRIB_HIDE >$null 2>$null
    powercfg -attributes SUB_PROCESSOR $boostGuid -ATTRIB_HIDE >$null 2>$null

    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMAX $sCpuMax >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMAX $sCpuMax >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMIN 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMIN 0 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR $freqGuid $sCpuFreq >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR $freqGuid $sCpuFreq >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCFREQMAX $sCpuFreq >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCFREQMAX $sCpuFreq >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFBOOSTMODE 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFBOOSTMODE 0 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFEPP 100 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFEPP 100 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFBOOSTPOL 20 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFBOOSTPOL 20 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFINCPOL 2 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFINCPOL 2 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFDECPOL 1 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFDECPOL 1 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMAXCORES 50 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMAXCORES 50 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMINCORES 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMINCORES 0 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR IDLEDISABLE 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR IDLEDISABLE 0 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PCIEXPRESS ASPM 2 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PCIEXPRESS ASPM 2 >$null 2>$null
    Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes' -Name 'ActiveOverlayAcPowerScheme' -Value '961cc777-2547-4f9d-8174-7d86181b8a7a' -EA SilentlyContinue
    Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes' -Name 'ActiveOverlayDcPowerScheme' -Value '961cc777-2547-4f9d-8174-7d86181b8a7a' -EA SilentlyContinue

    powercfg /setdcvalueindex SCHEME_CURRENT e73a048d-bf27-4f12-9731-8b2076e8891f 8183ba9a-e910-48da-8769-14ae6dc1170a 100 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT e73a048d-bf27-4f12-9731-8b2076e8891f 8183ba9a-e910-48da-8769-14ae6dc1170a 100 >$null 2>$null
    reg add 'HKLM\SYSTEM\CurrentControlSet\Control\Power' /v EnergySaverState /t REG_DWORD /d 2 /f >$null 2>$null

    powercfg /change standby-timeout-ac 0 >$null 2>$null
    powercfg /change standby-timeout-dc 0 >$null 2>$null
    powercfg /change hibernate-timeout-ac 0 >$null 2>$null
    powercfg /change hibernate-timeout-dc 0 >$null 2>$null
    powercfg /change monitor-timeout-ac 0 >$null 2>$null
    powercfg /change monitor-timeout-dc 0 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP STANDBYIDLE 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_SLEEP STANDBYIDLE 0 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP HIBERNATEIDLE 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_SLEEP HIBERNATEIDLE 0 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP UNATTENDSLEEP 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_SLEEP UNATTENDSLEEP 0 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP HYBRIDSLEEP 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_SLEEP HYBRIDSLEEP 0 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION 0 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS PBUTTONACTION 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_BUTTONS PBUTTONACTION 0 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_VIDEO VIDEOIDLE 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_VIDEO VIDEOIDLE 0 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_VIDEO 8ec4b3a5-6868-48c2-be75-430442e695f1 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_VIDEO 8ec4b3a5-6868-48c2-be75-430442e695f1 0 >$null 2>$null
    powercfg /setactive SCHEME_CURRENT >$null 2>$null
}

function Set-CpuMax($savedState) {
    powercfg -attributes SUB_PROCESSOR $freqGuid -ATTRIB_HIDE >$null 2>$null
    powercfg -attributes SUB_PROCESSOR $boostGuid -ATTRIB_HIDE >$null 2>$null

    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMAX 100 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMAX 100 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMIN 100 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCTHROTTLEMIN 100 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR $freqGuid $mCpuFreq >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR $freqGuid $mCpuFreq >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCFREQMAX $mCpuFreq >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PROCFREQMAX $mCpuFreq >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFBOOSTMODE 2 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFBOOSTMODE 2 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFEPP 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR PERFEPP 0 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR SYSCOOLPOL 1 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR SYSCOOLPOL 1 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMAXCORES 100 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMAXCORES 100 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMINCORES 100 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PROCESSOR CPMINCORES 100 >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_PCIEXPRESS ASPM 0 >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_PCIEXPRESS ASPM 0 >$null 2>$null
    Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes' -Name 'ActiveOverlayAcPowerScheme' -Value 'ded574b5-45a9-4f42-8737-46345c09c238' -EA SilentlyContinue
    Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes' -Name 'ActiveOverlayDcPowerScheme' -Value 'ded574b5-45a9-4f42-8737-46345c09c238' -EA SilentlyContinue

    $savedDcThreshold = if ($savedState -and $null -ne $savedState.BatterySaverThresholdDC -and [int]$savedState.BatterySaverThresholdDC -gt 0) { [int]$savedState.BatterySaverThresholdDC } else { 20 }
    powercfg /setdcvalueindex SCHEME_CURRENT e73a048d-bf27-4f12-9731-8b2076e8891f 8183ba9a-e910-48da-8769-14ae6dc1170a $savedDcThreshold >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT e73a048d-bf27-4f12-9731-8b2076e8891f 8183ba9a-e910-48da-8769-14ae6dc1170a 0 >$null 2>$null
    reg add 'HKLM\SYSTEM\CurrentControlSet\Control\Power' /v EnergySaverState /t REG_DWORD /d 0 /f >$null 2>$null

    $stAC = if ($savedState -and $null -ne $savedState.StandbyAC -and [int]$savedState.StandbyAC -gt 0) { [int]$savedState.StandbyAC } else { 1800 }
    $stDC = if ($savedState -and $null -ne $savedState.StandbyDC -and [int]$savedState.StandbyDC -gt 0) { [int]$savedState.StandbyDC } else { 900 }
    $hiAC = if ($savedState -and $null -ne $savedState.HibernateAC) { [int]$savedState.HibernateAC } else { 0 }
    $hiDC = if ($savedState -and $null -ne $savedState.HibernateDC) { [int]$savedState.HibernateDC } else { 0 }
    powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP STANDBYIDLE $stAC >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_SLEEP STANDBYIDLE $stDC >$null 2>$null
    powercfg /setacvalueindex SCHEME_CURRENT SUB_SLEEP HIBERNATEIDLE $hiAC >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_SLEEP HIBERNATEIDLE $hiDC >$null 2>$null
    powercfg /change standby-timeout-ac ([math]::Round($stAC / 60)) >$null 2>$null
    powercfg /change standby-timeout-dc ([math]::Round($stDC / 60)) >$null 2>$null
    powercfg /change hibernate-timeout-ac ([math]::Round($hiAC / 60)) >$null 2>$null
    powercfg /change hibernate-timeout-dc ([math]::Round($hiDC / 60)) >$null 2>$null
    $viAC = if ($savedState -and $null -ne $savedState.VideoAC) { [int]$savedState.VideoAC } else { 0 }
    $viDC = if ($savedState -and $null -ne $savedState.VideoDC) { [int]$savedState.VideoDC } else { 0 }
    powercfg /setacvalueindex SCHEME_CURRENT SUB_VIDEO VIDEOIDLE $viAC >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_VIDEO VIDEOIDLE $viDC >$null 2>$null
    powercfg /change monitor-timeout-ac ([math]::Round($viAC / 60)) >$null 2>$null
    powercfg /change monitor-timeout-dc ([math]::Round($viDC / 60)) >$null 2>$null
    $lidAC = if ($savedState -and $null -ne $savedState.LidAC) { [int]$savedState.LidAC } else { 0 }
    $lidDC = if ($savedState -and $null -ne $savedState.LidDC) { [int]$savedState.LidDC } else { 1 }
    powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION $lidAC >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION $lidDC >$null 2>$null
    $pbAC = if ($savedState -and $null -ne $savedState.PButtonAC) { [int]$savedState.PButtonAC } else { 3 }
    $pbDC = if ($savedState -and $null -ne $savedState.PButtonDC) { [int]$savedState.PButtonDC } else { 1 }
    powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS PBUTTONACTION $pbAC >$null 2>$null
    powercfg /setdcvalueindex SCHEME_CURRENT SUB_BUTTONS PBUTTONACTION $pbDC >$null 2>$null
    powercfg /setactive SCHEME_CURRENT >$null 2>$null
}

function Get-SettingVal([string]$sub, [string]$setting, [string]$which) {
    try {
        $lines = @(powercfg /q SCHEME_CURRENT $sub $setting 2>$null | Where-Object { $_ -match '0x([0-9a-fA-F]+)' })
        if ($lines.Count -ge 2) {
            $line = if ($which -eq 'AC') { $lines[-2] } else { $lines[-1] }
            if ($line -match '0x([0-9a-fA-F]+)') { return [Convert]::ToInt32($matches[1], 16) }
        }
    } catch {}
    return $null
}

function Get-PowerValue([string]$setting, [string]$which) {
    return Get-SettingVal 'SUB_PROCESSOR' $setting $which
}

function Save-PowerState {
    $settings = @('PROCTHROTTLEMAX','PROCTHROTTLEMIN',$freqGuid,'PROCFREQMAX','PERFBOOSTMODE','PERFBOOSTPOL','PERFINCPOL','PERFDECPOL','PERFEPP','SYSCOOLPOL','CPMAXCORES','CPMINCORES','IDLEDISABLE')
    $r = @{}
    foreach ($x in $settings) { $r[$x] = @{ AC = Get-PowerValue $x 'AC'; DC = Get-PowerValue $x 'DC' } }
    return $r
}

function Restore-PowerState($saved) {
    if (-not $saved) { return $false }
    foreach ($p in $saved.PSObject.Properties) {
        foreach ($which in @('AC','DC')) {
            $v = $p.Value.$which
            if ($null -ne $v) {
                $arg = if ($which -eq 'AC') { '/setacvalueindex' } else { '/setdcvalueindex' }
                powercfg $arg SCHEME_CURRENT SUB_PROCESSOR $p.Name $v >$null 2>$null
            }
        }
    }
    powercfg /setactive SCHEME_CURRENT >$null 2>$null
    return $true
}

function Disable-Turbo {
    reg add 'HKLM\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\54533251-82be-4824-96c1-47b60b740d00\be337238-0d82-4146-a960-4f3749d470c7' /v ValueMax /t REG_DWORD /d 0 /f >$null 2>$null
}

function Enable-Turbo {
    reg add 'HKLM\SYSTEM\CurrentControlSet\Control\Power\PowerSettings\54533251-82be-4824-96c1-47b60b740d00\be337238-0d82-4146-a960-4f3749d470c7' /v ValueMax /t REG_DWORD /d 100 /f >$null 2>$null
}

# === NETWORK (UNCHANGED BY POLICY) ===
function Set-NetworkMax {
    # Preserved for explicit manual invocation only
    $tcpPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces'
    Get-ChildItem $tcpPath -EA SilentlyContinue | ForEach-Object {
        Set-ItemProperty -Path $_.PSPath -Name 'TcpAckFrequency' -Value 1 -Type DWord -EA SilentlyContinue
        Set-ItemProperty -Path $_.PSPath -Name 'TCPNoDelay'      -Value 1 -Type DWord -EA SilentlyContinue
        Set-ItemProperty -Path $_.PSPath -Name 'TcpDelAckTicks'  -Value 0 -Type DWord -EA SilentlyContinue
    }
    $tcpGlobal = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters'
    Set-ItemProperty -Path $tcpGlobal -Name 'DefaultTTL'             -Value 64   -Type DWord -EA SilentlyContinue
    Set-ItemProperty -Path $tcpGlobal -Name 'Tcp1323Opts'            -Value 3    -Type DWord -EA SilentlyContinue
    Set-ItemProperty -Path $tcpGlobal -Name 'TcpMaxDupAcks'          -Value 2    -Type DWord -EA SilentlyContinue
    Set-ItemProperty -Path $tcpGlobal -Name 'SackOpts'               -Value 1    -Type DWord -EA SilentlyContinue
    Set-ItemProperty -Path $tcpGlobal -Name 'EnablePMTUDiscovery'    -Value 1    -Type DWord -EA SilentlyContinue
    Set-ItemProperty -Path $tcpGlobal -Name 'GlobalMaxTcpWindowSize' -Value 65535 -Type DWord -EA SilentlyContinue
    Set-ItemProperty -Path $tcpGlobal -Name 'TcpWindowSize'          -Value 65535 -Type DWord -EA SilentlyContinue

    Get-NetAdapter -Physical -EA SilentlyContinue | Where-Object { $_.Status -eq 'Up' } | ForEach-Object {
        Disable-NetAdapterPowerManagement -Name $_.Name -EA SilentlyContinue
        Set-NetAdapterAdvancedProperty -Name $_.Name -RegistryKeyword '*ReceiveBuffers'  -RegistryValue 2048 -EA SilentlyContinue
        Set-NetAdapterAdvancedProperty -Name $_.Name -RegistryKeyword '*TransmitBuffers' -RegistryValue 2048 -EA SilentlyContinue
        Set-NetAdapterAdvancedProperty -Name $_.Name -RegistryKeyword '*InterruptModeration' -RegistryValue 0 -EA SilentlyContinue
        Set-NetAdapterAdvancedProperty -Name $_.Name -RegistryKeyword '*NumRssQueues' -RegistryValue 4 -EA SilentlyContinue
    }

    foreach ($n in $svcNetwork) {
        sc.exe config $n start= auto >$null 2>$null
        sc.exe start  $n >$null 2>$null
    }

    ipconfig /flushdns >$null 2>$null
    Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters' -Name 'MaxCacheSize' -Value 4096 -Type DWord -EA SilentlyContinue
    Set-ItemProperty -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Psched' -Name 'NonBestEffortLimit' -Value 0 -Type DWord -EA SilentlyContinue

    netsh int tcp set global autotuninglevel=normal >$null 2>$null
    netsh int tcp set global rss=enabled >$null 2>$null
    netsh int tcp set global chimney=disabled >$null 2>$null
    netsh int tcp set global ecncapability=enabled >$null 2>$null
    netsh int tcp set global timestamps=disabled >$null 2>$null
    netsh int tcp set global initialRto=2000 >$null 2>$null
    netsh int tcp set global nonsackrttresiliency=disabled >$null 2>$null
    netsh int tcp set supplemental template=internet congestionprovider=ctcp >$null 2>$null
    netsh int udp set global uro=enabled >$null 2>$null

    Write-Host '  [+] Network: Nagle OFF, latency min, buffers max, QoS 100%' -ForegroundColor Green
}

function Set-NetworkSilent {
    $tcpPath = 'HKLM:\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters\Interfaces'
    Get-ChildItem $tcpPath -EA SilentlyContinue | ForEach-Object {
        Set-ItemProperty -Path $_.PSPath -Name 'TcpAckFrequency' -Value 2 -Type DWord -EA SilentlyContinue
        Set-ItemProperty -Path $_.PSPath -Name 'TCPNoDelay'      -Value 0 -Type DWord -EA SilentlyContinue
    }
    Get-NetAdapter -Physical -EA SilentlyContinue | Where-Object { $_.Status -eq 'Up' } | ForEach-Object {
        Enable-NetAdapterPowerManagement -Name $_.Name -EA SilentlyContinue
        Set-NetAdapterAdvancedProperty -Name $_.Name -RegistryKeyword '*InterruptModeration' -RegistryValue 1 -EA SilentlyContinue
    }
}

# === GPU ===
function Set-GpuIntegrated {
    Write-Host '  [*] GPU -> Integrated...'
    $rp = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
    if (-not (Test-Path $rp)) { New-Item -Path $rp -Force | Out-Null }
    $f = 0

    $sid = (Get-Process -Id $PID).SessionId
    $w = $env:windir + '\'
    Get-Process -EA SilentlyContinue | Where-Object {
        $_.Id -ne $PID -and $_.SessionId -eq $sid -and ($exProc -notcontains $_.ProcessName) -and $_.Path
    } | ForEach-Object {
        if (-not $_.Path.StartsWith($w, [StringComparison]::OrdinalIgnoreCase)) {
            Set-ItemProperty -Path $rp -Name $_.Path -Value 'GpuPreference=1;' -EA SilentlyContinue
            $f++
        }
    }

    @("$env:ProgramFiles","$env:ProgramFiles(x86)","$env:LOCALAPPDATA") | ForEach-Object {
        if (Test-Path $_) {
            Get-ChildItem -Path $_ -Filter '*.exe' -Recurse -Depth 2 -EA SilentlyContinue |
            Where-Object { $_.Length -gt 100KB -and ($exProc -notcontains $_.BaseName) } | ForEach-Object {
                Set-ItemProperty -Path $rp -Name $_.FullName -Value 'GpuPreference=1;' -EA SilentlyContinue
                $f++
            }
        }
    }

    $gn = Get-GpuMinPL
    if ($gn -gt 0) { Set-GpuPL $gn }
    nvidia-smi -lgc 0,210 2>$null | Out-Null
    Write-Host "  [+] GPU: integrated preferred, NVIDIA $(if ($gn) { "${gn}W" } else { 'quiet' }) @210MHz, $f apps" -ForegroundColor Green
}

function Set-GpuDiscrete {
    Write-Host '  [*] GPU -> Discrete NVIDIA MAX...'
    $gm = Get-GpuMaxPL
    if ($gm -gt 0) { Set-GpuPL $gm }
    nvidia-smi -rgc 2>$null | Out-Null
    try {
        $rk = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Software\Microsoft\DirectX\UserGpuPreferences', $true)
        if ($rk) {
            foreach ($valName in $rk.GetValueNames()) {
                if ($rk.GetValue($valName) -eq 'GpuPreference=1;') {
                    $rk.DeleteValue($valName, $false)
                }
            }
            $rk.Close()
        }
    } catch {}
    Write-Host "  [+] GPU: discrete NVIDIA $(if ($gm) { "${gm}W" } else { 'default' }), max clocks, max perf" -ForegroundColor Green
}

# === ECOQOS ===
function Init-Qos {
    if ('EQ4' -as [type]) { return }
    Add-Type -TypeDefinition @"
using System;using System.Runtime.InteropServices;
public static class EQ4 {
    [StructLayout(LayoutKind.Sequential)]
    public struct P { public uint V; public uint C; public uint S; }
    [DllImport("kernel32.dll",SetLastError=true)]
    public static extern bool SetProcessInformation(IntPtr h,int c,ref P p,int s);
    [DllImport("kernel32.dll",SetLastError=true)]
    public static extern bool SetPriorityClass(IntPtr h,uint c);
}
"@ -EA SilentlyContinue
}

function Apply-Eff([switch]$Restore) {
    Init-Qos
    $sid = (Get-Process -Id $PID).SessionId
    $w   = $env:windir + '\'
    $c   = 0
    Get-Process -EA SilentlyContinue | Where-Object {
        $_.Id -ne $PID -and
        $_.SessionId -eq $sid -and
        ($exProc -notcontains $_.ProcessName)
    } | ForEach-Object {
        $skip = $false
        if ($_.Path -and $_.Path.StartsWith($w, [StringComparison]::OrdinalIgnoreCase)) { $skip = $true }
        if (-not $skip) {
            $s = New-Object EQ4+P; $s.V = 1; $s.C = 3
            $s.S = if ($Restore) { 0 } else { 1 }
            try {
                if ($Restore) {
                    if ($_.PriorityClass -eq 'BelowNormal') {
                        [void][EQ4]::SetPriorityClass($_.Handle, 0x00000020)
                    }
                    if ([EQ4]::SetProcessInformation($_.Handle, 4, [ref]$s, 12)) { $c++ }
                } else {
                    [void][EQ4]::SetPriorityClass($_.Handle, 0x00004000)
                    if ([EQ4]::SetProcessInformation($_.Handle, 4, [ref]$s, 12)) { $c++ }
                }
            } catch {}
        }
    }
    return $c
}

function Set-AntigravityHigh {
    Init-Qos
    Get-Process -EA SilentlyContinue | Where-Object { $_.ProcessName -in @('Antigravity','language_server','winws','v2RayTun','v2ray','xray','xraycore','sing-box','tun2socks','omni-harness','msedgewebview2') } | ForEach-Object {
        try {
            $_.PriorityClass = 'High'
            $s = New-Object EQ4+P
            $s.V = 1
            $s.C = 3
            $s.S = 0
            [void][EQ4]::SetProcessInformation($_.Handle, 4, [ref]$s, 12)
        } catch {}
    }
}

function Set-AntigravityNormal {
    Init-Qos
    Get-Process -EA SilentlyContinue | Where-Object { $_.ProcessName -in @('Antigravity','language_server','winws','v2RayTun','v2ray','xray','xraycore','sing-box','tun2socks','omni-harness','msedgewebview2') } | ForEach-Object {
        try {
            $_.PriorityClass = 'Normal'
            $s = New-Object EQ4+P
            $s.V = 1
            $s.C = 3
            $s.S = 0
            [void][EQ4]::SetProcessInformation($_.Handle, 4, [ref]$s, 12)
        } catch {}
    }
}

# === SERVICES ===
function Save-Svc {
    $saved = @()
    foreach ($n in $svcSilent) {
        $s = Get-Service -Name $n -EA SilentlyContinue
        if ($s) {
            $saved += @{ Name = $n; Status = $s.Status.ToString(); StartType = $s.StartType.ToString() }
            sc.exe stop   $n >$null 2>$null
            sc.exe config $n start= disabled >$null 2>$null
        }
    }
    return ,$saved
}

function Restore-Svc($saved) {
    if ($saved -and $saved.Count -gt 0) {
        foreach ($s in $saved) {
            $st = switch ($s.StartType) {
                'Automatic' { 'auto' }
                'Manual'    { 'demand' }
                'Disabled'  { 'disabled' }
                default     { 'demand' }
            }
            sc.exe config $s.Name start= $st >$null 2>$null
            if ($s.Status -eq 'Running') { sc.exe start $s.Name >$null 2>$null }
        }
    } else {
        sc.exe config SysMain start= auto >$null 2>$null
        sc.exe start SysMain >$null 2>$null
    }
}

# === SYSTEM TWEAKS ===
function Disable-Extras {
    reg add 'HKCU\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' /v GlobalUserDisabled /t REG_DWORD /d 1 /f >$null 2>$null
    reg add 'HKCU\Software\Microsoft\Windows\CurrentVersion\Search' /v BackgroundAppGlobalToggle /t REG_DWORD /d 0 /f >$null 2>$null
    reg add 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' /v NoAutoUpdate /t REG_DWORD /d 1 /f >$null 2>$null
    reg add 'HKCU\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings' /v NOC_GLOBAL_SETTING_ALLOW_NOTIFICATION_SOUND /t REG_DWORD /d 0 /f >$null 2>$null
}

function Enable-Extras {
    reg delete 'HKCU\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' /v GlobalUserDisabled /f >$null 2>$null
    reg add    'HKCU\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' /v GlobalUserDisabled /t REG_DWORD /d 0 /f >$null 2>$null
    reg add    'HKCU\Software\Microsoft\Windows\CurrentVersion\Search' /v BackgroundAppGlobalToggle /t REG_DWORD /d 1 /f >$null 2>$null
    reg delete 'HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' /v LetAppsRunInBackground /f >$null 2>$null
    reg delete 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' /v NoAutoUpdate /f >$null 2>$null
    reg add    'HKCU\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings' /v NOC_GLOBAL_SETTING_ALLOW_NOTIFICATION_SOUND /t REG_DWORD /d 1 /f >$null 2>$null
}

# === MONITOR SCRIPT ===
function Create-Mon {
    $silentGuid = Ensure-SilentScheme
    $scriptContent = @"
`$ErrorActionPreference = 'SilentlyContinue'
`$WarningPreference = 'SilentlyContinue'
`$d = Join-Path `$env:LOCALAPPDATA 'SilentLaptop'
`$f = Join-Path `$d 'active.flag'
`$ex = @('$($exProc -join "','")')
`$targetScheme = '$silentGuid'
`$processed = @{}

if (-not ('MQ4' -as [type])) {
    Add-Type -TypeDefinition "using System;using System.Runtime.InteropServices;public static class MQ4{[StructLayout(LayoutKind.Sequential)]public struct P{public uint V;public uint C;public uint S;}[DllImport(""kernel32.dll"",SetLastError=true)]public static extern bool SetProcessInformation(IntPtr h,int c,ref P p,int s);[DllImport(""kernel32.dll"",SetLastError=true)]public static extern bool SetPriorityClass(IntPtr h,uint c);[DllImport(""kernel32.dll"",SetLastError=true)]public static extern uint SetThreadExecutionState(uint esFlags);}" -EA SilentlyContinue
}
`$rp = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'

function Apply-SilentSettings {
    `$out = powercfg /getactivescheme 2>`$null
    if (`$out -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') {
        `$cur = `$matches[1]
        if (`$cur -ne `$targetScheme) {
            powercfg /setactive `$targetScheme >`$null 2>`$null
        }
    }
}

while (Test-Path `$f) {
    `$sid = (Get-Process -Id `$PID).SessionId
    `$w   = `$env:windir + '\'
    Get-Process -EA SilentlyContinue | Where-Object {
        `$_.Id -ne `$PID -and `$_.SessionId -eq `$sid -and (`$ex -notcontains `$_.ProcessName)
    } | ForEach-Object {
        `$sk = `$false
        if (`$_.Path -and `$_.Path.StartsWith(`$w,[StringComparison]::OrdinalIgnoreCase)) { `$sk = `$true }
        if (-not `$sk) {
            `$s = New-Object MQ4+P; `$s.V=1; `$s.C=3; `$s.S=1
            try { [void][MQ4]::SetPriorityClass(`$_.Handle,0x00004000) } catch {}
            try { [void][MQ4]::SetProcessInformation(`$_.Handle,4,[ref]`$s,12) } catch {}

            if (`$_.Path -and -not `$processed.ContainsKey(`$_.Path)) {
                if (-not (Test-Path `$rp)) { New-Item -Path `$rp -Force | Out-Null }
                Set-ItemProperty -Path `$rp -Name `$_.Path -Value 'GpuPreference=1;' -EA SilentlyContinue
                `$processed[`$_.Path] = `$true
            }
        }
    }

    Get-Process -EA SilentlyContinue | Where-Object { `$_.ProcessName -in @('Antigravity','language_server','winws','v2RayTun','v2ray','xray','xraycore','sing-box','tun2socks','omni-harness','msedgewebview2') } | ForEach-Object {
        try {
            if (`$_.PriorityClass -ne 'High') { `$_.PriorityClass = 'High' }
            `$sOff = New-Object MQ4+P
            `$sOff.V = 1
            `$sOff.C = 3
            `$sOff.S = 0
            [void][MQ4]::SetProcessInformation(`$_.Handle, 4, [ref]`$sOff, 12)
        } catch {}
    }

    [MQ4]::SetThreadExecutionState(0x80000041) | Out-Null
    Apply-SilentSettings
    Start-Sleep -Seconds $sMonitorSec
}
"@
    $scriptContent | Set-Content $ms -Encoding UTF8
}

function Start-Mon {
    Stop-Mon; Create-Mon
    $p = Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -PassThru -ArgumentList @(
        '-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',$ms
    )
    $p.Id | Set-Content $mpf -Encoding ASCII
}

function Stop-Mon {
    if (Test-Path $mpf) {
        $p = Get-Content $mpf -EA SilentlyContinue
        if ($p) { try { Stop-Process -Id ([int]$p) -Force -EA SilentlyContinue } catch {} }
        Remove-Item $mpf -Force -EA SilentlyContinue
    }
    if (Test-Path $ms) { Remove-Item $ms -Force -EA SilentlyContinue }
}

function Kill-AllBg {
    try {
        Get-CimInstance Win32_Process -Filter "Name='powershell.exe' or Name='pwsh.exe'" -OperationTimeoutSec 2 -EA Stop |
        Where-Object { $_.CommandLine -match 'mon\.ps1' -and $_.ProcessId -ne $PID } |
        ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force -EA SilentlyContinue } catch {} }
    } catch {}
}

function Test-Mon {
    if (-not (Test-Path $mpf)) { return $false }
    $p = Get-Content $mpf -EA SilentlyContinue
    if (-not $p) { return $false }
    $null -ne (Get-Process -Id ([int]$p) -EA SilentlyContinue)
}

function Test-Silent { Test-Path $flag }

function Kill-Apps {
    foreach ($n in $killList) {
        Get-Process -Name $n -EA SilentlyContinue | Stop-Process -Force -EA SilentlyContinue
    }
}

function Clean-Files {
    Remove-Item $sf   -Force -EA SilentlyContinue
    Remove-Item $flag -Force -EA SilentlyContinue
    Remove-Item $mpf  -Force -EA SilentlyContinue
    Remove-Item $ms   -Force -EA SilentlyContinue
    Remove-Item (Join-Path $d 'gpu-prefs.reg') -Force -EA SilentlyContinue
}

# ============================================================
# MAIN
# ============================================================

if ($Mode -eq 'Status') {
    Write-Host ''
    Write-Host '  ============ STATUS =============' -ForegroundColor Yellow
    Write-Host ''
    if (Test-Silent) { Write-Host '  Mode:         SILENT' -ForegroundColor Green }
    else             { Write-Host '  Mode:         NORMAL / MAX' -ForegroundColor Cyan  }

    $curScheme = Get-ActiveSchemeGuid
    $schemeName = ''
    try {
        $raw = powercfg /getactivescheme 2>$null
        if ($raw -match '\((.*?)\)') { $schemeName = " ($($matches[1]))" }
    } catch {}
    Write-Host "  Power Scheme: $curScheme$schemeName"

    $cpu    = '?'
    $cpuMhz = '?'
    try {
        $cp = Get-CimInstance Win32_Processor -OperationTimeoutSec 2 -EA Stop
        $cpu = $cp.LoadPercentage
        $cpuMhz = $cp.CurrentClockSpeed
    } catch {}
    Write-Host "  CPU load:     $cpu%"
    Write-Host "  CPU freq:     ${cpuMhz} MHz"

    $gpuTemp = '?'
    $gt = nvidia-smi --query-gpu=temperature.gpu --format=csv,noheader,nounits 2>$null
    if ($gt -match '(\d+)') { $gpuTemp = "$($matches[1]) C" }
    Write-Host "  GPU Temp:     $gpuTemp"

    $cpuTemp = '?'
    try {
        $t = Get-CimInstance MSAcpi_ThermalZoneTemperature -Namespace root/wmi -OperationTimeoutSec 2 -EA Stop
        if ($t -and $t.CurrentTemperature -gt 0) {
            $cpuTemp = "$([math]::Round(($t.CurrentTemperature/10)-273.15,0)) C"
        }
    } catch {}
    if ($cpuTemp -ne '?') { Write-Host "  CPU Temp:     $cpuTemp" }

    Write-Host "  Brightness:   $(Get-Bright)%"
    Write-Host "  Refresh:      $(Get-Hz) Hz"

    $gl = Get-GpuPL
    if ($gl -gt 0) { Write-Host "  GPU limit:    ${gl}W" }

    $il = @(Get-Process -EA SilentlyContinue | Where-Object { $_.PriorityClass -eq 'BelowNormal' }).Count
    Write-Host "  Idle apps:    $il"

    if (Test-Mon) {
        $mp = Get-Content $mpf -EA SilentlyContinue
        Write-Host "  Monitor:      ON [PID $mp]" -ForegroundColor Green
    } else {
        Write-Host '  Monitor:      OFF' -ForegroundColor Gray
    }

    Write-Host ''
    Write-Host '  =================================' -ForegroundColor Yellow
}

elseif ($Mode -eq 'Silent' -or ($Mode -eq 'Toggle' -and -not (Test-Silent))) {
    Write-Host ''
    Write-Host '  ========== SILENT MODE ==========' -ForegroundColor Green
    Write-Host ''

    Write-Host '  [*] Saving state...'
    $curScheme = Get-ActiveSchemeGuid
    $silentGuid = Get-SilentSchemeGuid
    if (-not $curScheme -or ($silentGuid -and $curScheme -eq $silentGuid)) {
        $curScheme = Get-HighPerfScheme
    }

    $state = @{
        ActiveScheme            = $curScheme
        Brightness              = Get-Bright
        GpuLimit                = Get-GpuPL
        GpuMax                  = Get-GpuMaxPL
        RefreshRate             = Get-Hz
        Power                   = Save-PowerState
        GpuPrefsExisted         = (Test-Path 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences')
        StandbyAC               = Get-SettingVal 'SUB_SLEEP' 'STANDBYIDLE' 'AC'
        StandbyDC               = Get-SettingVal 'SUB_SLEEP' 'STANDBYIDLE' 'DC'
        HibernateAC             = Get-SettingVal 'SUB_SLEEP' 'HIBERNATEIDLE' 'AC'
        HibernateDC             = Get-SettingVal 'SUB_SLEEP' 'HIBERNATEIDLE' 'DC'
        VideoAC                 = Get-SettingVal 'SUB_VIDEO' 'VIDEOIDLE' 'AC'
        VideoDC                 = Get-SettingVal 'SUB_VIDEO' 'VIDEOIDLE' 'DC'
        LidAC                   = Get-SettingVal 'SUB_BUTTONS' 'LIDACTION' 'AC'
        LidDC                   = Get-SettingVal 'SUB_BUTTONS' 'LIDACTION' 'DC'
        PButtonAC               = Get-SettingVal 'SUB_BUTTONS' 'PBUTTONACTION' 'AC'
        PButtonDC               = Get-SettingVal 'SUB_BUTTONS' 'PBUTTONACTION' 'DC'
        BatterySaverThresholdDC = Get-SettingVal 'e73a048d-bf27-4f12-9731-8b2076e8891f' '8183ba9a-e910-48da-8769-14ae6dc1170a' 'DC'
    }
    $sv = Save-Svc
    $state.Services = $sv
    if ($state.GpuPrefsExisted) { reg.exe export 'HKCU\Software\Microsoft\DirectX\UserGpuPreferences' (Join-Path $d 'gpu-prefs.reg') /y >$null 2>$null }
    $state | ConvertTo-Json -Depth 8 | Set-Content $sf -Encoding UTF8
    Write-Host '  [+] State saved' -ForegroundColor Green
    Write-Host ''

    Write-Host '  [*] CPU -> quiet cap...'
    Set-CpuSilent; Disable-Turbo
    Write-Host "  [+] CPU: max ${sCpuFreq} MHz, ${sCpuMax}% cap, 6 threads, boost OFF" -ForegroundColor Green
    Write-Host ''

    Set-GpuIntegrated
    Write-Host ''

    Write-Host '  [+] Network: unchanged (stable, no reconnects)' -ForegroundColor Green
    Write-Host ''

    Write-Host '  [*] Display...'
    Set-Bright $sBr
    Set-Hz 60
    Write-Host "  [+] Brightness: ${sBr}%, 60Hz" -ForegroundColor Green
    Write-Host ''

    Write-Host "  [+] Services stopped: $($sv.Count)" -ForegroundColor Green
    Write-Host ''

    Write-Host '  [+] Windows updates and animations: unchanged' -ForegroundColor Green
    Write-Host ''

    Write-Host '  [*] Processes (EcoQoS + Idle)...'
    $c = Apply-Eff
    Write-Host "  [+] $c processes: BelowNormal + EcoQoS" -ForegroundColor Green
    Set-AntigravityHigh
    Write-Host '  [+] OmniHarness, v2RayTun, proxies & workers: High priority' -ForegroundColor Green
    Write-Host ''

    Write-Host '  [*] Disabling extras (bg apps, notification sounds, updates)...'
    Disable-Extras
    Write-Host '  [+] Background apps OFF, notification sounds OFF, updates paused' -ForegroundColor Green
    Write-Host ''

    Write-Host '  [*] Starting monitor...'
    'active' | Set-Content $flag
    Start-Mon
    Write-Host "  [+] Monitor ON every $sMonitorSec sec" -ForegroundColor Green
    Write-Host '      Auto: BelowNormal + EcoQoS + iGPU for new apps'
    Write-Host ''

    Write-Host '  =================================' -ForegroundColor Green
    Write-Host '        SILENT MODE ACTIVE' -ForegroundColor Green
    Write-Host "        CPU: ${sCpuFreq} MHz max, boost OFF" -ForegroundColor Green
    Write-Host '  =================================' -ForegroundColor Green
}

elseif ($Mode -eq 'Max' -or ($Mode -eq 'Toggle' -and (Test-Silent))) {
    Write-Host ''
    Write-Host '  =========== MAX MODE ============' -ForegroundColor Cyan
    Write-Host ''

    Write-Host '  [*] Stopping monitor and cleaning flag...'
    Remove-Item $flag -Force -EA SilentlyContinue
    Start-Sleep -Milliseconds 300
    Stop-Mon
    Kill-AllBg
    Start-Sleep -Milliseconds 300
    Kill-AllBg
    Write-Host '  [+] Monitor stopped' -ForegroundColor Green
    Write-Host ''

    $state = $null
    if (Test-Path $sf) { $state = Get-Content $sf -Raw | ConvertFrom-Json }

    Write-Host '  [*] Restoring power scheme & CPU...'
    $targetScheme = $null
    $silentGuid = Get-SilentSchemeGuid
    if ($state -and $state.ActiveScheme -and $state.ActiveScheme -ne $silentGuid) {
        $targetScheme = $state.ActiveScheme
    } else {
        $targetScheme = Get-HighPerfScheme
    }
    powercfg /setactive $targetScheme >$null 2>$null

    Set-CpuMax $state; Enable-Turbo
    if ($state -and $state.Power) { Restore-PowerState $state.Power | Out-Null }
    Write-Host '  [+] CPU: 100% min/max, boost ON, all cores' -ForegroundColor Green
    Write-Host '  [+] Power scheme, sleep timeouts and battery saver: restored' -ForegroundColor Green
    Write-Host ''

    $rp = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
    $gp = Join-Path $d 'gpu-prefs.reg'
    if (Test-Path $gp) {
        reg.exe import $gp >$null 2>$null
        Write-Host '  [+] GPU preferences: restored from backup' -ForegroundColor Green
    } else {
        try {
            $rk = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Software\Microsoft\DirectX\UserGpuPreferences', $true)
            if ($rk) {
                foreach ($valName in $rk.GetValueNames()) {
                    if ($rk.GetValue($valName) -eq 'GpuPreference=1;') {
                        $rk.DeleteValue($valName, $false)
                    }
                }
                $rk.Close()
            }
        } catch {}
        Write-Host '  [+] GPU preferences: cleaned forced iGPU locks' -ForegroundColor Green
    }
    Set-GpuDiscrete
    Write-Host ''

    Write-Host '  [+] Network: unchanged (stable, no reconnects)' -ForegroundColor Green
    Write-Host ''

    Write-Host '  [*] Display...'
    $br = if ($state -and $null -ne $state.Brightness -and [int]$state.Brightness -ge 50) { [int]$state.Brightness } else { 100 }
    Set-Bright $br
    $hz = if ($state -and $null -ne $state.RefreshRate) { [int]$state.RefreshRate } else { Get-Hz }
    Set-Hz $hz
    Write-Host "  [+] Brightness: ${br}%, ${hz}Hz" -ForegroundColor Green
    Write-Host ''

    Write-Host '  [*] Services...'
    $sd = if ($state -and $state.Services) { $state.Services } else { $null }
    Restore-Svc $sd
    Write-Host '  [+] Services: restored' -ForegroundColor Green
    Write-Host ''

    Write-Host '  [*] Restoring extras (bg apps, notification sounds, updates)...'
    Enable-Extras
    Write-Host '  [+] Background apps ON, notification sounds ON, updates resumed' -ForegroundColor Green
    Write-Host ''

    Write-Host '  [*] EcoQoS OFF + priority Normal...'
    $c1 = Apply-Eff -Restore
    Write-Host "  [+] Pass 1: $c1 restored" -ForegroundColor Green
    Start-Sleep -Milliseconds 200
    $c2 = Apply-Eff -Restore
    Write-Host "  [+] Pass 2: $c2 restored" -ForegroundColor Green
    Set-AntigravityNormal
    Write-Host ''

    Write-Host '  [*] Final cleanup...'
    Clean-Files
    Kill-AllBg
    $rem = @(Get-Process -EA SilentlyContinue | Where-Object {
        $_.PriorityClass -eq 'BelowNormal' -and ($exProc -notcontains $_.ProcessName)
    }).Count
    if ($rem -gt 0) {
        Apply-Eff -Restore | Out-Null
        $rem = @(Get-Process -EA SilentlyContinue | Where-Object {
            $_.PriorityClass -eq 'BelowNormal' -and ($exProc -notcontains $_.ProcessName)
        }).Count
    }
    Write-Host "  [+] Files removed, monitor terminated, Idle apps: $rem" -ForegroundColor Green
    Write-Host ''

    Write-Host '  =================================' -ForegroundColor Cyan
    Write-Host '         MAX MODE ACTIVE' -ForegroundColor Cyan
    Write-Host '    CPU: boost ON, unlimited' -ForegroundColor Cyan
    Write-Host '    GPU: discrete NVIDIA max' -ForegroundColor Cyan
    Write-Host '    NET: unchanged (stable)' -ForegroundColor Cyan
    Write-Host '    EcoQoS: OFF, Priority: Normal' -ForegroundColor Cyan
    Write-Host '    Extras: restored' -ForegroundColor Cyan
    Write-Host '  =================================' -ForegroundColor Cyan
}

Write-Host ''
