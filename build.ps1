# 打包 Magisk 模块 zip —— 在仓库根目录运行: .\build.ps1
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$root = $PSScriptRoot
$ver = (Get-Content "$root\module.prop" | Where-Object { $_ -match '^version=' }) -replace '^version=',''
$zipPath = Join-Path $root "adb_tcp_$ver.zip"
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

$moduleFiles = @(
  'module.prop',
  'service.sh',
  'uninstall.sh',
  'META-INF/com/google/android/update-binary',
  'META-INF/com/google/android/updater-script'
)
$execFiles = @('service.sh','uninstall.sh','META-INF/com/google/android/update-binary')
$mode755 = [int](-2115829760)  # 0x81ED0000 -> 0100755
$mode644 = [int](-2119172096)  # 0x81A40000 -> 0100644

$zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
foreach ($rel in $moduleFiles) {
  $src = Join-Path $root ($rel -replace '/','\')
  # 统一转 LF、去 BOM
  $text = [System.IO.File]::ReadAllText($src) -replace "`r`n", "`n"
  $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($text)
  $entry = $zip.CreateEntry($rel, [System.IO.Compression.CompressionLevel]::Optimal)
  $entry.ExternalAttributes = if ($rel -in $execFiles) { $mode755 } else { $mode644 }
  $es = $entry.Open(); $es.Write($bytes, 0, $bytes.Length); $es.Dispose()
}
$zip.Dispose()
Write-Output "OK: $zipPath ($([math]::Round((Get-Item $zipPath).Length/1KB,1)) KB)"
