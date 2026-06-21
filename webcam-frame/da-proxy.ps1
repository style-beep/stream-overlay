# DonationAlerts Proxy — zapuskaj pered strimom, derzhi okno otkrytym
param()
[System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12

$DA_ACCESS_TOKEN = "eyJ0eXAiOiJKV1QiLCJhbGciOiJSUzI1NiJ9.eyJhdWQiOiIxOTQ5MCIsImp0aSI6IjhlZjEyYTc1NmY4ZDExMzM2ZGUxNWJjZjliY2NjZGJlMDlmYjkyYzZkMDQyNmU2MDU4ODY4YmNiNDNkMGRmMTZiYjBjNTIxMjdkZTE2NWMzIiwiaWF0IjoxNzgyMDU4MTkyLjY1NDgsIm5iZiI6MTc4MjA1ODE5Mi42NTQ4LCJleHAiOjE4MTM1OTQxOTIuNjM4MSwic3ViIjoiMTU1Mzk0MTUiLCJzY29wZXMiOlsib2F1dGgtZG9uYXRpb24taW5kZXgiLCJvYXV0aC11c2VyLXNob3ciLCJvYXV0aC1kb25hdGlvbi1zdWJzY3JpYmUiXX0.C8qqgBobf00e76EULIdzrvovUbeoCgvYmzSv95lg6rchiTbr3TYITaujhCItCukOV2Hk1MA5h6Go2Jom196Ew4T37ztigFMe6fpEJRwoCqvcg_1anZdTzLqXF_BkQ7W-4ZVFBAw9CmaXIzTvD5Ujtq35uw-vuuOdSRUf26g4A4Km-Yl43R_IMd1DAsJWRUesVqWIPqBJ5Rh_sr48gDfDptxtYn0znpWhTBM9S2K7K02hy-yyQvdXL5BKD6tAHXYeQxzXAjxFUf7MbAEk7jSdyk2jIlJ4MZjJLvDGxaaUK19YomPRHGJ1uOuVf8dikJzOm7R6dFUzBoouHu0gIhV_lnqIFONKdT2X7mojBqGtMiRJ3REYs2goMJxLVH_lDarr8APAGLhHnu35M8GHS9qG3hXU5deTL6Zmp51WhmWw3viFA9Lqhtw2Bo4bR7TsqY_CYQSS21fiiuLC1APDJeOHf43EW0m_tsVi7IkKxJ4Dt7JLVzWL_eK-WrDfk0TB8OO1W6vR6569Rf5GzHmMD926CvQ39KuMid0O3m8ptm7d_AuyplaTdTJvvCg_pw9PdmSrtp6FBI2xJPwIHrSMNxBhsjm4eRhpWFSroycsJugGiyzwoc49jkUCE_4LmfJ6qe1EDO8Lkb9bNErqhljQcHuujXnXQbZrEVj-ZU5Xv1vHEGc"
$PORT      = 7890
$QUEUE_FILE = "$env:TEMP\da_queue.json"

Write-Host "================================================" -ForegroundColor DarkRed
Write-Host "  DonationAlerts Proxy  port $PORT" -ForegroundColor Red
Write-Host "================================================" -ForegroundColor DarkRed
Write-Host ""

# Inicializiruem fajl ocheredi (bez BOM)
[System.IO.File]::WriteAllText($QUEUE_FILE, "[]", [System.Text.UTF8Encoding]::new($false))

# Poluchaem tokeny
Write-Host "Poluchayu dannye DA..." -ForegroundColor Cyan
$h = @{ Authorization = "Bearer $DA_ACCESS_TOKEN" }
$ui = Invoke-RestMethod "https://www.donationalerts.com/api/v1/user/oauth" -Headers $h
$DA_USER_ID      = $ui.data.id
$DA_SOCKET_TOKEN = $ui.data.socket_connection_token
Write-Host "User ID: $DA_USER_ID  Socket: OK" -ForegroundColor Green
Write-Host ""

# DA WebSocket v fone cherez Start-Job
$daJob = Start-Job -ScriptBlock {
    param($token, $userId, $accessToken, $queueFile)
    [System.Net.ServicePointManager]::SecurityProtocol = [System.Net.SecurityProtocolType]::Tls12

    function Write-Q ([string]$item) {
        $enc = [System.Text.UTF8Encoding]::new($false)
        # Sohranyaem s tajmstampom chtoby oba browser source uspeli prochitat
        $ts = [System.DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
        $wrapped = '{"ts":' + $ts + ',"d":' + $item.Trim() + '}'
        $cur = "[]"
        if (Test-Path $queueFile) { $cur = [System.IO.File]::ReadAllText($queueFile, $enc) }
        if (-not $cur -or $cur.Trim() -eq "") { $cur = "[]" }
        $inner = $cur.Trim().TrimStart('[').TrimEnd(']').Trim()
        if ($inner) { $newContent = "[$inner,$wrapped]" } else { $newContent = "[$wrapped]" }
        [System.IO.File]::WriteAllText($queueFile, $newContent, $enc)
        Write-Output "[DA] Donat zapisano: $item"
    }

    $ct = [System.Threading.CancellationToken]::None
    while ($true) {
        $ws = $null
        try {
            $ws  = [System.Net.WebSockets.ClientWebSocket]::new()
            $uri = [System.Uri]::new("wss://centrifugo.donationalerts.com/connection/websocket")
            $ws.ConnectAsync($uri, $ct).Wait(10000) | Out-Null

            # Connect
            $msg = '{"id":1,"params":{"token":"' + $token + '"}}'
            $b = [System.Text.Encoding]::UTF8.GetBytes($msg)
            $ws.SendAsync([System.ArraySegment[byte]]::new($b), [System.Net.WebSockets.WebSocketMessageType]::Text, $true, $ct).Wait()

            $buf = [byte[]]::new(8192)
            $r   = $ws.ReceiveAsync([System.ArraySegment[byte]]::new($buf), $ct).GetAwaiter().GetResult()
            $txt = [System.Text.Encoding]::UTF8.GetString($buf, 0, $r.Count)
            if ($txt -notmatch '"client"\s*:\s*"([^"]+)"') { throw "No clientID: $txt" }
            $clientID = $Matches[1]
            Write-Output "[DA] Connected client: $clientID"

            # Subscription token
            $channel = '$alerts:donation_' + $userId
            $body    = '{"channels":["' + $channel + '"],"client":"' + $clientID + '"}'
            $sh      = @{ Authorization = "Bearer $accessToken"; "Content-Type" = "application/json" }
            $sr      = Invoke-RestMethod "https://www.donationalerts.com/api/v1/centrifuge/subscribe" -Method POST -Body $body -Headers $sh
            $subTok  = $sr.channels[0].token
            if (-not $subTok) { throw "No sub token" }
            Write-Output "[DA] Sub token: OK"

            # Subscribe
            $msg2 = '{"id":2,"method":1,"params":{"channel":"' + $channel + '","token":"' + $subTok + '"}}'
            $b2   = [System.Text.Encoding]::UTF8.GetBytes($msg2)
            $ws.SendAsync([System.ArraySegment[byte]]::new($b2), [System.Net.WebSockets.WebSocketMessageType]::Text, $true, $ct).Wait()

            $buf2 = [byte[]]::new(8192)
            $r2   = $ws.ReceiveAsync([System.ArraySegment[byte]]::new($buf2), $ct).GetAwaiter().GetResult()
            $txt2 = [System.Text.Encoding]::UTF8.GetString($buf2, 0, $r2.Count)
            Write-Output "[DA] Subscribe response: $txt2"
            Write-Output "[DA] Listening on $channel"

            # Main loop
            $big = [byte[]]::new(65536)
            while ($ws.State -eq [System.Net.WebSockets.WebSocketState]::Open) {
                $seg = [System.ArraySegment[byte]]::new($big)
                $rx  = $ws.ReceiveAsync($seg, $ct).GetAwaiter().GetResult()
                if ($rx.MessageType -eq [System.Net.WebSockets.WebSocketMessageType]::Close) { break }
                $m = [System.Text.Encoding]::UTF8.GetString($big, 0, $rx.Count)
                if (-not $m -or $m -eq '{}') {
                    $pong = [System.Text.Encoding]::UTF8.GetBytes('{}')
                    $ws.SendAsync([System.ArraySegment[byte]]::new($pong), [System.Net.WebSockets.WebSocketMessageType]::Text, $true, $ct).Wait()
                    continue
                }
                Write-Output "[DA] Msg: $m"
                if ($m -match '"data"') {
                    Write-Q $m
                }
            }
        } catch {
            Write-Output "[DA] Error: $_"
        } finally {
            if ($ws) { try { $ws.Dispose() } catch {} }
        }
        Write-Output "[DA] Reconnecting in 5s..."
        Start-Sleep 5
    }
} -ArgumentList $DA_SOCKET_TOKEN, $DA_USER_ID, $DA_ACCESS_TOKEN, $QUEUE_FILE

Write-Host "DA job started (ID: $($daJob.Id))" -ForegroundColor Green
Write-Host ""

# HTTP server v glavnom potoke
$listener = [System.Net.HttpListener]::new()
$listener.Prefixes.Add("http://localhost:$PORT/")
$listener.Start()
Write-Host "HTTP server: http://localhost:$PORT/  (Ctrl+C to stop)" -ForegroundColor Green
Write-Host ""

try {
    $httpTask = $listener.GetContextAsync()
    while ($true) {
        # Pokazyvaem output iz DA job
        $jobOut = Receive-Job $daJob
        foreach ($line in $jobOut) {
            if ($line) { Write-Host $line -ForegroundColor Cyan }
        }

        # Obrabatываem HTTP zaprosy (neblokyruyushche)
        if ($httpTask.IsCompleted) {
            $ctx  = $httpTask.Result
            $resp = $ctx.Response
            $resp.Headers.Add("Access-Control-Allow-Origin", "*")
            $resp.Headers.Add("Cache-Control", "no-cache")
            $resp.ContentType = "application/json; charset=utf-8"

            if ($ctx.Request.HttpMethod -eq "OPTIONS") {
                $resp.StatusCode = 200
                $resp.Close()
                continue
            }

            $path = $ctx.Request.Url.AbsolutePath
            Write-Host "[HTTP] $($ctx.Request.HttpMethod) $path from $($ctx.Request.RemoteEndPoint)" -ForegroundColor DarkGray
            if ($path -eq "/donation") {
                $utf8nb = [System.Text.UTF8Encoding]::new($false)
                $content = "[]"
                if (Test-Path $QUEUE_FILE) {
                    $raw = [System.IO.File]::ReadAllText($QUEUE_FILE, $utf8nb)
                    if (-not $raw -or $raw.Trim() -eq "") { $raw = "[]" }
                    # Udalyaem donaty starshe 5 sekund, ostavlyaem novye
                    $now = [System.DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
                    $cutoff = $now - 5000
                    # Vozvrashchaem vse donaty, ochistka proishodit po tajmstampu
                    $content = $raw
                    # Sohranyaem tolko novye (menshe 5s)
                    $kept = [System.Text.RegularExpressions.Regex]::Matches($raw, '\{"ts":(\d+),"d":\{[^}]+(?:\{[^}]*\}[^}]*)*\}+\}')
                    $newItems = @()
                    foreach ($m in $kept) {
                        if ([long]$m.Groups[1].Value -gt $cutoff) { $newItems += $m.Value }
                    }
                    if ($newItems.Count -gt 0) {
                        [System.IO.File]::WriteAllText($QUEUE_FILE, "[" + ($newItems -join ",") + "]", $utf8nb)
                    } else {
                        [System.IO.File]::WriteAllText($QUEUE_FILE, "[]", $utf8nb)
                    }
                }
                $json  = '{"status":"ok","donations":' + $content + '}'
                if ($content -ne "[]") { Write-Host "[HTTP] Otdayu donaty: $json" -ForegroundColor Magenta }
                $bytes = [System.Text.Encoding]::UTF8.GetBytes($json)
                $resp.ContentLength64 = $bytes.Length
                $resp.OutputStream.Write($bytes, 0, $bytes.Length)
            } else {
                $resp.StatusCode = 404
            }
            $resp.Close()
            $httpTask = $listener.GetContextAsync()
        }

        Start-Sleep -Milliseconds 100
    }
} finally {
    $listener.Stop()
    Stop-Job $daJob
    Remove-Job $daJob
    Write-Host "Stopped." -ForegroundColor Yellow
}
