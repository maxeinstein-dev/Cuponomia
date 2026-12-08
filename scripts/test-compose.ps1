# Verifica as regras dos arquivos Docker Compose sem subir containers.
# Uso: ./scripts/test-compose.ps1
# Sai com codigo 1 e lista as falhas quando alguma regra e violada.

# "Continue": o docker escreve progresso no stderr, e o PowerShell 5.1 trataria isso como erro.
# As falhas sao detectadas por $LASTEXITCODE e por throw explicito.
$ErrorActionPreference = "Continue"

$root = Split-Path -Parent $PSScriptRoot
$devFile = Join-Path $root "docker-compose.yml"
$prodFile = Join-Path $root "docker-compose.prod.yml"
$envExample = Join-Path $root ".env.example"
$expectedJavaOpts = "-Xmx256m -XX:MaxMetaspaceSize=128m"
$expectedKafkaHeap = "-Xms256m -Xmx256m"
$appServices = @("coupon-management-service", "coupon-validation-service")

$failures = New-Object System.Collections.Generic.List[string]

function Add-Failure([string]$Message) {
    $failures.Add($Message)
}

function Get-ComposeConfig([string]$File) {
    $arguments = @("compose")
    if (Test-Path $envExample) {
        $arguments += @("--env-file", $envExample)
    }
    $arguments += @("-f", $File, "config", "--format", "json")

    $output = & docker @arguments 2>&1
    if ($LASTEXITCODE -ne 0) {
        Add-Failure "docker compose config falhou para $(Split-Path -Leaf $File): $output"
        return $null
    }

    return ($output -join "`n") | ConvertFrom-Json
}

function Get-EnvValue($Service, [string]$Name) {
    if ($null -eq $Service.environment) {
        return $null
    }
    $property = $Service.environment.PSObject.Properties[$Name]
    if ($null -eq $property) {
        return $null
    }
    return [string]$property.Value
}

function Test-NoVersionedPasswords([string]$File) {
    $name = Split-Path -Leaf $File
    $lineNumber = 0
    foreach ($line in Get-Content $File) {
        $lineNumber++
        if ($line -match "(?i)password\s*[:=]\s*(.+)$") {
            $value = $Matches[1].Trim()
            if ($value -notmatch '^"?\$\{') {
                Add-Failure "${name}:$lineNumber versiona senha literal: $($line.Trim())"
            }
        }
    }
}

function Test-Kafka($Config, [string]$Name) {
    $kafka = $Config.services.kafka
    if ($null -eq $kafka) {
        Add-Failure "${Name}: servico kafka ausente"
        return
    }

    if ($kafka.image -notmatch '^apache/kafka:\d+\.\d+\.\d+$') {
        Add-Failure "${Name}: kafka deve usar apache/kafka com tag fixa, encontrado '$($kafka.image)'"
    }

    $heap = Get-EnvValue $kafka "KAFKA_HEAP_OPTS"
    if ($heap -ne $expectedKafkaHeap) {
        Add-Failure "${Name}: KAFKA_HEAP_OPTS deve ser '$expectedKafkaHeap', encontrado '$heap'"
    }

    foreach ($variable in @("KAFKA_PROCESS_ROLES", "KAFKA_LOG_RETENTION_HOURS", "KAFKA_LOG_RETENTION_BYTES")) {
        if ([string]::IsNullOrWhiteSpace((Get-EnvValue $kafka $variable))) {
            Add-Failure "${Name}: kafka sem $variable"
        }
    }

    $legacy = @($kafka.environment.PSObject.Properties | Where-Object { $_.Name -like "KAFKA_CFG_*" -or $_.Name -eq "ALLOW_PLAINTEXT_LISTENER" })
    if ($legacy.Count -gt 0) {
        Add-Failure "${Name}: variaveis da imagem Bitnami ainda presentes: $(($legacy | ForEach-Object { $_.Name }) -join ', ')"
    }
}

# --- Desenvolvimento ---
Test-NoVersionedPasswords $devFile
$dev = Get-ComposeConfig $devFile
if ($null -ne $dev) {
    Test-Kafka $dev "docker-compose.yml"
}

# --- Producao ---
if (-not (Test-Path $envExample)) {
    Add-Failure ".env.example ausente"
}

if (-not (Test-Path $prodFile)) {
    Add-Failure "docker-compose.prod.yml ausente"
}
else {
    Test-NoVersionedPasswords $prodFile
    $prod = Get-ComposeConfig $prodFile
    if ($null -ne $prod) {
        Test-Kafka $prod "docker-compose.prod.yml"

        foreach ($service in $prod.services.PSObject.Properties) {
            if ($null -ne $service.Value.ports -and @($service.Value.ports).Count -gt 0) {
                Add-Failure "docker-compose.prod.yml: servico '$($service.Name)' publica portas"
            }
        }

        foreach ($serviceName in $appServices) {
            $service = $prod.services.$serviceName
            if ($null -eq $service) {
                Add-Failure "docker-compose.prod.yml: servico $serviceName ausente"
                continue
            }

            $javaOpts = Get-EnvValue $service "JAVA_OPTS"
            if ($javaOpts -ne $expectedJavaOpts) {
                Add-Failure "docker-compose.prod.yml: $serviceName JAVA_OPTS deve ser '$expectedJavaOpts', encontrado '$javaOpts'"
            }

            if ($service.image -notmatch "^ghcr\.io/maxeinstein-dev/cuponomia-$serviceName`:") {
                Add-Failure "docker-compose.prod.yml: $serviceName deve usar a imagem do GHCR, encontrado '$($service.image)'"
            }
        }
    }
}

if ($failures.Count -gt 0) {
    Write-Host "FALHOU: $($failures.Count) regra(s) violada(s)" -ForegroundColor Red
    $failures | ForEach-Object { Write-Host " - $_" -ForegroundColor Red }
    exit 1
}

Write-Host "OK: regras dos arquivos compose atendidas" -ForegroundColor Green
exit 0
