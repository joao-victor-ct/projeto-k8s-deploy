# Versão PowerShell do deploy.sh: cria o cluster Kind, instala o Ingress NGINX e aplica os manifests.
# Uso: powershell -ExecutionPolicy Bypass -File .\deploy.ps1
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$CLUSTER = 'projeto-k8s'

function Invoke-Step { param([scriptblock]$Cmd) & $Cmd; if ($LASTEXITCODE -ne 0) { throw "Falhou: $Cmd" } }

if (-not ((kind get clusters) -contains $CLUSTER)) {
    Invoke-Step { kind create cluster --config kind-config.yaml }
}

# Versão fixada: o projeto ingress-nginx foi arquivado e a branch main pode mudar/sumir
Write-Host '>> Instalando o NGINX Ingress Controller (v1.15.1)'
Invoke-Step { kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.15.1/deploy/static/provider/kind/deploy.yaml }
Invoke-Step { kubectl rollout status deployment/ingress-nginx-controller -n ingress-nginx --timeout=180s }

Write-Host '>> Aplicando os manifests da aplicação'
Invoke-Step { kubectl apply -f namespace.yaml }
Invoke-Step { kubectl apply -f database/ }
Invoke-Step { kubectl rollout status statefulset/postgres -n database --timeout=180s }
Invoke-Step { kubectl apply -f backend/ }
Invoke-Step { kubectl apply -f frontend/ }
Invoke-Step { kubectl apply -f ingress/ }
Invoke-Step { kubectl rollout status deployment/backend -n app --timeout=180s }
Invoke-Step { kubectl rollout status deployment/frontend -n app --timeout=180s }

Write-Host '>> Pronto! Acesse http://localhost'
