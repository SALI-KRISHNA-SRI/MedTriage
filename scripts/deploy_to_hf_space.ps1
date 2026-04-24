param(
    [Parameter(Mandatory = $true)]
    [string]$RepoId,

    [Parameter(Mandatory = $true)]
    [string]$HfToken,

    [Parameter(Mandatory = $true)]
    [string]$AnthropicApiKey,

    [ValidateSet("public", "private")]
    [string]$Visibility = "public",

    [string]$LangsmithApiKey,

    [string]$LangsmithProject = "medtriage",

    [int]$PollIntervalSeconds = 15,

    [int]$MaxWaitMinutes = 20
)

$ErrorActionPreference = "Stop"
$env:GIT_TERMINAL_PROMPT = "0"

function Invoke-HfJsonApi {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Method,

        [Parameter(Mandatory = $true)]
        [string]$Uri,

        [object]$Body
    )

    $headers = @{
        Authorization = "Bearer $HfToken"
    }

    if ($PSBoundParameters.ContainsKey("Body")) {
        return Invoke-RestMethod `
            -Method $Method `
            -Uri $Uri `
            -Headers $headers `
            -ContentType "application/json" `
            -Body ($Body | ConvertTo-Json -Depth 10)
    }

    return Invoke-RestMethod -Method $Method -Uri $Uri -Headers $headers
}

function Invoke-Git {
    param(
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments
    )

    & git @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "git $($Arguments -join ' ') failed."
    }
}

function Remove-IfExists {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    if (Test-Path -LiteralPath $Path) {
        Remove-Item -LiteralPath $Path -Recurse -Force
    }
}

$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$stageRoot = Join-Path $env:TEMP ("medtriage-hf-space-" + [guid]::NewGuid().ToString("N"))
$repoParts = $RepoId.Split("/", 2)

if ($repoParts.Count -ne 2) {
    throw "RepoId must be in the form 'owner/space-name'."
}

$repoOwner = $repoParts[0]
$repoName = $repoParts[1]
$whoami = Invoke-HfJsonApi -Method Get -Uri "https://huggingface.co/api/whoami-v2"
$authUser = $whoami.name
$organization = $null

if ($repoOwner -ne $authUser) {
    $organization = $repoOwner
}

$spaceSecrets = @(
    @{
        key = "ANTHROPIC_API_KEY"
        value = $AnthropicApiKey
        description = "Anthropic API key used by MedTriage"
    }
)

if ($LangsmithApiKey) {
    $spaceSecrets += @{
        key = "LANGSMITH_API_KEY"
        value = $LangsmithApiKey
        description = "Optional LangSmith tracing key"
    }
}

$spaceVariables = @(
    @{
        key = "LANGSMITH_PROJECT"
        value = $LangsmithProject
        description = "Optional LangSmith project name"
    }
)

$createPayload = @{
    name = $repoName
    type = "space"
    sdk = "docker"
    visibility = $Visibility
    secrets = $spaceSecrets
    variables = $spaceVariables
}

if ($organization) {
    $createPayload.organization = $organization
}

try {
    Invoke-HfJsonApi -Method Post -Uri "https://huggingface.co/api/repos/create" -Body $createPayload | Out-Null
    Write-Host "Created Space $RepoId"
}
catch {
    if ($_.Exception.Message -match "409" -or $_.Exception.Message -match "already exists") {
        Write-Host "Space $RepoId already exists; continuing with deployment."
    }
    else {
        throw
    }
}

foreach ($secret in $spaceSecrets) {
    Invoke-HfJsonApi `
        -Method Post `
        -Uri "https://huggingface.co/api/spaces/$RepoId/secrets" `
        -Body $secret | Out-Null
}

foreach ($variable in $spaceVariables) {
    Invoke-HfJsonApi `
        -Method Post `
        -Uri "https://huggingface.co/api/spaces/$RepoId/variables" `
        -Body $variable | Out-Null
}

try {
    New-Item -ItemType Directory -Path $stageRoot | Out-Null

    Get-ChildItem -LiteralPath $projectRoot -Force | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $stageRoot $_.Name) -Recurse -Force
    }

    $explicitRemovals = @(
        ".env",
        ".claude",
        ".git",
        ".pytest_cache",
        ".venv",
        "venv",
        "htmlcov",
        "logs",
        "tests",
        "data\chroma",
        ".streamlit\secrets.toml"
    )

    foreach ($relativePath in $explicitRemovals) {
        Remove-IfExists -Path (Join-Path $stageRoot $relativePath)
    }

    Get-ChildItem -LiteralPath $stageRoot -Recurse -Force -Directory |
        Where-Object { $_.Name -eq "__pycache__" } |
        Sort-Object FullName -Descending |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force }

    Get-ChildItem -LiteralPath $stageRoot -Recurse -Force -File |
        Where-Object { $_.Extension -in @(".pyc", ".pyo") } |
        ForEach-Object { Remove-Item -LiteralPath $_.FullName -Force }

    Invoke-Git -Arguments @("-C", $stageRoot, "init", "--initial-branch=main")
    Invoke-Git -Arguments @("-C", $stageRoot, "config", "user.name", "OpenAI Codex")
    Invoke-Git -Arguments @("-C", $stageRoot, "config", "user.email", "codex@openai.local")
    Invoke-Git -Arguments @("-C", $stageRoot, "add", ".")
    Invoke-Git -Arguments @("-C", $stageRoot, "commit", "-m", "Deploy MedTriage to Hugging Face Space")

    $remoteUrl = "https://huggingface.co/spaces/$RepoId"
    $basicAuthValue = [Convert]::ToBase64String(
        [Text.Encoding]::ASCII.GetBytes("$authUser`:$HfToken")
    )
    Invoke-Git -Arguments @("-C", $stageRoot, "remote", "add", "origin", $remoteUrl)
    Invoke-Git -Arguments @(
        "-C", $stageRoot,
        "-c", "http.extraHeader=Authorization: Basic $basicAuthValue",
        "push", "--force", "origin", "main"
    )

    Write-Host "Pushed code to https://huggingface.co/spaces/$RepoId"

    $runtimeUri = "https://huggingface.co/api/spaces/$RepoId/runtime"
    $deadline = (Get-Date).AddMinutes($MaxWaitMinutes)

    do {
        Start-Sleep -Seconds $PollIntervalSeconds

        try {
            $runtime = Invoke-HfJsonApi -Method Get -Uri $runtimeUri
            $stage = $runtime.stage
            $hardware = $runtime.hardware
            Write-Host ("Space stage: {0} | hardware: {1}" -f $stage, $hardware)

            if ($stage -eq "RUNNING" -or $stage -eq "PAUSED" -or $stage -like "*ERROR*") {
                break
            }
        }
        catch {
            Write-Host "Waiting for the Space runtime to become available..."
        }
    } while ((Get-Date) -lt $deadline)

    Write-Host "Space page: https://huggingface.co/spaces/$RepoId"
}
finally {
    Remove-IfExists -Path $stageRoot
}
