# Teste de ponta a ponta do fluxo do docs/DEMO_GUIDE.md com Docker Compose:
# cria um cupom no coupon-management-service e espera o coupon-validation-service
# aplicar esse mesmo cupom, o que so acontece depois que o evento passa pelo Kafka.
#
# Uso:
#   ./scripts/test-event-flow.ps1                                   # compose de desenvolvimento
#   ./scripts/test-event-flow.ps1 -ComposeFile docker-compose.prod.yml -Build
#   ./scripts/test-event-flow.ps1 -KeepRunning                      # nao derruba a stack no fim
#
# As requisicoes HTTP saem de um container curl ligado a rede interna da stack, entao o
# teste funciona tambem com o compose de producao, que nao publica portas.

param(
    [string]$ComposeFile = "docker-compose.yml",
    [string]$ProjectName = "cuponomia-e2e",
    [string]$EnvFile = ".env.example",
    [switch]$Build,
    [switch]$KeepRunning,
    [int]$StartupTimeoutSeconds = 300,
    [int]$EventTimeoutSeconds = 60
)

# "Continue": o docker escreve progresso no stderr, e o PowerShell 5.1 trataria isso como erro.
# As falhas sao detectadas por $LASTEXITCODE e por throw explicito.
$ErrorActionPreference = "Continue"

$root = Split-Path -Parent $PSScriptRoot
Push-Location $root

$curlImage = "curlimages/curl:8.17.0"
$composeArgs = @("compose", "-p", $ProjectName, "-f", $ComposeFile)
if (Test-Path $EnvFile) {
    $composeArgs += @("--env-file", $EnvFile)
}

function Invoke-Compose([string[]]$Arguments) {
    & docker @composeArgs @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "docker compose $($Arguments -join ' ') falhou com codigo $LASTEXITCODE"
    }
}

function Get-StackNetwork {
    $containerId = (& docker @composeArgs ps -q coupon-management-service | Select-Object -First 1)
    if ([string]::IsNullOrWhiteSpace($containerId)) {
        throw "container do coupon-management-service nao encontrado"
    }
    $networks = & docker inspect -f "{{range `$name, `$value := .NetworkSettings.Networks}}{{`$name}} {{end}}" $containerId
    return ($networks.Trim() -split " ")[0]
}

# Retorna @{ Status = <int>; Body = <string> }
function Invoke-StackHttp([string]$Network, [string]$Method, [string]$Url, [string]$Json) {
    $arguments = @("run", "--rm", "-i", "--network", $Network, $curlImage,
        "-s", "-m", "10", "-o", "/dev/stdout", "-w", "`n%{http_code}", "-X", $Method, $Url)
    if ($Json) {
        $arguments += @("-H", "Content-Type: application/json", "--data-binary", "@-")
        $output = $Json | & docker @arguments 2>$null
    }
    else {
        $output = & docker @arguments 2>$null
    }

    $lines = @($output)
    if ($lines.Count -eq 0) {
        return @{ Status = 0; Body = "" }
    }
    $status = 0
    [void][int]::TryParse(($lines[-1]).Trim(), [ref]$status)
    $body = ""
    if ($lines.Count -gt 1) {
        $body = ($lines[0..($lines.Count - 2)] -join "`n")
    }
    return @{ Status = $status; Body = $body }
}

function Wait-Until([string]$Description, [int]$TimeoutSeconds, [scriptblock]$Condition) {
    $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
    while ((Get-Date) -lt $deadline) {
        if (& $Condition) {
            Write-Host "OK: $Description"
            return
        }
        Start-Sleep -Seconds 3
    }
    throw "tempo esgotado ($TimeoutSeconds s) esperando: $Description"
}

