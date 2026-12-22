# MixAMonster

[Interface V8 — 15 captures dans Studio](docs/UI-V8/index.html)

[Éclosions et fusions V7 avec ralenti](docs/Art-V7/index.html) · [Vidéo des cinq mutations avec son](docs/Art-V7/revelations.mp4)

[Galerie V6 — les créatures et les œufs](docs/Art-V6/index.html) · [Animations](docs/Art-V6/animations.mp4) · [Fichiers GLB et intégration dans Studio](assets/Meshy/README.md)

[Galerie V5 — premières mutations](docs/Art-V5/index.html)

[Galerie V4 — les jardins et la première famille](docs/Art-V4/index.html)

[Galerie V3 — comparaison avec la V2 et la maquette, puis vues sur trois formats](docs/UI-V3/index.html)

Prototype jouable Roblox d'éclosion, de fusion et de mutations cumulables sans combat, avec économie exacte `BigInt` base `10^7` au-delà de `Dc` (`10^33`) jusqu'à `Vg` (`10^63`) et `1e66+`.

## Lancer dans Roblox Studio

- Ouvrir [build/MixAMonster.rbxlx](build/MixAMonster.rbxlx) (reconstruit depuis `src/`) puis lancer **Play (`F5`)**.
- Alternative Rojo : `rojo serve default.project.json`.

## Parcours V8

1. Choisis l’un des deux œufs gratuits dans la barre du bas avec les touches 1 à 5 ou au toucher. Pose-le sur un socle marqué **+**. Le premier donne Brindille immédiatement, le second donne Braison au bout de huit secondes. Pour les œufs achetés aussi, le décompte démarre à la pose.
2. Appuie sur **Éclore**. Le monstre occupe le même socle. Le sac affiche son rendement, le prochain gain et le prix du niveau. Le plafond est de 50.
3. Dans **Sac**, sélectionne un parent et appuie sur **Prendre**. Fais de même avec l’autre parent. Les compagnons suivent le joueur sur son écran. Leurs socles restent réservés et leur production continue jusqu’à la confirmation. **Reposer** annule le transport.
4. Rejoins le labo puis touche **Fusionner** ou appuie sur **E**. La première fusion de Brindille et Braison donne Pinflamme. Chaque hybride démarre au niveau 1.

Chaque niveau ajoute 10 % du rendement initial individuel, arrondi à la pièce supérieure avant les bonus du terrain. Le coût en pièces vaut 30 fois cette augmentation multipliée par le niveau actuel. Les résultats historiques de la simulation économique ne tiennent pas compte de ces achats.

Les anciennes sauvegardes conservent les temps d’éclosion. Un œuf sans socle libre retourne dans la barre avec son temps restant. Le bonus de deuxième zone s’applique au socle 2.

Pour essayer l’arc, place deux conducteurs sur les socles 1 et 2, puis un œuf sur le socle 3 ou 4. Lance un micro-orage. L’œuf doit se trouver à 16 studs au plus du milieu des deux conducteurs. Sans amélioration, la probabilité électrique passe de 5 % par temps calme à 15 % sous l’orage et 50 % pour un œuf chargé.

## Structure (`src/` fait autorité)

- `src/ReplicatedStorage/Shared/` : `BigInt`, `GameConfig`, `Genetics`, `Guidance`, `NetProtocol`, `CreatureVisuals`
- `src/ServerScriptService/Server/` : `Main`, `SaveService`, `EconomyService`, `PlotService`, `HatchFusionService`, `WorldBuilder`
- `src/StarterPlayer/StarterPlayerScripts/Client/` : `Main`, `UIThemeV3`, `PortraitReveal`, `EggShell`, `RevealFX`, `RevealSprites`, `RevealAudio`, `HUDController`, `LabUI`, `InventoryDexUI`, `ShopPlotUI`, `WorldFXController`, `Garden`, `Companions` `PetMotion`, `ModelDetails`, `HudIcons` et les quinze modules de données Meshy
- `docs/` : [ContentTables.json](docs/ContentTables.json), [EconomyTables.json](docs/EconomyTables.json), [AssetManifest.csv](docs/AssetManifest.csv), [NanoBanana3.md](docs/NanoBanana3.md), [ArtPipeline.md](docs/ArtPipeline.md)
- `sim/` : simulation économique réconciliée (`economy_sim.py`, `sim_results.json`) et suite statique (`verify_game_logic.py`)
- `tests/` : recette serveur isolée (`StudioAcceptanceTests.server.luau`, jamais incluse dans `src/` ni dans `build/MixAMonster.rbxlx`)
- `tools/build_rbxlx.py` : génération déterministe de `build/MixAMonster.rbxlx`

## Commandes

