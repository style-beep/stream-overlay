# DonationAlerts — получить socket_connection_token и обновить HTML файлы
# Запускай перед каждым стримом

$DA_ACCESS_TOKEN = "eyJ0eXAiOiJKV1QiLCJhbGciOiJSUzI1NiJ9.eyJhdWQiOiIxOTQ5MCIsImp0aSI6IjhlZjEyYTc1NmY4ZDExMzM2ZGUxNWJjZjliY2NjZGJlMDlmYjkyYzZkMDQyNmU2MDU4ODY4YmNiNDNkMGRmMTZiYjBjNTIxMjdkZTE2NWMzIiwiaWF0IjoxNzgyMDU4MTkyLjY1NDgsIm5iZiI6MTc4MjA1ODE5Mi42NTQ4LCJleHAiOjE4MTM1OTQxOTIuNjM4MSwic3ViIjoiMTU1Mzk0MTUiLCJzY29wZXMiOlsib2F1dGgtZG9uYXRpb24taW5kZXgiLCJvYXV0aC11c2VyLXNob3ciLCJvYXV0aC1kb25hdGlvbi1zdWJzY3JpYmUiXX0.C8qqgBobf00e76EULIdzrvovUbeoCgvYmzSv95lg6rchiTbr3TYITaujhCItCukOV2Hk1MA5h6Go2Jom196Ew4T37ztigFMe6fpEJRwoCqvcg_1anZdTzLqXF_BkQ7W-4ZVFBAw9CmaXIzTvD5Ujtq35uw-vuuOdSRUf26g4A4Km-Yl43R_IMd1DAsJWRUesVqWIPqBJ5Rh_sr48gDfDptxtYn0znpWhTBM9S2K7K02hy-yyQvdXL5BKD6tAHXYeQxzXAjxFUf7MbAEk7jSdyk2jIlJ4MZjJLvDGxaaUK19YomPRHGJ1uOuVf8dikJzOm7R6dFUzBoouHu0gIhV_lnqIFONKdT2X7mojBqGtMiRJ3REYs2goMJxLVH_lDarr8APAGLhHnu35M8GHS9qG3hXU5deTL6Zmp51WhmWw3viFA9Lqhtw2Bo4bR7TsqY_CYQSS21fiiuLC1APDJeOHf43EW0m_tsVi7IkKxJ4Dt7JLVzWL_eK-WrDfk0TB8OO1W6vR6569Rf5GzHmMD926CvQ39KuMid0O3m8ptm7d_AuyplaTdTJvvCg_pw9PdmSrtp6FBI2xJPwIHrSMNxBhsjm4eRhpWFSroycsJugGiyzwoc49jkUCE_4LmfJ6qe1EDO8Lkb9bNErqhljQcHuujXnXQbZrEVj-ZU5Xv1vHEGc"

Write-Host "========================================" -ForegroundColor DarkRed
Write-Host "  DonationAlerts — обновление токена" -ForegroundColor Red
Write-Host "========================================" -ForegroundColor DarkRed
Write-Host ""
Write-Host "Получаю socket_connection_token..." -ForegroundColor Cyan

$headers = @{ Authorization = "Bearer $DA_ACCESS_TOKEN" }
$response = Invoke-RestMethod -Uri "https://www.donationalerts.com/api/v1/user/oauth" -Headers $headers

$socketToken = $response.data.socket_connection_token
$userId = $response.data.id

Write-Host "User ID: $userId" -ForegroundColor Green
Write-Host "Socket Token: OK" -ForegroundColor Green
Write-Host ""

$DIR = Split-Path -Parent $MyInvocation.MyCommand.Path

foreach ($file in @("всплывающие-сообщения.html", "донат-бар.html")) {
    $path = "$DIR\$file"
    $content = Get-Content $path -Raw -Encoding UTF8
    $content = $content -replace "const DA_USER_ID=\d+;", "const DA_USER_ID=$userId;"
    $content = $content -replace "const DA_SOCKET_TOKEN='[^']*';", "const DA_SOCKET_TOKEN='$socketToken';"
    Set-Content $path $content -Encoding UTF8
    Write-Host "$file обновлён ✓" -ForegroundColor Green
}

Write-Host ""
Write-Host "Готово! Нажми Refresh в OBS на:" -ForegroundColor Yellow
Write-Host "  - всплывающие-сообщения.html" -ForegroundColor White
Write-Host "  - донат-бар.html" -ForegroundColor White
Write-Host ""
Write-Host "Нажми Enter для выхода..."
Read-Host
