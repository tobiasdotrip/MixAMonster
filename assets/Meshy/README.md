# Modèles de MixAMonster V6

Les 12 espèces et les trois œufs utilisent les GLB texturés de ce dossier. Les anciennes versions de Pinflamme et de Lumelle sont conservées dans [V5](V5/README.md). Le convertisseur ignore les archives.

[Voir la galerie V6](../../docs/Art-V6/index.html) · [Voir la démonstration des mouvements](../../docs/Art-V6/animations.mp4)

## Fichiers et tâches Meshy

La commande `meshy inspect model` a mesuré les triangles et les textures. Les cinq nouveaux GLB ont chacun un maillage statique et une texture de couleur de 2 048 × 2 048. Ils ont coûté 100 crédits, plus 4 crédits pour [les icônes de Nano Banana 3](../Icons/NanoBanana3.png), tâche `text_to_image` `01a29e86-a26b-77c3-aa57-8304e0df4463`.

| Modèle | Triangles | text_to_3d_preview | text_to_3d_refine |
|---|---:|---|---|
| [brindille](brindille.glb) | 4 455 | `01a29e61-67cd-732e-a8f6-97dc22b7179a` | `01a29e63-e71b-7650-91ee-b0dbb4a7d120` |
| [braison](braison.glb) | 4 396 | `01a29e61-7a03-770d-b5cd-d15b3b89db18` | `01a29e64-069a-77d2-a637-bfbd71f2c76a` |
| [voltine](voltine.glb) | 4 612 | `01a29e74-a95b-77cf-83f8-b5456331a6aa` | `01a29e75-afa0-70fe-b043-36c8c4ee9bd3` |
| [givreau](givreau.glb) | 3 812 | `01a29e74-b81b-741e-9148-41805e820f76` | `01a29e75-be2e-7150-bfc4-421797705a20` |
| [ferroc](ferroc.glb) | 3 743 | `01a29e74-cca3-767b-8f89-4746344aff83` | `01a29e75-cef6-7341-8988-2811beb30fce` |
| [vapeurix](vapeurix.glb) | 4 294 | `01a29e74-eb72-7047-b167-09647a0017fe` | `01a29e75-e958-72b5-b8fd-b467ecf3a479` |
| [sylvamp](sylvamp.glb) | 4 225 | `01a29e74-f72a-75f8-9456-f47d746ddb0a` | `01a29e75-fb70-7738-bd1e-bf24591a50d0` |
| [foudroche](foudroche.glb) | 3 946 | `01a29e75-0722-75aa-8375-28c3292b7cb0` | `01a29e76-09ee-71d4-9e5a-cead0584db00` |
| [pyrotonnerre](pyrotonnerre.glb) | 4 080 | `01a29e75-16ab-7285-8e85-db00fda1b673` | `01a29e76-2578-76c3-bc5b-749896de276f` |
| [astralys](astralys.glb) | 4 432 | `01a29e75-2ca0-744b-85b4-1e9e42079a6b` | `01a29e76-3407-732e-8386-2d754aa45e47` |
| [pinflamme](pinflamme.glb) | 4 233 | `01a29e85-eff6-72fa-b5fc-e9a5086a5331` | `01a29e86-f68e-7365-a3c4-b6c8ee38c81f` |
| [lumelle](lumelle.glb) | 4 447 | `01a29e86-07c6-702c-b1dd-70ebe35651a7` | `01a29e87-04f3-7234-a3b9-d4fff6b89748` |
| [egg_meadow](egg_meadow.glb) | 2 344 | `01a29e86-1e39-71a0-ade0-9868ab9671c8` | `01a29e87-1bd4-77a0-9d98-bbd212286b68` |
| [egg_storm](egg_storm.glb) | 2 546 | `01a29e86-2e67-7404-a488-4d9e1a6bbe31` | `01a29e87-2b39-7475-8a3c-9140b16a3416` |
| [egg_abyss](egg_abyss.glb) | 2 559 | `01a29e86-3d3b-7106-8718-4786ac5dd226` | `01a29e87-3bae-72a3-8638-7cd45112f917` |

## Dans Roblox Studio

