#!/usr/bin/env bash
# Cria o cluster Kind, instala o Ingress NGINX e aplica todos os manifests.
set -euo pipefail

CLUSTER=projeto-k8s

if ! kind get clusters | grep -qx "$CLUSTER"; then
  kind create cluster --config kind-config.yaml
fi

# Versão fixada: o projeto ingress-nginx foi arquivado e a branch main pode mudar/sumir
echo ">> Instalando o NGINX Ingress Controller (v1.15.1)"
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.15.1/deploy/static/provider/kind/deploy.yaml
# rollout status (e não "kubectl wait pod"): não falha se o pod ainda não foi criado
kubectl rollout status deployment/ingress-nginx-controller -n ingress-nginx --timeout=180s

echo ">> Aplicando os manifests da aplicação"
kubectl apply -f namespace.yaml
kubectl apply -f database/
kubectl rollout status statefulset/postgres -n database --timeout=180s
kubectl apply -f backend/
kubectl apply -f frontend/
kubectl apply -f ingress/
kubectl rollout status deployment/backend -n app --timeout=180s
kubectl rollout status deployment/frontend -n app --timeout=180s

echo ">> Pronto! Acesse http://localhost"
