# Orca Island

Application macOS native, locale et sans compte, pour suivre les agents Codex d'Orca.
Version 0.1 : socle MVP, barre de menus, inventaire réel, notifications et navigation terminal.

## Compiler et lancer

Prérequis : macOS 15+, Swift 6 et Command Line Tools, Orca 1.4.300 testé.
```sh
swift run OrcaCoreTests
./scripts/build.sh
open "dist/Orca Island.app"
```
L'application est signée ad hoc pour usage local. Aucun changement n'est apporté à Orca ou à Codex. L'icône se trouve dans la barre de menus (pas dans le Dock). Dans les réglages, autoriser les notifications si souhaité ; le mode démonstration est clairement identifié et ne contacte pas Orca.

La navigation passe par le CLI officiel : elle n'est confirmée que si Orca accuse réception du retour vers la pane et si macOS permet d'activer Orca. Les Chat natifs et les panes endormies ne sont pas encore navigables ; l'application indique l'échec sans acquitter l'alerte.

## Installer sur ce Mac
```sh
scripts/install.sh            # production : branche main
scripts/install.sh ma-branche # tester une branche (locale ou origin)
```
Le script compile dans un worktree jetable, copie l'app dans `~/Applications` et la relance. Relancer sans argument revient à la production.

## Documentation
- [Architecture](ARCHITECTURE.md)
- [Faisabilité et preuves](docs/ORCA-INTEGRATION.md)
- [Roadmap](ROADMAP.md)

## Confidentialité
Aucun service distant, pas d'accès aux fichiers de conversation, pas de télémétrie. Le CLI Orca renvoie des métadonnées et des extraits de conversations ; seuls les champs nécessaires à l'affichage sont décodés. Les identifiants d'événements sont stockés localement pour dédupliquer les notifications.

## État de la version
La plateforme terminal est validée au niveau CLI (inventaire et navigation aller-retour entre workspaces).
Le panneau utilise la géométrie native de l’écran et des indicateurs compacts ; clic pour déployer/replier. Le menu et les réglages permettent de choisir le MacBook avec encoche ou l’écran principal macOS. Sur un écran sans encoche, l’Island se place au centre du bord supérieur de l’écran.
La mise à jour s'effectue toutes les 5 secondes si connecté (15 secondes en cas d'échec), sans polling concurrent. La future passerelle événementielle Orca remplacera ce compromis après validation et consentement.
Les fonctionnalités avancées (Chat natif, réponses, approbations directes, hover/pin, sons personnalisés, démarrage automatique, optimisation longue durée) restent sur la roadmap. Ne pas considérer cette version comme une intégration exhaustive.
