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

# Policies : "Clé type valeur" (type : bool ou string)
POLICIES=(
  "BraveAIChatEnabled bool false"
  "BraveNewsDisabled bool true"
  "BravePlaylistEnabled bool false"
  "BraveRewardsDisabled bool true"
  "BraveSpeedreaderEnabled bool false"
  "BraveP3AEnabled bool false"
  "BraveStatsPingEnabled bool false"
  "MetricsReportingEnabled bool false"
  "BraveTalkDisabled bool true"
  "TorDisabled bool true"
  "BraveVPNDisabled bool true"
  "BraveWalletDisabled bool true"
  "BraveWaybackMachineEnabled bool false"
  "BraveWebDiscoveryEnabled bool false"
  "EmailAliasesEnabled bool false"
  "SyncDisabled bool false"
  "BraveDeAmpEnabled bool true"
  "BraveDebouncingEnabled bool true"
  "BraveReduceLanguageEnabled bool true"
  # Peut gêner les appels vidéo : retirer la ligne suivante si besoin.
  "WebRtcIPHandling string disable_non_proxied_udp"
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
# Pas de `defaults write` ici : dans ce dossier, il passe par le cache de
# cfprefsd et peut répondre "succès" sans modifier le fichier.
# On complète une copie, puis on remplace le fichier d'un coup.
# Les autres clés déjà présentes sont conservées.
echo "📝  Écriture des policies dans $PLIST"
mkdir -p "$MANAGED_DIR" || die "Impossible de créer $MANAGED_DIR"

tmp="$(mktemp "$MANAGED_DIR/.brave-policies.XXXXXX")" || die "Impossible de créer un fichier temporaire"
trap 'rm -f "$tmp"' EXIT

if [[ -f "$PLIST" ]]; then
  cat "$PLIST" >"$tmp" || die "Impossible de lire $PLIST"
else
  plutil -create xml1 "$tmp" || die "Impossible de créer le plist"
fi

for policy in "${POLICIES[@]}"; do
  read -r key type value <<<"$policy"
  plutil -replace "$key" "-$type" "$value" "$tmp" || die "Échec d'écriture : $key"
done

chown root:wheel "$tmp" || die "Échec de chown"
chmod 644 "$tmp" || die "Échec de chmod"
mv -f "$tmp" "$PLIST" || die "Impossible de remplacer $PLIST"

# ── Vérification ──────────────────────────────
for policy in "${POLICIES[@]}"; do
  read -r key _ value <<<"$policy"
  actual="$(plutil -extract "$key" raw -o - "$PLIST" 2>/dev/null)"
  [[ "$actual" == "$value" ]] || die "Valeur inattendue pour $key : '$actual'"
done
echo "✅  ${#POLICIES[@]} policies écrites et relues."

# Vide le cache des préférences, sinon Brave peut lire les anciennes valeurs.
# launchd relance cfprefsd aussitôt.
killall cfprefsd 2>/dev/null || true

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
