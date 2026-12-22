# MixAMonster

Prototype jouable Roblox d'éclosion, de fusion et de mutations cumulables sans combat, avec économie exacte `BigInt` base `10^7` au-delà de `Dc` (`10^33`) jusqu'à `Vg` (`10^63`) et `1e66+`.

## Lancer dans Roblox Studio

- Ouvrir la place Studio `Mix A Monster` (ou [build/MixAMonster.rbxlx](build/MixAMonster.rbxlx)), puis lancer **Play (`F5`)**.
- Alternative Rojo : `rojo serve default.project.json`.
- **Boucle rapide** : éclore `Brindille` (< 30 s) → éclore `Braison` (8 s) → fusionner au Labo pour obtenir `Pinflamme` (100 % garanti) → rapprocher 2 conducteurs (`Voltine ⚡` / `Ferroc ⚡`) sur les emplacements `#1` et `#2` et activer un **Micro-Orage** via la Balise Météo pour observer l'**Arc Conducteur** (`5 % → 50 %` Électrique).

## Structure

- `src/ReplicatedStorage/Shared/` : `BigInt`, `GameConfig`, `Genetics`, `NetProtocol`, `CreatureVisuals`
- `src/ServerScriptService/Server/` : `Main`, `SaveService`, `EconomyService`, `PlotService`, `HatchFusionService`, `WorldBuilder`
- `src/StarterPlayer/StarterPlayerScripts/Client/` : `Main`, `HUDController`, `LabUI`, `InventoryDexUI`, `ShopPlotUI`, `WorldFXController`
- `docs/` :
  - [ContentTables.json](docs/ContentTables.json) & [EconomyTables.json](docs/EconomyTables.json) — tables de données de référence (utilisées par la sim et la QA)
  - [AssetManifest.csv](docs/AssetManifest.csv), [NanoBanana3.md](docs/NanoBanana3.md) & [ArtPipeline.md](docs/ArtPipeline.md) — production des assets 3D
- `sim/` : simulation reproductible (`economy_sim.py`, `sim_results.json`) et suite de vérification (`verify_game_logic.py`)
- `tests/` : recette déterministe Studio (`StudioAcceptanceTests.server.luau`, jamais incluse dans `src/` ni dans `build/MixAMonster.rbxlx`)
- `tools/build_rbxlx.py` : génération de `build/MixAMonster.rbxlx`

## Commandes

```bash
python3 sim/economy_sim.py              # Simulation F2P (3 profils x 5 graines -> Vg & 1e66)
python3 sim/verify_game_logic.py        # 28 vérifications (BigInt, JSON<->Luau, génétique, save)
python3 tools/build_rbxlx.py            # Reconstruit build/MixAMonster.rbxlx (sans tests)
```

## État de validation

- **Studio MCP (`Mix A Monster`)** : **9/9 parcours PASS**, `0.60–0.96 ms/tick` (4 terrains / 48 créatures), particules `14/s` (`0/s` en `reducedMotion`), captures Desktop + iPhone 7 Portrait/Paysage vérifiées.
- **Automatisé local** : **28/28 PASS** (`verify_game_logic.py`) et **15/15 runs → `1e66`** (`economy_sim.py`).
- **Reste à confirmer manuellement** : Local Server 2 joueurs simultanés, persistance DataStore cloud (place staging avec APIs activées), et contrôle visuel après import des modèles 3D définitifs.
