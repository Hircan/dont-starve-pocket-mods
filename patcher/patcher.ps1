[CmdletBinding()]
param([string]$Serial,[switch]$NoStack99,[switch]$Yes,[string]$ApkFolder)
# Don't Starve: Pocket Edition 1.19.22 mod patcher (Windows PowerShell 5.1+).
# Reads the game you already own from your phone, patches it on this PC, signs
# it with a key made on this PC and installs it back. Nothing is uploaded.
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
$root=$PSScriptRoot
$tools=Join-Path $root 'tools';$work=Join-Path $root 'work';$keys=Join-Path $root 'keys';$originals=Join-Path $root 'original-apks'
$package='com.kleientertainment.doNotStarvePocket'
New-Item -ItemType Directory -Force -Path $tools,$work,$keys | Out-Null

function Say([string]$t){Write-Host $t}
function Fail([string]$t){Write-Host ''; Write-Host ('[중단] '+$t) -ForegroundColor Red; exit 1}
function Ask([string]$q,[bool]$default){if($Yes){return $default};$d=$(if($default){'Y/n'}else{'y/N'});$a=Read-Host ($q+' ['+$d+']');if([string]::IsNullOrWhiteSpace($a)){return $default};return $a -match '^[yY]'}

Say '=== 돈 스타브 포켓 에디션 모드 패처 (1.19.22) ==='
Say '휴대폰에 설치된 정품 게임을 이 PC로 가져와 모드 기능을 넣고 다시 설치합니다.'
Say '게임 파일은 이 PC 밖으로 보내지 않습니다.'
Say ''

