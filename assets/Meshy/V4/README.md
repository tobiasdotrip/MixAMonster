# Première famille de MixAMonster

Trois créations à partir de texte, sans modèle source. Chaque GLB contient un maillage statique et une texture de couleur 2 048 × 2 048. Mesures obtenues avec `meshy inspect model`. Coût total de 60 crédits, dont 30 pour les formes et 30 pour les textures. Solde observé après génération de 5 050 crédits.

Pour examiner un fichier depuis la racine du projet, `meshy view assets/Meshy/brindille.glb` ouvre la visionneuse dans le navigateur. Les rotations, les petits bonds et la collerette de Pinflamme sont réalisés dans Roblox. Les GLB ne contiennent ni squelette ni animation.

## Intégration dans Studio

Les fichiers Luau générés sont inclus. Aucune conversion à effectuer pour jouer. Pour renouveler ces données après modification des trois GLB centrés, lancer `python3 tools/pack_companions.py` puis `python3 tools/build_rbxlx.py`. Le premier outil requiert FFmpeg et Zstandard. Il cible la disposition des attributs de ces trois fichiers.

Le client partage les maillages entre les portraits et le monde. Les textures embarquées font 192 × 192 pixels. Si Roblox refuse la création d’un EditableMesh ou d’une EditableImage, le jeu conserve la version procédurale de l’espèce. Les autorisations en ligne n’ont pas été modifiées et les modèles n’ont pas été publiés. Le rendu sur téléphone physique reste à vérifier.

## Brindille

- [brindille.glb](../brindille.glb) · 4 455 triangles
- `text_to_3d_preview` · `01a29e61-67cd-732e-a8f6-97dc22b7179a`
- `text_to_3d_refine` · `01a29e63-e71b-7650-91ee-b0dbb4a7d120`

### Forme

Brindille, a single original adorable seedling forest cub for a cozy colorful low poly collectible game. A tiny seated chubby baby bunny-squirrel, pear-shaped little body, oversized round head directly on body, two broad thick asymmetrical sprouting leaf ears that grow in a V from top of head and curl at their tips, tiny acorn tail, two stubby paws held to chest and two plump feet planted firmly on ground, friendly smiling face, big glossy black oval eyes with white glints wide apart low on face, tiny button nose and small happy smile. Simple large smooth volumes, matte painted vinyl toy, one connected figure, no base, no accessories, no text, no ground.

### Texture

Mint leaf green cub with lime green leaf ears and a single central emerald vein, deep jade ear tips. Pale vanilla face mask, warm cream belly. Coral pink cheek spots. Two shiny near-black warm brown eyes with twin white catchlights, tiny smiling mouth and nose. Soft clean painted vinyl, flat saturated colors, no lettering.

## Braison

- [braison.glb](../braison.glb) · 4 396 triangles
- `text_to_3d_preview` · `01a29e61-7a03-770d-b5cd-d15b3b89db18`
- `text_to_3d_refine` · `01a29e64-069a-77d2-a637-bfbd71f2c76a`

### Forme

Braison, one original adorable tiny ember fox kitten mascot for a cozy colorful low poly collectible game. Chubby seated kitten with huge round head directly against the little round body. Two rounded triangular fox ears, tiny three lobed sculpted flame tuft on top of head, two small front paws tucked under chin and two plump feet resting firmly on ground. ONE thick curving flame shaped tail hugs the body rising on the side. Wide set huge glossy black oval eyes low on face with white catchlights, tiny smiling mouth, tiny button nose. Simple chunky smooth forms, matte painted vinyl toy, single connected figure, no base or text.

### Texture

Warm tangerine and vermilion red fox kitten. Buttercream muzzle and belly. Honey yellow tipped flame tail and flame tuft. Dark cocoa paws, rosy cheeks. Glossy dark espresso eyes, white glints, small smiling mouth. Bold clean flat color blocks like a painted collectible toy. No lettering, no realistic fur.

## Pinflamme

- [pinflamme.glb](pinflamme.glb) · 4 466 triangles
- `text_to_3d_preview` · `01a29e61-86bd-75eb-8d45-f9abf83b5b3d`
- `text_to_3d_refine` · `01a29e63-f6bd-741d-bdba-819620a0937a`

### Forme

Pinflamme, one adorable original leaf-eared fire fox cub collectible game mascot. Seated chubby little body with huge round baby fox face, two big pointy thick leaf shaped ears with a central crease tilted outward in a V, three-lobed flame crest between ears, small pointed leaf collar around neck. One big fluffy curled flame tail hugs its side. Little paws tucked against round belly. Plump feet firmly on ground. Large glossy black oval eyes wide apart low in face with twin white glints, tiny happy smile. Thick connected details, smooth chunky matte painted vinyl toy, no base no text no accessories.

### Texture

Autumn honey orange baby fox cub with emerald green leaf ears and a lime leaf collar, coral orange flame tuft and a fiery orange curled tail with golden tips. Warm cream cheek mask and belly, pink blush. Dark brown glossy oval eyes with white glints and a tiny smiling mouth. Hand painted collectible vinyl, clean simple color areas, no letters.
