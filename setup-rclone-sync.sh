#!/usr/bin/env bash
# Script pour configurer la synchronisation rclone Google Drive pour Komga
# Usage: ./setup-rclone-sync.sh

set -e

GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

NAMESPACE="komga"
RCLONE_CONFIG_FILE="$HOME/.config/rclone/rclone.conf"

echo -e "${BLUE}╔════════════════════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║    Configuration de la synchronisation rclone Google Drive     ║${NC}"
echo -e "${BLUE}║                  Namespace: $NAMESPACE                              ║${NC}"
echo -e "${BLUE}╚════════════════════════════════════════════════════════════════╝${NC}"
echo

# Vérifier si le namespace existe
if ! kubectl get namespace "$NAMESPACE" &> /dev/null; then
    echo -e "${YELLOW}⚠️  Namespace '$NAMESPACE' n'existe pas${NC}"
    echo -e "${BLUE}Création du namespace...${NC}"
    kubectl create namespace "$NAMESPACE"
fi

# 1. Vérifier si rclone.conf existe localement
if [ -f "$RCLONE_CONFIG_FILE" ]; then
    echo -e "${GREEN}✓${NC} Fichier rclone.conf trouvé : ${BLUE}$RCLONE_CONFIG_FILE${NC}"
    
    # Vérifier que la configuration Google Drive existe
    if ! grep -q "\[Gdrive\]" "$RCLONE_CONFIG_FILE"; then
        echo -e "${RED}✗ Configuration Gdrive non trouvée dans rclone.conf${NC}"
        exit 1
    fi

    echo -e "${GREEN}✓${NC} Configuration Google Drive (Gdrive) trouvée"
    echo -e "\n${BLUE}📦 Création du secret rclone-config depuis $RCLONE_CONFIG_FILE...${NC}"

    kubectl create secret generic rclone-config \
      --from-file=rclone.conf="$RCLONE_CONFIG_FILE" \
      -n "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -

    echo -e "${GREEN}✓${NC} Secret rclone-config créé/mis à jour dans le namespace '$NAMESPACE'"

# 2. Sinon, copier le secret rclone-config depuis le namespace calibre
elif kubectl get secret rclone-config -n calibre &> /dev/null; then
    echo -e "${YELLOW}⚠️  Fichier local rclone.conf absent, réutilisation du secret existant du namespace 'calibre'...${NC}"
    kubectl get secret rclone-config -n calibre -o json | \
      jq '.metadata.namespace = "'"$NAMESPACE"'" | del(.metadata.resourceVersion, .metadata.uid, .metadata.creationTimestamp)' | \
      kubectl apply -f -
    echo -e "${GREEN}✓${NC} Secret rclone-config cloné depuis le namespace 'calibre' vers '$NAMESPACE'"
else
    echo -e "${RED}✗ Impossible de trouver rclone.conf ou le secret 'calibre/rclone-config'${NC}"
    exit 1
fi

echo -e "\n${GREEN}╔════════════════════════════════════════════════════════════════╗${NC}"
echo -e "${GREEN}║              ✨ CONFIGURATION TERMINÉE ✨                       ║${NC}"
echo -e "${GREEN}╚════════════════════════════════════════════════════════════════╝${NC}"
