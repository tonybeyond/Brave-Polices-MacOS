#!/bin/bash

# ─────────────────────────────────────────────
# Brave Policy Enforcer
# Usage : sudo ./brave-policies-apply.sh [--no-restart]
#
# Lancé par le LaunchDaemon (root, sans sudo), le script écrit
# les policies et ne touche pas à Brave.
# ─────────────────────────────────────────────

set -uo pipefail
PATH="/usr/bin:/bin:/usr/sbin:/sbin"

MANAGED_DIR="/Library/Managed Preferences"
PLIST="$MANAGED_DIR/com.brave.Browser.plist"
BRAVE_APP="Brave Browser"
QUIT_TIMEOUT=30

# Policies booléennes : "Clé valeur"
POLICIES=(
  "BraveAIChatEnabled false"
  "BraveNewsDisabled true"
  "BravePlaylistEnabled false"
  "BraveRewardsDisabled true"
  "BraveSpeedreaderEnabled false"
  "BraveP3AEnabled false"
  "BraveStatsPingEnabled false"
  "MetricsReportingEnabled false"
  "BraveTalkDisabled true"
  "TorDisabled true"
  "BraveVPNDisabled true"
  "BraveWalletDisabled true"
  "BraveWaybackMachineEnabled false"
  "BraveWebDiscoveryEnabled false"
  "EmailAliasesEnabled false"
  "SyncDisabled false"
)

die() {
  echo "❌  $*" >&2
  exit 1
}

# ── Arguments ─────────────────────────────────
restart=1
case "${1:-}" in
  "") ;;
  --no-restart) restart=0 ;;
  *) die "Option inconnue : $1 (usage : sudo $0 [--no-restart])" ;;
esac

# ── Root check ────────────────────────────────
[[ $EUID -eq 0 ]] || die "Ce script doit être lancé avec sudo."

# ── Application des policies ──────────────────
# `defaults write` fusionne : les autres clés du fichier sont conservées.
echo "📝  Écriture des policies dans $PLIST"
mkdir -p "$MANAGED_DIR" || die "Impossible de créer $MANAGED_DIR"

for policy in "${POLICIES[@]}"; do
  read -r key value <<<"$policy"
  defaults write "$PLIST" "$key" -bool "$value" || die "Échec d'écriture : $key"
done

chown root:wheel "$PLIST" || die "Échec de chown"
chmod 644 "$PLIST" || die "Échec de chmod"

# ── Vérification ──────────────────────────────
for policy in "${POLICIES[@]}"; do
  read -r key value <<<"$policy"
  expected=0
  [[ "$value" == "true" ]] && expected=1
  actual="$(defaults read "$PLIST" "$key" 2>/dev/null)"
  [[ "$actual" == "$expected" ]] || die "Valeur inattendue pour $key : '$actual'"
done
echo "✅  ${#POLICIES[@]} policies écrites et relues."

# ── Redémarrage de Brave ──────────────────────
# Uniquement pour l'utilisateur qui a lancé sudo, jamais au boot.
user="${SUDO_USER:-}"
if [[ $restart -eq 0 || -z "$user" || "$user" == "root" ]]; then
  echo "ℹ️   Brave n'est pas redémarré. Les policies s'appliquent à son prochain lancement."
  exit 0
fi

uid="$(id -u "$user")" || die "Utilisateur introuvable : $user"

brave_running() {
  pgrep -u "$uid" -x "$BRAVE_APP" >/dev/null 2>&1
}

as_user() {
  launchctl asuser "$uid" sudo -u "$user" "$@"
}

if ! brave_running; then
  echo "ℹ️   Brave est fermé. Les policies s'appliquent à son prochain lancement."
  exit 0
fi

echo "🔄  Fermeture de Brave..."
as_user osascript \
  -e "with timeout of $QUIT_TIMEOUT seconds" \
  -e "tell application \"$BRAVE_APP\" to quit" \
  -e "end timeout" >/dev/null 2>&1

waited=0
while brave_running && [[ $waited -lt $QUIT_TIMEOUT ]]; do
  sleep 1
  waited=$((waited + 1))
done

# Pas de pkill : il ferait perdre formulaires et téléchargements en cours.
if brave_running; then
  echo "⚠️   Brave est toujours ouvert. Quittez-le (Cmd+Q) puis relancez-le pour appliquer les policies." >&2
  exit 0
fi

as_user open -a "$BRAVE_APP" || die "Policies écrites, mais Brave n'a pas pu être relancé."
echo "✅  Terminé. Vérifier brave://policy pour confirmer."