```bash
python3 sim/economy_sim.py              # Simulation F2P réconciliée (1er œuf 0 s, 2e 8 s, 15/15 -> 1e66)
python3 sim/verify_game_logic.py        # 28 vérifications (BigInt, JSON<->Luau, génétique, save, empreintes)
python3 tools/build_rbxlx.py            # Reconstruit build/MixAMonster.rbxlx (sans scripts de test)
```

## Vérifications V6

Les 12 créatures ont une animation de repos sur leur socle. Le client anime le squelette en fonction de la distance, du regard et des réactions. L’option **Mouvement réduit** remet les créatures au repos. Dans Studio, les 48 maillages chargés ont gardé leur position durant le test, dont les 12 créatures proches animées. L’essai utilise le simulateur iPhone 7 sur Mac.

Les multiplicateurs de revenus sont Doré ×2,5, Givré ×3, Électrique ×5, Galaxie ×8 et Néant ×20. Les probabilités de base et l’héritage restent identiques. Les quinze simulations économiques atteignent 1e66.

Les scripts de recette dans `tests/` vérifient le serveur, les apparences des créatures, les trois œufs et les poses. La vidéo de la galerie utilise la boucle du jeu échantillonnée dans Studio à 24 images par seconde, avec deux socles rapprochés pour la prise de vue.

## Vérifications V5

Le test client `tests/CompanionVisuals.client.luau` contrôle les 72 textures, la priorité des mutations cumulées, l’empreinte au sol et la sélection. Les 9 parcours serveur de Studio et les 28 vérifications locales passent. Sur Mac, dans le simulateur iPhone 7, les 48 maillages de quatre parcelles chargées se sont affichés, y compris les cinq mutations simultanées sur une parcelle. Sur 90 images, l’intervalle médian était de 16,6 ms et le 95e centile de 17,5 ms. Une mesure sur appareil physique reste nécessaire.

## Vérifications V4

La place locale reconstruite a été rouverte dans Studio via MCP. Les 9 parcours serveur et les 28 vérifications locales passent. Le parcours en simulation iPhone 7 couvre les deux premières éclosions, la fusion et le carnet. Le jeu reste non publié.

Sur Mac dans Studio, une scène de test de 48 créatures sans mutation réparties sur 4 terrains a affiché les 48 maillages. Sur 90 images après chargement, l’intervalle médian était de 16,6 ms et le 95e centile de 17,6 ms. Ces mesures concernent le client Studio sur cet ordinateur.

## Vérifications V3

- Dans Roblox Studio via MCP, les huit écrans ont été parcourus en Play avec des clics simulés. Zones utiles relevées sur ordinateur (1120 × 679), iPhone 7 (666 × 374) et iPhone 17 Pro (750 × 381), en paysage. Les dimensions des JPEG dépendent du facteur d’affichage de Studio.
- Le parcours direct demande un appui pour la première éclosion, cinq jusqu’à la confirmation du premier hybride et sept jusqu’à l’achat suivant si les fonds suffisent. Le test a aussi couvert l’annulation de fusion, les chances, le verrouillage, les réglages, le solde exact et la navigation de la boutique. L’écran de l’arc montre une prévision, les conditions de charge sont vérifiées par la recette serveur.
- Les 9 scénarios de `tests/StudioAcceptanceTests.server.luau` ont réussi dans le serveur local de Play. Le premier couvre également la proposition d’un œuf gratuit quand le terrain est vide et le solde nul. Les autres incluent l’annulation technique, le double appui, le terrain plein, les mutations, les droits sur les terrains, la migration et l’arithmétique jusqu’à 1e66. Le test de charge serveur a mesuré 0,54 ms par tick sur les profils de test. La checklist visuelle est distincte.
- Mesure client indicative en Studio, profil iPhone 17 Pro, 90 images par cas. Avec 1 créature puis 48 modèles sur 4 terrains de test, la médiane des intervalles entre images était respectivement de 16,68 et 16,67 ms, le 90e centile de 17,27 et 17,68 ms. Mesure sur le poste de développement. Sur ordinateur, après dix ouvertures et fermetures du sac, le HUD retrouvait son nombre initial de descendants, sans ViewportFrame résiduel.
- Les 28 contrôles de `sim/verify_game_logic.py` ont réussi. Les 15 simulations de `sim/economy_sim.py` ont atteint 1e66. Le bot connaît les recettes, ces résultats ne mesurent pas la découverte par les joueurs.

- **Reste à confirmer manuellement** :
  - Session multijoueur réelle à 2 clients simultanés (*Test → Local Server → 2 Players*).
  - Test tactile sur téléphone physique (et test utilisateur réel sans guidage pour mesurer découverte spontanée et rétention).
  - Persistance DataStore cloud sur place staging (APIs non activées sur la place locale).
  - Vérifier les autorisations des API de maillages et d’images sur la place de test avant publication.
