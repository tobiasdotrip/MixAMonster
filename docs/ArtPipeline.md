# MixAMonster — Pipeline Artistique & Import Roblox (Condensé)

Pour les douze créatures et les trois œufs de la V6, consulter [les modèles livrés et leur intégration](../assets/Meshy/README.md). Le manifeste initial décrit les pistes de conception.

Ce guide résume le strict nécessaire pour transformer vos images [NanoBanana3.md](NanoBanana3.md) en modèles 3D Roblox conformes à [AssetManifest.csv](AssetManifest.csv) sans casser la logique existante.

## 1. Direction visuelle & Échelle

- **Style** : figurines 3D stylisées, silhouettes lisibles à distance, aplats colorés (`SmoothPlastic` / `Metal` / `Ice` / `Neon` discret), peu de détails fins.
- **Échelle relative à l'avatar R15 (`~5 studs`)** :
  - `Normal` (`1.0x`) : base `2.8–3.8 studs`, hybride T1 `3.8–4.8 studs`, hybride T2 `4.8–5.6 studs`, empreinte au sol `≤ 3.9 studs`.
  - `Tiny` (`0.72x`) et `Titanic` (`1.55x`, empreinte max `≤ 6.5 studs` pour un espacement min de `9.90 studs` entre socles) réutilisent **le même maillage de base** mis à l'échelle par le code.
- **Lot pilote P0 (19 images dans [NanoBanana3.md](NanoBanana3.md))** :
  1. `NB3-A01` (`brindille`), `NB3-A02` (`braison`), `NB3-A03` (`pinflamme`) — 4 angles chacun (3/4 Maître → Face → Profil → Dos).
  2. `NB3-A13` (`egg_meadow`) — 3/4 Maître → Face.
  3. `NB3-A17` (Couveuse), `NB3-A16` (Labo), `NB3-A21` (Socle) — 3/4 Maître.
  4. `NB3-B06` (comparatif 3 tailles + avatar) & `NB3-B01` (avant/après `Golden`).

## 2. Conversion 3D (Meshy AI / Higgsfield) & Retouche

- **Entrées** : 1 image par angle (jamais de planche 4-en-1), fond uni `#E8ECF0`, sans particules ni ombre dure.
- **Orientation & Pivot** : face vers **`-Z`** (avant Roblox), haut **`+Y`**, pivot centré à la base au sol **`Y = 0`**.
- **Budget & Séparation** : viser `2 000–5 000` triangles par créature (`≤ 8 000` pour T2). Séparer ou nommer proprement les parties clés si vous animez/teintez (`Body`, `Head`, yeux protégés).
- **Mutations cumulables (pas de variantes 3D redondantes)** : `Golden`, `Frozen`, `Electric`, `Galaxy`, `Void` sont appliquées dynamiquement par `CreatureVisuals.applyMutationsVisual` avec priorité surface `Void > Galaxy > Golden > Frozen` et contour `Void > Electric > Golden`. Les yeux ne doivent jamais être recouverts.

## 3. Import & Remplacement dans Roblox Studio

Pour remplacer un modèle provisoire généré par `src/ReplicatedStorage/Shared/CreatureVisuals.luau` :

1. Importer le `.fbx`/`.glb` dans `ReplicatedStorage/Assets/Creatures/<speciesId>` (identifiant exact de `AssetManifest.csv`, ex. `pinflamme`) et renseigner `roblox_asset_id` dans `AssetManifest.csv`.
2. Vérifier la structure contractuelle du `Model` :
   - `PrimaryPart` nommée **`RootPart`** (invisible, `Anchored = true`, `CanCollide = false`, pivot `Y = 0`).
   - 5 `Attachment` obligatoires : **`RootAttachment`** (sur `RootPart`), **`BodyAttachment`** (sur `Body`), **`HeadAttachment`**, **`HornLeftAttachment`** et **`HornRightAttachment`** (sur `Head`, utilisés par l'Arc Conducteur et les accessoires de mutations).
   - Attributs sur les `MeshPart` : `MutationTarget = true` (corps teintable), `MutationAccent = true` (détails), `PreserveFace = true` (yeux jamais assombris).
   - Part invisible **`Hitbox`** (`CanQuery = true`, `CanCollide = false`, taille min `3.2×3.2×3.2`) avec `ClickDetector`.
3. Dans `CreatureVisuals.createCreatureModel`, cloner le template trouvé sous `ReplicatedStorage/Assets/Creatures/<speciesId>` avant le fallback procédural, puis laisser `scaleModelAroundRoot`, `applyMutationsVisual` et `updateBillboard` s'exécuter normalement.
4. **Contrôle final** : tester en Playtest sur mobile (iPhone) et sur un terrain rempli en `Titanic` + 5 mutations (vérifier lisibilité des yeux, absence de chevauchement entre socles et `reducedMotion = true` → `0` particule).
