function Import-StudyBotEnv {
    param([string]$Path = (Join-Path $PSScriptRoot '.env'))

    if (-not (Test-Path -LiteralPath $Path)) {
        return
    }

    foreach ($line in Get-Content -LiteralPath $Path) {
        if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=\s*(.*?)\s*$') {
            $name = $Matches[1]
            $value = $Matches[2]
            if ($value.Length -ge 2 -and
                (($value.StartsWith('"') -and $value.EndsWith('"')) -or
                 ($value.StartsWith("'") -and $value.EndsWith("'")))) {
                $value = $value.Substring(1, $value.Length - 2)
            }

            if ([string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($name))) {
                [Environment]::SetEnvironmentVariable($name, $value, 'Process')
            }
        }
    }
}

function Get-StudyBotConfig {
    $baseUrl = $env:AI_BASE_URL
    if ([string]::IsNullOrWhiteSpace($baseUrl)) {
        $baseUrl = 'https://api.openai.com/v1/chat/completions'
    }

    $uri = $null
    if (-not [Uri]::TryCreate($baseUrl, [UriKind]::Absolute, [ref]$uri) -or
        $uri.Scheme -notin @('http', 'https')) {
        throw 'AI_BASE_URL must be an absolute HTTP or HTTPS URL.'
    }

    $model = $env:AI_MODEL
    if ([string]::IsNullOrWhiteSpace($model)) {
        $model = 'gpt-4o-mini'
    }

    return [PSCustomObject]@{
        BaseUrl = $uri.AbsoluteUri
        Model = $model
        ApiKey = $env:AI_API_KEY
    }
}

function New-StudyBotPayload {
    param(
        [Parameter(Mandatory = $true)]$Request,
        [Parameter(Mandatory = $true)][string]$Model
    )

    $mode = [string]$Request.mode
    $modeInstructions = @{
        chat = 'Answer questions clearly and helpfully.'
        explain = 'Teach the requested concept from first principles, using a clear explanation, a concrete example, and a brief check for understanding.'
        quiz = 'Act as a tutor. Ask one question at a time about the requested topic, wait for the learner answer, then give kind, specific feedback and continue.'
        flashcards = 'Help the learner study with concise question-and-answer flashcards. Start by asking for the topic if it is missing; otherwise present one card at a time and let the learner try before revealing its answer.'
    }
    if (-not $modeInstructions.ContainsKey($mode)) {
        throw 'Choose chat, explain, quiz, or flashcards mode.'
    }

    $sourceMessages = @($Request.messages)
    if ($sourceMessages.Count -lt 1 -or $sourceMessages.Count -gt 30) {
        throw 'Send between 1 and 30 messages.'
    }

    $messages = @(
        @{
            role = 'system'
            content = "You are Starry Sky Study Bot, a friendly study companion. Adapt to the learner's level, explain unfamiliar terms, and encourage understanding rather than rote copying. $($modeInstructions[$mode])"
        }
    )

    foreach ($message in $sourceMessages) {
        $role = [string]$message.role
        $content = [string]$message.content
        if ($role -notin @('user', 'assistant') -or
            [string]::IsNullOrWhiteSpace($content) -or $content.Length -gt 6000) {
            throw 'Each message must have a user or assistant role and 1-6000 characters of text.'
        }
        $messages += @{ role = $role; content = $content }
    }

    return @{
        model = $Model
        messages = $messages
        temperature = 0.7
    }
}

Export-ModuleMember -Function Import-StudyBotEnv, Get-StudyBotConfig, New-StudyBotPayload
