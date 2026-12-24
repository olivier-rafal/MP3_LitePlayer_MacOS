# Lecteur MP3 (macOS, SwiftUI, sans Xcode)

## Commandes
`./build.sh test` (logique, lecteur, playlists) · `./build.sh` (app) · `./build.sh install` (dans /Applications)

## Code
`Sources/LecteurMP3/` : Logic (scan, ordre, modèle) · Player (audio, touches média) ·
PlaylistStore (JSON dans ~/Library/Application Support/LecteurMP3) · Views ·
App (menu, barre d'espace, ouverture depuis le Finder)

## Périmètre v1
Ouverture et glisser-déposer de MP3/dossiers, ordre ou aléatoire, playlists internes, touches média.

## Ajouts
Dépôt dans la playlist affichée, ouverture depuis le Finder, espace = lecture/pause, ⌘O.

## Idées pour plus tard (non demandées)
Pochettes et tags, recherche, reprise à la réouverture.

## Pour économiser les tokens
Nouvelle session par évolution, en commençant par lire ce fichier. Pas de sous-agents ni de
captures d'écran : l'interface est testée à la main.