Ouvrir [MixAMonster.rbxlx](../../build/MixAMonster.rbxlx) et lancer Play. Les scripts reconstruisent le monde au démarrage. Pour examiner le GLB original, `meshy view assets/Meshy/pinflamme.glb` ouvre la visionneuse dans le navigateur depuis la racine du projet.

Les cinq mutations partagent le même maillage. Le client transforme les couleurs de la texture de base et conserve le résultat pour les prochaines créatures de la même espèce. Le serveur définit les accessoires et la mutation principale. La priorité s’applique dans cet ordre, Néant, Galaxie, Électrique, Givré puis Doré. Les accessoires des mutations secondaires restent visibles. Le cœur noir et le disque en rotation correspondent à Galaxie. L’option de mouvement réduit arrête la rotation.

Le client construit le squelette des 12 créatures avec PetMotion au chargement. Les articulations de la tête, du thorax, des oreilles, de la queue et des ailes déplacent les sommets du maillage sur place. Les pieds et la zone de sélection restent ancrés sur le socle. Les œufs utilisent le balancement de la couveuse. Les GLB ne contiennent ni squelette, ni animation, ni variantes de mutation. Les textures intégrées au jeu font 192 × 192 pixels. Si Roblox refuse les ressources dynamiques, les créatures procédurales prennent le relais. Les autorisations en ligne restent à vérifier avant toute publication.

## Reconstruction

Après modification d’un GLB, lancer `python3 tools/pack_companions.py`, puis `python3 tools/build_rbxlx.py`. Le premier outil utilise FFmpeg et Zstandard. Il convertit aussi la planche de 12 icônes dans un atlas de 256 × 192 pixels. Il cible les GLB Meshy de ce dossier, avec un seul maillage centré et une texture de couleur. Les tailles dans `CreatureVisuals.luau` règlent le cadrage et la position des accessoires. Le fichier `tests/CompanionVisuals.client.luau` peut être exécuté côté client dans Play via le MCP de Studio.

## Consignes de génération

Les [deux premières créations](V4/README.md) proviennent de la V4. Les textes ci-dessous décrivent les générations V5 et V6.

### Voltine

One original cute collectible game mascot. A fluffy round baby lightning chinchilla, two tall zig zag antenna horns with big spherical tips, two small round ears, short tufted cheeks, a thick lightning bolt shaped tail on the side. Tiny paws held under chin and stubby feet. A raised chevron across the chest. Centered symmetrical front facing, oversized head, huge oval glossy black eyes with white glints and a tiny happy smile. Simple connected volumes, like a painted vinyl toy, smooth low poly, no stand, no scenery, no text.

Bright lemon yellow coat, navy blue zigzag markings, pale butter face, electric cyan ball tips, warm coral blush. Huge ink black eyes with bright white glints, small smiling mouth. Bold clean flat areas of saturated color, hand painted toy, matte finish, no text.

### Givreau

One original cute collectible game mascot. A little plump round baby arctic seal pup with two flipper paws, a tiny crown of three chunky faceted ice crystals, a little snowflake embossed on its tummy and two short tail flippers resting on ground. Cozy scalloped fluffy collar and button nose. Centered symmetrical front facing, oversized head, huge oval glossy black eyes with white glints and a tiny happy smile. Simple connected volumes, like a painted vinyl toy, smooth low poly, no stand, no scenery, no text.

Glacier blue body fading into white snowy tummy and cream muzzle. Aqua crystal crown with white edges, blue flippers, pink cheeks. Huge ink black eyes with bright white glints, small smiling mouth. Bold clean flat areas of saturated color, hand painted toy, matte finish, no text.

### Ferroc

One original cute collectible game mascot. A very small stout iron golem made of rounded chunky beveled ore cubes. Huge rounded square head with inset face, two horseshoe magnet prongs like ears, two short thick gauntlet arms, stubby stone feet. One big faceted diamond crystal inset in belly. Centered symmetrical front facing, oversized head, huge oval glossy black eyes with white glints and a tiny happy smile. Simple connected volumes, like a painted vinyl toy, smooth low poly, no stand, no scenery, no text.

