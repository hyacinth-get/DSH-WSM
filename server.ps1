$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'StudyBot.psm1') -Force
Import-StudyBotEnv

$port = 8765
if (-not [string]::IsNullOrWhiteSpace($env:PORT)) {
    $parsedPort = 0
    if (-not [int]::TryParse($env:PORT, [ref]$parsedPort) -or $parsedPort -lt 1024 -or $parsedPort -gt 65535) {
        throw 'PORT must be a number between 1024 and 65535.'
    }
    $port = $parsedPort
}

function Send-Json {
    param($Response, $Value, [int]$StatusCode = 200)

    $json = ConvertTo-Json -InputObject $Value -Depth 20 -Compress
    $bytes = [Text.Encoding]::UTF8.GetBytes($json)
    $Response.StatusCode = $StatusCode
    $Response.ContentType = 'application/json; charset=utf-8'
    $Response.Headers['X-Content-Type-Options'] = 'nosniff'
    $Response.Headers['Cache-Control'] = 'no-store'
    $Response.OutputStream.Write($bytes, 0, $bytes.Length)
}

$staticFiles = @{
    '/' = @{ path = 'index.html'; type = 'text/html; charset=utf-8' }
    '/styles.css' = @{ path = 'styles.css'; type = 'text/css; charset=utf-8' }
    '/app.js' = @{ path = 'app.js'; type = 'text/javascript; charset=utf-8' }
}

$listener = [Net.HttpListener]::new()
$listener.Prefixes.Add("http://127.0.0.1:$port/")
$listener.Start()
Write-Host "Starry Sky Study Bot is running at http://127.0.0.1:$port/ (Ctrl+C to stop)"

try {
    while ($listener.IsListening) {
        $context = $listener.GetContext()
        $request = $context.Request
        $response = $context.Response

        try {
            $path = $request.Url.AbsolutePath
            if ($request.HttpMethod -eq 'GET' -and $path -eq '/api/config') {
                Send-Json -Response $response -Value @{
                    configured = -not [string]::IsNullOrWhiteSpace($env:AI_API_KEY)
                    model = $(if ([string]::IsNullOrWhiteSpace($env:AI_MODEL)) { 'gpt-4o-mini' } else { $env:AI_MODEL })
                }
            }
            elseif ($request.HttpMethod -eq 'POST' -and $path -eq '/api/chat') {
                if ($request.ContentLength64 -gt 65536) {
                    Send-Json -Response $response -Value @{ error = 'Request is too large.' } -StatusCode 413
                }
                else {
                    $reader = [IO.StreamReader]::new($request.InputStream, $request.ContentEncoding)
                    try {
                        $bodyText = $reader.ReadToEnd()
                    }
                    finally {
                        $reader.Dispose()
                    }

                    if ($bodyText.Length -gt 65536) {
                        Send-Json -Response $response -Value @{ error = 'Request is too large.' } -StatusCode 413
                    }
                    else {
                        $config = Get-StudyBotConfig
                        if ([string]::IsNullOrWhiteSpace($config.ApiKey)) {
                            Send-Json -Response $response -Value @{
                                error = 'AI provider is not configured. Add AI_API_KEY to your .env file and restart the app.'
                            } -StatusCode 503
                        }
                        else {
                            try {
                                $chatRequest = ConvertFrom-Json -InputObject $bodyText
                                $payload = New-StudyBotPayload -Request $chatRequest -Model $config.Model
                            }
                            catch {
                                Send-Json -Response $response -Value @{ error = $_.Exception.Message } -StatusCode 400
                                continue
                            }

                            $providerBody = ConvertTo-Json -InputObject $payload -Depth 20 -Compress
                            try {
                                $providerResponse = Invoke-RestMethod -Uri $config.BaseUrl -Method Post `
                                    -Headers @{ Authorization = "Bearer $($config.ApiKey)" } `
                                    -ContentType 'application/json; charset=utf-8' `
                                    -Body $providerBody -TimeoutSec 90
                                $answer = $providerResponse.choices[0].message.content
                                if ([string]::IsNullOrWhiteSpace([string]$answer)) {
                                    throw 'The AI provider returned an empty response.'
                                }
                                Send-Json -Response $response -Value @{ answer = [string]$answer }
                            }
                            catch {
                                Write-Warning 'AI provider request failed.'
                                Send-Json -Response $response -Value @{
                                    error = 'The AI provider request failed. Check your API URL, key, model, and network connection.'
                                } -StatusCode 502
                            }
                        }
                    }
                }
            }
            elseif ($request.HttpMethod -eq 'GET' -and $staticFiles.ContainsKey($path)) {
                $file = Join-Path (Join-Path $PSScriptRoot 'public') $staticFiles[$path].path
                $bytes = [IO.File]::ReadAllBytes($file)
                $response.StatusCode = 200
                $response.ContentType = $staticFiles[$path].type
                $response.Headers['X-Content-Type-Options'] = 'nosniff'
                $response.Headers['Cache-Control'] = 'no-store'
                $response.OutputStream.Write($bytes, 0, $bytes.Length)
            }
            else {
                Send-Json -Response $response -Value @{ error = 'Not found.' } -StatusCode 404
            }
        }
        catch {
            Write-Warning 'Request could not be processed.'
            if (-not $response.OutputStream.CanWrite) {
                continue
            }
            Send-Json -Response $response -Value @{ error = 'The server could not process this request.' } -StatusCode 500
        }
        finally {
            $response.Close()
        }
    }
}
finally {
    $listener.Stop()
    $listener.Close()
}