$exitCode = 1
try {
    $upArgs = @("up", "-d")
    if ($Build) {
        $upArgs += "--build"
    }
    Invoke-Compose $upArgs

    $network = Get-StackNetwork
    Write-Host "Rede da stack: $network"
    & docker pull -q $curlImage | Out-Null

    $management = "http://coupon-management-service:8081"
    $validation = "http://coupon-validation-service:8082"

    Wait-Until "management respondendo" $StartupTimeoutSeconds {
        (Invoke-StackHttp $network "GET" "$management/api/v1/coupons" $null).Status -eq 200
    }
    Wait-Until "validation respondendo" $StartupTimeoutSeconds {
        (Invoke-StackHttp $network "GET" "$validation/swagger-ui.html" $null).Status -in @(200, 302)
    }

    # Cupons de demonstracao: criados pelo management na subida e propagados pelo Kafka.
    $seedCheckout = @{ couponCode = "MAX50"; clientId = "e2e-seed"; orderTotal = 16000.00 } | ConvertTo-Json -Compress
    $script:lastCheckout = $null
    Wait-Until "validation aplicar o cupom de demonstracao MAX50" $EventTimeoutSeconds {
        $script:lastCheckout = Invoke-StackHttp $network "POST" "$validation/api/v1/checkout/apply-coupon" $seedCheckout
        if ($script:lastCheckout.Status -ne 200) {
            return $false
        }
        $result = $script:lastCheckout.Body | ConvertFrom-Json
        return ($result.valid -eq $true -and [decimal]$result.discountApplied -eq 8000)
    }

    $inactiveCheckout = @{ couponCode = "INATIVO30"; clientId = "e2e-seed"; orderTotal = 100.00 } | ConvertTo-Json -Compress
    Wait-Until "validation recusar o cupom de demonstracao INATIVO30 (desativado)" $EventTimeoutSeconds {
        $script:lastCheckout = Invoke-StackHttp $network "POST" "$validation/api/v1/checkout/apply-coupon" $inactiveCheckout
        if ($script:lastCheckout.Status -ne 200) {
            return $false
        }
        return (($script:lastCheckout.Body | ConvertFrom-Json).valid -eq $false)
    }

    $code = "E2E" + (Get-Date -Format "MMddHHmmss")
    $coupon = @{
        code          = $code
        description   = "Cupom criado pelo teste de fluxo de eventos."
        discountType  = "PERCENTAGE"
        discountValue = 10
        rules         = @{
            minimumOrderValue  = 100.00
            expiresAt          = "2099-12-31T23:59:59"
            singleUsePerClient = $false
            maxUsages          = 1000
        }
    } | ConvertTo-Json -Compress -Depth 5

    $created = Invoke-StackHttp $network "POST" "$management/api/v1/coupons" $coupon
    if ($created.Status -ne 201 -and $created.Status -ne 200) {
        throw "criar cupom $code falhou: HTTP $($created.Status) $($created.Body)"
    }
    Write-Host "OK: cupom $code criado no management"

    $checkout = @{ couponCode = $code; clientId = "e2e-client"; orderTotal = 200.00 } | ConvertTo-Json -Compress
    $script:lastCheckout = $null
    Wait-Until "validation aplicar $code (evento recebido pelo Kafka)" $EventTimeoutSeconds {
        $script:lastCheckout = Invoke-StackHttp $network "POST" "$validation/api/v1/checkout/apply-coupon" $checkout
        if ($script:lastCheckout.Status -ne 200) {
            return $false
        }
        $result = $script:lastCheckout.Body | ConvertFrom-Json
        return ($result.valid -eq $true -and [decimal]$result.discountApplied -eq 20)
    }

    Write-Host "PASSOU: evento do cupom $code chegou ao validation pelo Kafka" -ForegroundColor Green
    $exitCode = 0
}
catch {
    Write-Host "FALHOU: $_" -ForegroundColor Red
    if ($script:lastCheckout) {
        Write-Host "Ultima resposta do checkout: HTTP $($script:lastCheckout.Status) $($script:lastCheckout.Body)"
    }
    & docker @composeArgs ps -a
    & docker @composeArgs logs --tail 40 kafka coupon-management-service coupon-validation-service
}
finally {
    if (-not $KeepRunning) {
        & docker @composeArgs down -v --remove-orphans | Out-Null
    }
    Pop-Location
}

exit $exitCode