Storm blue iron stone with copper trim, cream inset face, amber gold belly gem. Red tipped cobalt magnet horns and golden cheek dots. Huge ink black eyes with bright white glints, small smiling mouth. Bold clean flat areas of saturated color, hand painted toy, matte finish, no text.

### Vapeurix

One original cute collectible game mascot. A joyful baby cloud dragon made of thick puffy steam curls, a big round head with two short ice crystal horns, tiny round snout, folded wings of clouds, little curved tail shaped like a plume of steam. Sitting with two plump paws. Centered symmetrical front facing, oversized head, huge oval glossy black eyes with white glints and a tiny happy smile. Simple connected volumes, like a painted vinyl toy, smooth low poly, no stand, no scenery, no text.

Sky blue baby dragon with white cloud curls, ice blue horn tips, rosy pink cheek spots, warm coral belly and amber details. Huge ink black eyes with bright white glints, small smiling mouth. Bold clean flat areas of saturated color, hand painted toy, matte finish, no text.

### Sylvamp

One original cute collectible game mascot. A tiny sitting magical forest sapling. Round wooden baby with a very large acorn shaped head, two short antler branches sprouting big curled leaves. Two chunky hanging teardrop lantern fruits attached under the leaves. Small rounded twig arms and two root feet, heart shaped face patch. Centered symmetrical front facing, oversized head, huge oval glossy black eyes with white glints and a tiny happy smile. Simple connected volumes, like a painted vinyl toy, smooth low poly, no stand, no scenery, no text.

Warm chestnut bark with a light vanilla heart shaped face, jewel green and teal foliage with mint spots, golden yellow lantern fruit at the ears, rosy cheeks. Huge ink black eyes with bright white glints, small smiling mouth. Bold clean flat areas of saturated color, hand painted toy, matte finish, no text.

### Foudroche

One original cute collectible game mascot. A stout baby mountain guardian made of chunky faceted basalt boulders. Huge rounded stone head, two thick upward lightning crystal horns, broad muscular rock fists grounded at sides like a small gorilla, little feet, raised zigzag crack seams and a big central thunderbolt emblem. Centered symmetrical front facing, oversized head, huge oval glossy black eyes with white glints and a tiny happy smile. Simple connected volumes, like a painted vinyl toy, smooth low poly, no stand, no scenery, no text.

Deep blue charcoal basalt, bright electric cyan glowing seams, golden yellow lightning emblem, sky blue crystalline horns, soft blue gray face. Huge ink black eyes with bright white glints, small smiling mouth. Bold clean flat areas of saturated color, hand painted toy, matte finish, no text.

### Pyrotonnerre

One original cute collectible game mascot. Baby thunder phoenix chick with a large round head, little curved beak, dramatic swept crest of three flame feathers, two chunky wings with lightning shaped tips held slightly outward. Sitting on two plump feet. Three thick flame tail feathers fan out behind. Centered symmetrical front facing, oversized head, huge oval glossy black eyes with white glints and a tiny happy smile. Simple connected volumes, like a painted vinyl toy, smooth low poly, no stand, no scenery, no text.

Vibrant coral red bird with golden flame tips, white cheek tufts, orange beak, dark navy and vivid cyan lightning stripes on wing edges. Golden heart on chest. Huge ink black eyes with bright white glints, small smiling mouth. Bold clean flat areas of saturated color, hand painted toy, matte finish, no text.

### Astralys

One original cute collectible game mascot. A magical floating star flower sprite. One big smiling round baby face framed by eight large pointed overlapping flower petals, with a five pointed star on forehead. Tiny seed body, two cupped leaf hands, a skirt of thick curled petals and two tiny dangling feet. Oversized blossom silhouette. Centered symmetrical front facing, oversized head, huge oval glossy black eyes with white glints and a tiny happy smile. Simple connected volumes, like a painted vinyl toy, smooth low poly, no stand, no scenery, no text.

Galaxy violet and deep indigo petals with turquoise tips, fine tiny star speckles, pale lavender face, luminous gold star, soft rose blush, teal leaves. Huge ink black eyes with bright white glints, small smiling mouth. Bold clean flat areas of saturated color, hand painted toy, matte finish, no text.

## Créations V6

### pinflamme

