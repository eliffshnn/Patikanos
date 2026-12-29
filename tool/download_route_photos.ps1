# Rota fotoğraflarını Wikimedia Commons'tan indirir: assets/routes/R01.jpg ... R24.jpg
# Liste ve lisans bilgileri: assets/routes/photos.json
# Proje kök klasöründe çalıştırın:  powershell -ExecutionPolicy Bypass -File tool\download_route_photos.ps1
# Var olan dosyalar atlanır; baştan indirmek için önce assets\routes\*.jpg dosyalarını silin.

$ErrorActionPreference = 'Stop'
$photos = Get-Content -Raw -Encoding UTF8 'assets/routes/photos.json' | ConvertFrom-Json
$agent = 'Patikanos student project (MSKU SE3003; github.com/eliffshnn/Patikanos)'
$ok = 0; $failed = @()

foreach ($p in $photos) {
    if (Test-Path $p.file) { $ok++; continue }
    $name = $p.commons_file.Substring(5)  # "File:" kısmını at
    $url = 'https://commons.wikimedia.org/wiki/Special:FilePath/' + [uri]::EscapeDataString($name) + '?width=960'
    try {
        Invoke-WebRequest -Uri $url -OutFile $p.file -UserAgent $agent -UseBasicParsing
        Write-Host "$($p.id) indirildi: $($p.caption)"
        $ok++
        Start-Sleep -Milliseconds 300
    } catch {
        Write-Host "$($p.id) İNDİRİLEMEDİ: $($_.Exception.Message)" -ForegroundColor Red
        $failed += $p.id
    }
}

Write-Host ""
Write-Host "$ok / $($photos.Count) fotoğraf hazır."
if ($failed.Count -gt 0) { Write-Host "İndirilemeyenler: $($failed -join ', ')" -ForegroundColor Red }