# --- 1. tools (official download sites, pinned SHA-256) ---
$records=@(Get-Content (Join-Path $root 'tools.json') -Raw | ConvertFrom-Json | ForEach-Object {$_})
foreach($r in $records){
  $name=[IO.Path]::GetFileName(([Uri]$r.url).AbsolutePath)
  $dl=Join-Path $tools ('dl\'+$name)
  $done=Join-Path $tools ($r.id+'\.'+$name+'.ok')
  if(Test-Path -LiteralPath $done){continue}
  New-Item -ItemType Directory -Force -Path (Split-Path $dl),(Join-Path $tools $r.id) | Out-Null
  if(!(Test-Path -LiteralPath $dl) -or (Get-FileHash -LiteralPath $dl -Algorithm SHA256).Hash -ne $r.sha256){
    Say ('도구 받는 중: '+$name)
    Invoke-WebRequest -Uri $r.url -OutFile $dl -UseBasicParsing
  }
  if((Get-FileHash -LiteralPath $dl -Algorithm SHA256).Hash -ne $r.sha256){Remove-Item -LiteralPath $dl -Force;Fail ($name+' 의 해시가 맞지 않습니다. 다시 실행해 보세요.')}
  if($r.unzip){Expand-Archive -LiteralPath $dl -DestinationPath (Join-Path $tools $r.id) -Force}else{Copy-Item -LiteralPath $dl -Destination (Join-Path $tools $r.id) -Force}
  Set-Content -LiteralPath $done -Value $r.sha256
}
function Find-One([string]$dir,[string]$file){$f=@(Get-ChildItem -LiteralPath $dir -Recurse -Filter $file -File | Select-Object -First 1);if($f.Count -eq 0){Fail ('도구 파일 없음: '+$file)};return $f[0].FullName}
$node=Find-One (Join-Path $tools 'node') 'node.exe'
$java=Find-One (Join-Path $tools 'jre') 'java.exe'
$keytool=Find-One (Join-Path $tools 'jre') 'keytool.exe'
$apksigner=Find-One (Join-Path $tools 'build-tools') 'apksigner.jar'
$zipalign=Find-One (Join-Path $tools 'build-tools') 'zipalign.exe'
$adb=Find-One (Join-Path $tools 'platform-tools') 'adb.exe'
$smaliCp=(Join-Path $tools 'smali')+'\*'
# Windows PowerShell 5.1 turns any stderr line of a native tool into an error under Stop; tools such as keytool print notes there.
function Run([string]$exe,[string[]]$a,[string]$what){$old=$ErrorActionPreference;$ErrorActionPreference='Continue';try{$out=& $exe @a 2>&1}finally{$ErrorActionPreference=$old};if($LASTEXITCODE -ne 0){$out | Select-Object -Last 15 | ForEach-Object {Write-Host $_};Fail ($what+' 실패')};return $out}

# --- 2. phone ---
if(!$ApkFolder){
  & $adb start-server | Out-Null
  $devices=@(& $adb devices | Select-Object -Skip 1 | Where-Object {$_ -match '\tdevice$'} | ForEach-Object {($_ -split "`t")[0]})
  if(!$Serial){
    if($devices.Count -eq 0){Fail '연결된 휴대폰이 없습니다. USB 디버깅을 켜고, 휴대폰에 뜨는 "USB 디버깅 허용"을 눌러 주세요.'}
    if($devices.Count -gt 1){Say '연결된 기기:';for($i=0;$i -lt $devices.Count;$i++){Say ("  {0}. {1}" -f ($i+1),$devices[$i])};$Serial=$devices[[int](Read-Host '번호를 고르세요')-1]}else{$Serial=$devices[0]}
  }
  Say ('기기: '+$Serial)
  $paths=@(& $adb -s $Serial shell pm path $package | ForEach-Object {$_.Trim() -replace '^package:',''} | Where-Object {$_ -match '^/data/app/.+\.apk$'})
  if($paths.Count -eq 0){Fail '휴대폰에 돈 스타브 포켓 에디션이 없습니다. Play 스토어에서 설치한 뒤 다시 실행하세요.'}
  $inDir=Join-Path $work 'input';Remove-Item -LiteralPath $inDir -Recurse -Force -ErrorAction SilentlyContinue;New-Item -ItemType Directory -Force -Path $inDir | Out-Null
  Say '휴대폰에서 게임 APK를 가져오는 중...'
  foreach($p in $paths){Run $adb @('-s',$Serial,'pull',$p,(Join-Path $inDir (Split-Path $p -Leaf))) 'APK 가져오기' | Out-Null}
}else{$inDir=$ApkFolder}

# The phone may already run an earlier patched build: patch from the saved originals then.
$known=@{'base.apk'='66BE955EA41481763C1B56399FCE824B84449FD94E9048088EB7D5432E7D9873';'split_assets_dsandroid.apk'='2F2B1E1E31A7EEB67F596F60D49F60E66E0A9EA8C3D17D39A05C7013B1F2858F'}
$base=Join-Path $inDir 'base.apk'
if(!(Test-Path -LiteralPath $base)){Fail 'base.apk 를 찾지 못했습니다.'}
$isOriginal=(Get-FileHash -LiteralPath $base -Algorithm SHA256).Hash -eq $known['base.apk']
if($isOriginal){
  New-Item -ItemType Directory -Force -Path $originals | Out-Null
  Get-ChildItem -LiteralPath $inDir -Filter *.apk | Copy-Item -Destination $originals -Force
  $source=$inDir
}elseif(Test-Path -LiteralPath (Join-Path $originals 'base.apk')){
  Say '이미 패치된 게임입니다. 처음 패치할 때 보관한 정품 APK로 다시 만듭니다.'
  $source=$originals
}else{
  Fail '정품 1.19.22 버전이 아닙니다. Play 스토어 1.19.22 버전만 지원합니다.'
}

# --- 3. patch ---
$stack=-not $NoStack99
if(-not $NoStack99 -and -not $Yes){$stack=Ask '아이템 겹치기 한도를 99개로 늘릴까요? (게임 밸런스가 바뀝니다)' $true}
$unsigned=Join-Path $work 'unsigned';Remove-Item -LiteralPath $unsigned -Recurse -Force -ErrorAction SilentlyContinue
Say '패치하는 중... (1~3분)'
$args2=@((Join-Path $root 'engine\patch.cjs'),'--in',$source,'--out',$unsigned,'--java',$java,'--smali-cp',$smaliCp)
if($stack){$args2+='--stack99'}
Run $node $args2 '패치' | Out-Null

# --- 4. sign with this PC's own key ---
$ks=Join-Path $keys 'patcher.p12';$passFile=Join-Path $keys 'password.txt'
if(!(Test-Path -LiteralPath $ks)){
  $pass=-join ((48..57)+(65..90)+(97..122) | Get-Random -Count 32 | ForEach-Object {[char]$_})
  Set-Content -LiteralPath $passFile -Value $pass -NoNewline
  Run $keytool @('-genkeypair','-keystore',$ks,'-storetype','PKCS12','-storepass',$pass,'-alias','dspatcher','-keyalg','RSA','-keysize','2048','-validity','10000','-dname','CN=DS Pocket Patcher (local key)') '서명 키 만들기' | Out-Null
  Say '이 PC 전용 서명 키를 만들었습니다 (keys 폴더). 다음 업데이트에도 같은 키가 필요하니 지우지 마세요.'
}
$env:DS_PATCHER_PASS=(Get-Content -LiteralPath $passFile -Raw).Trim()
$signed=Join-Path $work 'signed';Remove-Item -LiteralPath $signed -Recurse -Force -ErrorAction SilentlyContinue;New-Item -ItemType Directory -Force -Path $signed | Out-Null
try{
  foreach($f in Get-ChildItem -LiteralPath $unsigned -Filter *.apk){
    $aligned=Join-Path $work ('aligned-'+$f.Name);$out=Join-Path $signed $f.Name
    Run $zipalign @('-P','16','-f','4',$f.FullName,$aligned) '정렬' | Out-Null
    Run $java @('-jar',$apksigner,'sign','--ks',$ks,'--ks-key-alias','dspatcher','--ks-pass','env:DS_PATCHER_PASS','--v1-signing-enabled','true','--v2-signing-enabled','true','--v3-signing-enabled','true','--v4-signing-enabled','false','--out',$out,$aligned) '서명' | Out-Null
    Remove-Item -LiteralPath $aligned -Force
  }
}finally{Remove-Item Env:\DS_PATCHER_PASS -ErrorAction SilentlyContinue}
$apks=@(Get-ChildItem -LiteralPath $signed -Filter *.apk | ForEach-Object FullName)
foreach($a in $apks){Run $java @('-jar',$apksigner,'verify',$a) '서명 확인' | Out-Null}
Say ('패치 완료: '+$signed)
if($ApkFolder){Say '-ApkFolder 모드라서 설치는 하지 않습니다.';exit 0}

# --- 5. install ---
function Cert([string]$apk){$o=(Run $java @('-jar',$apksigner,'verify','--print-certs',$apk) '서명 읽기')|Out-String;if($o -match 'certificate SHA-256 digest: ([0-9a-f]{64})'){return $Matches[1]};return ''}
$same=(Cert $base) -eq (Cert (Join-Path $signed 'base.apk'))
if($same){
  Say '이전에 이 PC로 패치한 게임 위에 업데이트합니다. 세이브는 그대로 남습니다.'
  Run $adb (@('-s',$Serial,'install-multiple','-r')+$apks) '설치' | Out-Null
}else{
  Write-Host ''
  Write-Host '!!! 중요: 정품 앱과 서명이 달라서 정품 앱을 먼저 지워야 합니다.' -ForegroundColor Yellow
  Write-Host '!!! 휴대폰 안의 세이브(진행 중인 월드)가 모두 지워집니다. 되돌릴 수 없습니다.' -ForegroundColor Yellow
  Write-Host '!!! 나중에 정품으로 돌아가려면 패치 앱을 지우고 Play 스토어에서 다시 설치하면 됩니다.' -ForegroundColor Yellow
  if($Yes){Fail '-Yes 로는 정품 삭제를 진행하지 않습니다. 직접 실행해 확인해 주세요.'}
  $c=Read-Host '계속하려면 "세이브 삭제 동의" 를 그대로 입력하세요'
  if($null -eq $c -or $c.Trim() -ne '세이브 삭제 동의'){Fail '취소했습니다. 휴대폰은 바뀌지 않았습니다.'}
  Run $adb @('-s',$Serial,'uninstall',$package) '정품 앱 삭제' | Out-Null
  Run $adb (@('-s',$Serial,'install-multiple')+$apks) '설치' | Out-Null
}
Say '게임 설치 완료.'

# --- 6. mods ---
$dir='/sdcard/Download/DSMods_Mobile'
Run $adb @('-s',$Serial,'shell','mkdir','-p',$dir) '폴더 만들기' | Out-Null
Run $adb @('-s',$Serial,'push',(Join-Path $root 'mods\DS_Mobile_Mods.zip'),($dir+'/DS_Mobile_Mods.zip')) '모드 복사' | Out-Null
& $adb -s $Serial shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d ('file://'+$dir+'/DS_Mobile_Mods.zip') | Out-Null
Say ''
Say '끝났습니다. 게임에서: 옵션 > 모드 > 모드 가져오기 > 휴대폰에서 선택 > Download/DSMods_Mobile/DS_Mobile_Mods.zip'
Say '가져온 뒤 쓰고 싶은 모드를 활성화하고 "저장 및 재시작"을 누르세요.'