An original very cute round baby RED PANDA cub, sitting on two plump paws, with a HUGE fluffy curled striped tail rising on its side. A tiny living pine sprout shaped like a three-lobed flame grows from between its two rounded panda ears. Oversized wide round head, white cheek tufts, tiny button nose and happy smile. Very large dark glossy oval eyes with bright catchlights. Tiny little paws hold a small pine cone against a soft fluffy belly. A subtle ruff of pointed leaves. Broad chunky simple forms, a very lovable baby forest animal, compact chibi painted vinyl collectible for a bright Roblox game. One complete connected animal facing forward, no hat, no pedestal, no letters, no environment.

Adorable scarlet red panda cub. Warm burnt orange red fur, creamy white cheek mask, white eyebrows and chest. Espresso brown paws, chocolate glossy eyes with white glints, smiling mouth, rosy cheeks. A golden yellow and tangerine flame sprout on top. Striped fluffy amber and red tail. Emerald green and lime leaf collar, copper pinecone. Crisp hand painted vinyl toy, bold clean flat color areas. No letters.

### lumelle

One original adorable baby lunar moth spirit, big fluffy rounded kitten face, two sweeping curled short antennae with little star-shaped tips and TWO large symmetrical pairs of open scalloped butterfly wings framing the face on the left and right. Large front facing round face with two huge black sparkling eyes, little sweet smile, rosy cheeks, fluffy neck ruff, two tiny paws holding a round glowing lantern belly, tiny feet. A crescent marking at center of forehead. Broad smooth wing panels. Open-wing symmetrical pose facing front. Character has wings wider than it is tall, simple chibi vinyl collectible game mascot, one connected figure, no stand or ground or text.

Pale vanilla baby face with dark purple glossy eyes, twin bright catchlights, tiny smiling mouth and pink blush. Twilight purple wings with rich indigo edges, turquoise gradients, gold star dots and gold crescent moon motifs. Golden crescent on forehead. Butter yellow luminous lantern belly, lilac fluffy ruff and pale mint antenna tips. Painted matte toy. No text.

### egg_meadow

One single upright closed magical forest egg from a collectible game, beautiful simple plump classic egg silhouette, rounded bottom and tapered top. Two broad curled sprouting leaves on the tip, a sculpted band of overlapping pointed leaves wrapping the bottom third, a small raised five petal flower emblem centered on the front, smooth plump shell with several rounded spots. Stylized chunky low poly painted vinyl toy. One connected collectible, symmetrical straight on, no crack, no animal, no face, no base or floor or letters.

Warm vanilla ivory shell, mint and leaf green spots, gold trim, scalloped green leaves around bottom shading from deep emerald green to lime tips, yellow and white daisy with orange center, lime green sprout on top. Cheerful, clean saturated flat vinyl toy colors.

### egg_storm

One single magical storm egg for a cute collectible egg hatching game. Smooth clean intact upright oval egg silhouette with round base, a BIG raised centered lightning bolt emblem on the front, two small angular crystalline horn tips at the top, interlocking frosted zigzag band around bottom third, a couple of sculpted tiny storm clouds as trim. Round chunky low-poly painted toy, one connected egg, front facing, no cracks, no character, no face, no pedestal, no environment or letters.

Electric cobalt blue egg shell, large bright yellow thunderbolt edged in navy, ice blue crystalline lower facets, snowy white cloud puffs, cyan cyan horn tips, small yellow stars. Saturated clean flat painted vinyl with high contrast. No text.

### egg_abyss

One single magical cosmic egg for a fantasy egg hatching game. Smooth intact egg with a large sculpted five point star emblem centered on the front. A tilted thin elliptical planetary ring attached around the lower third. Two short sculpted crescent prongs on top hugging a small faceted star gem. A few embossed tiny stars and moon shapes across the shell. Chunky stylized low-poly game collectible, upright intact egg shape, one connected object seen from front. No animal, no face, no stand or ground, no writing.

Indigo and vivid violet galaxy shell with a blue magenta nebula swirl. Bright golden centered star and small gold crescent moons. Luminous cyan planet ring with gold rim. Lavender gem at the apex. Tiny bright white star speckles. Bold saturated painted vinyl. No text.
