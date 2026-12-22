# MixAMonster — Guide et Prompts Nano Banana 3

Ce document contient l'ensemble des prompts **autonomes en anglais**, prêts à copier individuellement dans **Nano Banana 3** (aucun champ à compléter), classés et commentés en **français**. Les identifiants `NB3-*` correspondent exactement à la colonne `prompt_id` de [AssetManifest.csv](AssetManifest.csv).

---

## Mode d'emploi rapide et règles d'or

1. **Un angle = une image** : ne générez jamais de planche multi-vues (turnaround sheet 4-en-1) pour Meshy/Higgsfield. Générez toujours **1 image dédiée par angle** (Vue 3/4 maître, puis Face, Profil, Dos).
2. **Chaîne de cohérence** : validez d'abord la **Vue 3/4 Maître**. Attachez ensuite cette image approuvée comme image de référence dans Nano Banana 3 avant de coller les prompts **Face**, **Profil** et **Dos** correspondants.
3. **Hygiène visuelle 3D (Partie A uniquement)** : fond uni neutre `#E8ECF0`, éclairage studio diffus sans ombre portée dure, sujet entier centré avec marge de sécurité, zéro texte, zéro décor, zéro particule flottante.
4. **Séparation stricte** : les prompts des Parties B et C (effets visuels, comparatifs, icônes UI et key arts) ne servent **jamais** d'entrée directe pour la reconstruction 3D.

---

## Ordre recommandé — Première série d'images à générer (Lot Pilote P0)

Avant de produire tout le catalogue, générez cette **première série de 19 images** afin de valider toute la chaîne (Nano Banana 3 -> Meshy/Higgsfield -> Blender -> Roblox Studio) sur la **famille pilote (`brindille` + `braison` -> `pinflamme`)** :

1. **Créatures pilotes (12 images)** :
   - `NB3-A01` (**Brindille**) : 3/4 Maître -> Face -> Profil -> Dos
   - `NB3-A02` (**Braison**) : 3/4 Maître -> Face -> Profil -> Dos
   - `NB3-A03` (**Pinflamme**, hybride de Brindille + Braison) : 3/4 Maître -> Face -> Profil -> Dos *(attachez aussi Brindille + Braison en référence secondaire si souhaité pour renforcer l'air de famille)*
2. **Œuf de départ (2 images prioritaires, puis profil/dos)** :
   - `NB3-A13` (**Œuf de Clairière / `egg_meadow`**) : 3/4 Maître -> Face
3. **Bâtiments clés du tutoriel (3 images 3/4 Maître d'abord)** :
   - `NB3-A17` (**Couveuse principale**) : 3/4 Maître
   - `NB3-A16` (**Laboratoire de fusion**) : 3/4 Maître
   - `NB3-A21` (**Socle de créature**) : 3/4 Maître
4. **Validation d'échelle et d'une mutation (2 images)** :
   - `NB3-B06` (**Comparatif 3 tailles `Tiny`/`Normal`/`Titanic` + Avatar R15** sur `pinflamme`)
   - `NB3-B01` (**Avant/Après mutation `Golden`** sur `pinflamme`)

Une fois ce lot pilote validé dans Roblox Studio, passez au lot P1 (familles `volt`, `frost`, `mineral`, `ether`, hybrides T1 et moment signature Orage/Arc conducteur).

---

# PARTIE A — Références 3D (Turnarounds pour Meshy AI / Higgsfield)

## A.1 Les 12 Créatures (Famille pilote en tête)

---

### `NB3-A01` — `brindille` (Brindille — Base `flora`, P0 Pilote)
*Commentaire FR : Starter 1 de l'Œuf de Clairière. Bulbe végétal amical, double feuille en V sur la tête, corps écorce douce `#8C5E3C` et ventre crème `#F2EAD3`. Traits clés à préserver pour ses hybrides (`pinflamme`, `sylvamp`) : les deux feuilles épaisses en V et la rondeur organique.*

#### Vue 3/4 Maître (`brindille` — `NB3-A01-3Q`)
```text
Stylized 3D collectible toy creature design of a friendly small forest bulb monster standing on four short stubby wooden legs, front three-quarter view at 30 degrees angle, full body completely visible and centered with generous margin on a solid flat neutral light gray background #E8ECF0. Chubby rounded warm brown smooth bark body #8C5E3C with a cream belly patch #F2EAD3, large expressive head smoothly merged into the torso, big glossy dark brown oval eyes #2A1F1A with crisp white specular highlights and a gentle curved smile. Two thick rounded vibrant green sprout leaves #4FBF67 with bright lime tips #A3E65E growing in a bold V shape on top of the head, and a short curved stem tail ending in a small rounded green bud. Clean simplified vinyl figurine proportions, bold readable silhouette, smooth matte satin surfaces, minimal fine detail, soft even studio lighting, no harsh cast shadows, no ground plane, no props, no particles, no text, no watermark.
```

#### Vue de Face (`brindille` — `NB3-A01-FRONT`, avec `NB3-A01-3Q` en référence)
```text
Using the exact same stylized 3D forest bulb creature from the reference image, generate a strict orthographic straight-on front view showing the full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, symmetrical V-shaped thick green head leaves #4FBF67 with lime tips #A3E65E, warm brown bark body #8C5E3C, cream belly #F2EAD3, four short wooden legs planted firmly on the invisible ground line, and big friendly dark brown eyes with white highlights facing directly forward. Neutral symmetrical standing pose, soft even studio lighting, clean smooth vinyl toy finish, no harsh shadows, no background scenery, no particles, no text, no cropped parts.
```

#### Vue de Profil (`brindille` — `NB3-A01-SIDE`, avec `NB3-A01-3Q` en référence)
```text
Using the exact same stylized 3D forest bulb creature from the reference image, generate a strict orthographic pure left side profile view facing left, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, chubby rounded warm brown bark silhouette #8C5E3C, cream chest curve #F2EAD3, thick green V leaves #4FBF67 angled cleanly on top of the head, short stubby legs aligned horizontally on the ground line, and the short curved green stem tail with a rounded bud clearly visible at the rear. Neutral standing pose, soft even studio lighting, clean smooth vinyl toy finish, no harsh shadows, no props, no particles, no text, no cropped parts.
```

#### Vue de Dos (`brindille` — `NB3-A01-BACK`, avec `NB3-A01-3Q` en référence)
```text
Using the exact same stylized 3D forest bulb creature from the reference image, generate a strict orthographic straight-on rear back view, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, rounded warm brown bark back #8C5E3C, symmetrical rear view of the two thick green V-shaped head leaves #4FBF67 with lime tips #A3E65E, four short stubby wooden legs, and the curved stem tail ending in a small green bud centered at the lower back. Neutral standing pose, soft even studio lighting, clean smooth vinyl toy finish, no harsh shadows, no scenery, no particles, no text, no cropped parts.
```

---

### `NB3-A02` — `braison` (Braison — Base `ember`, P0 Pilote)
*Commentaire FR : Starter 2 de l'Œuf de Clairière. Petit diablotin-lézard de braise bipède, crête de flamme sculptée en 3 langues, queue-flamme en virgule, cornes charbon `#3D2D30`. Important pour la 3D : les flammes doivent être des volumes lisses stylisés (comme de la résine ou du vinyle), pas du feu réaliste ni des particules.*

#### Vue 3/4 Maître (`braison` — `NB3-A02-3Q`)
```text
Stylized 3D collectible toy creature design of a playful small ember lizard imp standing bipedally on two sturdy short legs, front three-quarter view at 30 degrees angle, full body completely visible and centered with generous margin on a solid flat neutral light gray background #E8ECF0. Compact rounded bright ember-red body #E84A2F with a dark warm charcoal chest plate #3D2D30 featuring clean glowing orange magma seams #FF8A2B. Large expressive head with big bright amber-gold eyes #FFD447 outlined in charcoal, cheerful mischievous smile, two short stubby charcoal horns #3D2D30, and a bold sculpted three-tongue stylized solid flame crest on top of the head transitioning cleanly from orange #FF8A2B to bright yellow #FFD447. Thick curved tail ending in a chunky sculpted teardrop flame shape. Clean simplified vinyl figurine proportions, solid chunky shapes suitable for 3D modeling, smooth satin finish, minimal fine detail, soft even studio lighting, no realistic fire, no smoke, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`braison` — `NB3-A02-FRONT`, avec `NB3-A02-3Q` en référence)
```text
Using the exact same stylized 3D ember lizard creature from the reference image, generate a strict orthographic straight-on front view showing the full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, ember-red body #E84A2F, dark charcoal chest plate #3D2D30 with glowing orange seams #FF8A2B, short stubby arms held slightly outward in a neutral friendly pose, sturdy bipedal legs, two short charcoal horns, symmetrical sculpted solid flame crest #FF8A2B to #FFD447 on top of the head, and big cheerful amber-gold eyes looking directly forward. Soft even studio lighting, clean vinyl toy finish, no realistic fire or particles, no harsh shadows, no scenery, no text, no cropped parts.
```

#### Vue de Profil (`braison` — `NB3-A02-SIDE`, avec `NB3-A02-3Q` en référence)
```text
Using the exact same stylized 3D ember lizard creature from the reference image, generate a strict orthographic pure left side profile view facing left, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, slightly forward-balanced bipedal stance, ember-red body #E84A2F, charcoal chest plate #3D2D30, short charcoal horn, sculpted solid orange-yellow flame crest curving backward on the head, and the chunky curved tail ending in a solid sculpted flame tip clearly separated from the body. Soft even studio lighting, clean vinyl toy finish, no smoke or particles, no harsh shadows, no scenery, no text, no cropped parts.
```

#### Vue de Dos (`braison` — `NB3-A02-BACK`, avec `NB3-A02-3Q` en référence)
```text
Using the exact same stylized 3D ember lizard creature from the reference image, generate a strict orthographic straight-on rear back view, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, smooth rounded ember-red back #E84A2F with two small charcoal ridge bumps, back of the short charcoal horns and solid sculpted orange-yellow flame crest, sturdy bipedal legs, and the curved tail with its chunky solid flame tip clearly visible at the rear. Soft even studio lighting, clean vinyl toy finish, no smoke or particles, no harsh shadows, no scenery, no text, no cropped parts.
```

---

### `NB3-A03` — `pinflamme` (Pinflamme — Hybride T1 `flora_ember`, P0 Pilote)
*Commentaire FR : Hybride pilote né de `brindille` + `braison`. **Traits hérités explicites** : de `brindille` -> corps bulbeux en bois chaud `#8C5E3C` formé de grosses écailles de pomme de pin arrondies et collerette de 4 larges feuilles vertes `#4FBF67` autour du cou ; de `braison` -> panache de flamme solide sculpté `#FF8A2B`/`#FFD447` au sommet du crâne, queue-flamme courbée et rainures rouge-braise `#E84A2F` qui luisent entre les écailles de bois.*

#### Vue 3/4 Maître (`pinflamme` — `NB3-A03-3Q`)
```text
Stylized 3D collectible toy creature design of a charming pinecone-flame hybrid monster combining traits of a forest bulb creature and an ember lizard, standing bipedally on sturdy stubby wooden legs, front three-quarter view at 30 degrees angle, full body completely visible and centered with generous margin on a solid flat neutral light gray background #E8ECF0. Inherited from its forest parent: a chubby rounded warm brown body #8C5E3C sculpted into big chunky smooth overlapping pinecone wood scales and a bold collar of four thick vibrant green leaves #4FBF67 around the neck. Inherited from its ember parent: glowing ember-red and orange molten grooves #E84A2F shining softly between the pinecone scales, a tall sculpted solid stylized flame plume #FF8A2B to #FFD447 bursting from the top of the head, and a thick curved ember tail ending in a solid sculpted flame tip. Big expressive friendly warm golden-brown eyes with bright white highlights and a happy confident grin. Clean vinyl collectible toy style, solid chunky volumes for 3D modeling, minimal fine detail, soft even studio lighting, no realistic fire, no particles, no harsh shadows, no scenery, no text, no watermark.
```

#### Vue de Face (`pinflamme` — `NB3-A03-FRONT`, avec `NB3-A03-3Q` en référence)
```text
Using the exact same stylized 3D pinecone-flame hybrid creature from the reference image, generate a strict orthographic straight-on front view showing the full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: chunky warm brown pinecone-scaled torso #8C5E3C with glowing ember-red seams #E84A2F, symmetrical four-leaf vibrant green neck collar #4FBF67, short rounded wooden arms held slightly outward in a neutral standing pose, sturdy stubby legs, friendly face with big glossy eyes looking forward, and the symmetrical solid sculpted orange-yellow flame plume rising cleanly from the crown. Soft even studio lighting, smooth satin vinyl toy finish, no particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`pinflamme` — `NB3-A03-SIDE`, avec `NB3-A03-3Q` en référence)
```text
Using the exact same stylized 3D pinecone-flame hybrid creature from the reference image, generate a strict orthographic pure left side profile view facing left, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: rounded pinecone-scaled warm brown back and belly #8C5E3C with ember seams #E84A2F, thick green leaf collar #4FBF67 around the neck, solid sculpted orange-yellow head flame plume curving gently back, sturdy bipedal stance, and the curved tail with its chunky solid sculpted flame tip extending cleanly behind the body. Soft even studio lighting, clean vinyl toy finish, no particles, no harsh shadows, no scenery, no text, no cropped parts.
```

#### Vue de Dos (`pinflamme` — `NB3-A03-BACK`, avec `NB3-A03-3Q` en référence)
```text
Using the exact same stylized 3D pinecone-flame hybrid creature from the reference image, generate a strict orthographic straight-on rear back view, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: large chunky warm brown pinecone wood scales #8C5E3C across the back with subtle glowing orange-red grooves #E84A2F between them, back leaves of the vibrant green collar #4FBF67, rear view of the sculpted solid flame crown #FF8A2B to #FFD447, sturdy legs, and the curved flame-tipped tail centered at the base of the back. Soft even studio lighting, clean vinyl toy finish, no particles, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A04` — `voltine` (Voltine — Base `volt`, Conductrice, P1)
*Commentaire FR : Créature conductrice de l'Œuf d'Orage. Renard-gerboise électrique agile `#FFE14D`, grandes antennes-oreilles paratonnerres en cuivre `#D9843B` terminées par des sphères cyan `#3AD6FF` (signal visuel immédiat de conductivité !), queue en éclair épais et pattes ardoise `#2A3347`.*

#### Vue 3/4 Maître (`voltine` — `NB3-A04-3Q`)
```text
Stylized 3D collectible toy creature design of an agile small electric fox-jerboa monster standing alert on two springy legs, front three-quarter view at 30 degrees angle, full body completely visible and centered with generous margin on a solid flat neutral light gray background #E8ECF0. Sleek rounded bright volt-yellow body #FFE14D with dark slate-blue insulating paws and chest stripe #2A3347 and a sleek metallic copper collar ring #D9843B. Large expressive head with big bright cyan-and-dark glossy eyes, cheerful alert smile, and two tall prominent metallic copper lightning-rod antennae ears #D9843B arranged in a wide V shape, each topped with a smooth glowing cyan conductive sphere #3AD6FF. Bold chunky zigzag lightning-bolt tail in yellow #FFE14D with a bright cyan tip. Clean simplified vinyl toy proportions, sturdy thick geometry suitable for 3D modeling, smooth satin plastic and polished copper finish, soft even studio lighting, no loose lightning sparks, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`voltine` — `NB3-A04-FRONT`, avec `NB3-A04-3Q` en référence)
```text
Using the exact same stylized 3D electric fox-jerboa creature from the reference image, generate a strict orthographic straight-on front view showing the full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, bright volt-yellow body #FFE14D, dark slate-blue chest stripe and paws #2A3347, copper collar ring #D9843B, symmetrical tall copper lightning-rod antennae ears with glowing cyan spheres #3AD6FF on top, big alert eyes looking directly forward, and neutral balanced bipedal stance. Soft even studio lighting, clean vinyl and satin metal finish, no loose sparks or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`voltine` — `NB3-A04-SIDE`, avec `NB3-A04-3Q` en référence)
```text
Using the exact same stylized 3D electric fox-jerboa creature from the reference image, generate a strict orthographic pure left side profile view facing left, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, alert upright electric fox silhouette #FFE14D, dark slate-blue paws #2A3347, tall copper lightning-rod antenna ear with cyan tip sphere #3AD6FF angled slightly upward and back, and the chunky solid zigzag lightning-bolt tail clearly visible behind the body. Soft even studio lighting, clean vinyl toy finish, no sparks or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`voltine` — `NB3-A04-BACK`, avec `NB3-A04-3Q` en référence)
```text
Using the exact same stylized 3D electric fox-jerboa creature from the reference image, generate a strict orthographic straight-on rear back view, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, smooth volt-yellow back #FFE14D with dark slate-blue accent mark #2A3347, symmetrical rear view of the two tall copper lightning-rod antennae ears topped with cyan spheres #3AD6FF, copper collar ring, and the solid chunky zigzag lightning-bolt tail rising cleanly from the lower back. Soft even studio lighting, clean vinyl toy finish, no sparks or particles, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A05` — `givreau` (Givreau — Base `frost`, P1)
*Commentaire FR : Créature givre de l'Œuf d'Orage. Ourson-manchot rond blanc neige `#EDF8FF` et bleu glacier `#6FD8FF`, collerette de 5 cristaux facettés autour du cou et crête dorsale de glaçons arrondis.*

#### Vue 3/4 Maître (`givreau` — `NB3-A05-3Q`)
```text
Stylized 3D collectible toy creature design of a chubby adorable frost bear-penguin monster standing on two stout round feet, front three-quarter view at 30 degrees angle, full body completely visible and centered with generous margin on a solid flat neutral light gray background #E8ECF0. Plump teardrop snow-white body #EDF8FF with soft glacier-blue belly and flippers-arms #6FD8FF and deep frost-indigo paw pads #3B6FA8. Large round head with small round snow ears, big glossy navy-blue eyes #1B2A4A with crisp white highlights and a sweet gentle smile. Signature bold collar of five chunky faceted translucent glacier-blue ice crystals #6FD8FF with pale mint highlights #A5F3E8 framing the neck, plus three rounded ice spikes along the upper back. Clean simplified vinyl toy proportions, chunky readable faceted crystals, smooth matte snow and glossy ice contrast, soft even studio lighting, no snowflakes, no mist, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`givreau` — `NB3-A05-FRONT`, avec `NB3-A05-3Q` en référence)
```text
Using the exact same stylized 3D frost bear-penguin creature from the reference image, generate a strict orthographic straight-on front view showing the full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, plump snow-white body #EDF8FF, glacier-blue belly and stubby arms #6FD8FF held slightly outward in a neutral friendly pose, symmetrical collar of five faceted translucent glacier-blue ice crystals around the neck, small round ears, and big glossy navy-blue eyes facing directly forward. Soft even studio lighting, clean vinyl and ice toy finish, no snowflakes or mist, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`givreau` — `NB3-A05-SIDE`, avec `NB3-A05-3Q` en référence)
```text
Using the exact same stylized 3D frost bear-penguin creature from the reference image, generate a strict orthographic pure left side profile view facing left, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, plump teardrop snow-white silhouette #EDF8FF, glacier-blue belly curve #6FD8FF, faceted translucent ice crystal collar around the neck, and three smooth rounded glacier-blue ice ridge crystals clearly silhouetted along the back. Soft even studio lighting, clean vinyl and ice finish, no mist or snowflakes, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`givreau` — `NB3-A05-BACK`, avec `NB3-A05-3Q` en référence)
```text
Using the exact same stylized 3D frost bear-penguin creature from the reference image, generate a strict orthographic straight-on rear back view, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, plump snow-white back #EDF8FF with three symmetrical rounded glacier-blue ice crystals running down the spine, rear view of the faceted ice crystal neck collar #6FD8FF, small round ears, and stout glacier-blue feet. Soft even studio lighting, clean vinyl and ice finish, no mist or snowflakes, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A06` — `ferroc` (Ferroc — Base `mineral`, Conductrice, P1)
*Commentaire FR : Créature conductrice de l'Œuf de Nébuleuse. Petit golem trapu de basalte `#545B69`, poings massifs, cœur hexagonal ambre `#FF9F38` et **deux grosses bornes cylindriques en cuivre poli `#D47A3A`** sur les épaules (repère visuel immédiat de conductivité).*

#### Vue 3/4 Maître (`ferroc` — `NB3-A06-3Q`)
```text
Stylized 3D collectible toy creature design of a stout friendly mineral battery-golem monster standing firmly on two chunky hexagonal feet, front three-quarter view at 30 degrees angle, full body completely visible and centered with generous margin on a solid flat neutral light gray background #E8ECF0. Broad chunky beveled basalt-gray rock torso and heavy blocky arms #545B69 with lighter slate-gray chamfered edge plates #8690A2. Glowing hexagonal warm amber-orange crystal core #FF9F38 embedded cleanly in the center of the chest. Recessed cute stone head with bright warm pyrite-gold glowing eyes #E8B84B and a friendly sturdy jaw. Signature twin thick cylindrical polished copper conductive terminal rods #D47A3A with pyrite-gold cap rings #E8B84B rising vertically from the left and right shoulders like battery posts. Clean simplified vinyl and brushed metal toy aesthetic, minimal rock noise, bold chamfered planes, soft even studio lighting, no sparks, no dust, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`ferroc` — `NB3-A06-FRONT`, avec `NB3-A06-3Q` en référence)
```text
Using the exact same stylized 3D mineral battery-golem creature from the reference image, generate a strict orthographic straight-on front view showing the full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, broad chamfered basalt-gray torso #545B69, lighter slate armor plates #8690A2, glowing hexagonal amber chest core #FF9F38, massive chunky arms held slightly away from the sides in a neutral standing pose, sturdy hexagonal feet, friendly glowing gold eyes looking straight forward, and the symmetrical twin vertical polished copper terminal rods #D47A3A on the shoulders. Soft even studio lighting, clean stylized stone and metal finish, no dust or sparks, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`ferroc` — `NB3-A06-SIDE`, avec `NB3-A06-3Q` en référence)
```text
Using the exact same stylized 3D mineral battery-golem creature from the reference image, generate a strict orthographic pure left side profile view facing left, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, compact broad-shouldered basalt golem silhouette #545B69, chunky beveled stone arm, hexagonal foot, protruding amber chest core edge, and the thick vertical polished copper shoulder terminal rod #D47A3A with gold cap ring rising cleanly from the top of the shoulder. Soft even studio lighting, clean stylized rock and metal finish, no dust or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`ferroc` — `NB3-A06-BACK`, avec `NB3-A06-3Q` en référence)
```text
Using the exact same stylized 3D mineral battery-golem creature from the reference image, generate a strict orthographic straight-on rear back view, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, sturdy beveled basalt-gray rock back #545B69 with lighter slate-gray central plate #8690A2 and subtle copper rivet accents, symmetrical twin vertical polished copper terminal rods #D47A3A rising from both shoulders, heavy blocky arms, and thick hexagonal feet. Soft even studio lighting, clean stylized stone and metal finish, no sparks or dust, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A07` — `lumelle` (Lumelle — Base `ether`, P1)
*Commentaire FR : Créature éther de l'Œuf de Nébuleuse. Lutin-méduse astral en lévitation douce, corps perle-lavande `#A66BFF`, manches-voiles rose nébuleuse `#FF8CE0`, deux croissants dorés et anneau dorsal `#FDE68A`. Pour Meshy/Higgsfield, les éléments flottants doivent rester proches et épais (ou reliés finement avant séparation dans Blender).*

#### Vue 3/4 Maître (`lumelle` — `NB3-A07-3Q`)
```text
Stylized 3D collectible toy creature design of a serene floating ether sprite-jellyfish monster hovering gently above the ground line, front three-quarter view at 30 degrees angle, full body completely visible and centered with generous margin on a solid flat neutral light gray background #E8ECF0. Smooth pearlescent teardrop body transitioning cleanly from pearl white #F4EEFF on the head to soft ether-lavender #A66BFF and deep astral indigo #3F2E78 at the rounded scalloped hem. Two wide soft rounded sleeve-like nebula-pink veils #FF8CE0 curving smoothly outward like cozy wings. Big luminous starry golden eyes #FDE68A with white highlights and a peaceful happy expression. Two chunky smooth golden crescent moons #FDE68A framing the sides of the head and a clean smooth golden astral halo ring positioned directly behind the upper back. Clean simplified vinyl figurine aesthetic, solid smooth sculptural forms suitable for 3D modeling, soft satin pearl finish, soft even studio lighting, no sparkles, no nebula smoke, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`lumelle` — `NB3-A07-FRONT`, avec `NB3-A07-3Q` en référence)
```text
Using the exact same stylized 3D floating ether sprite creature from the reference image, generate a strict orthographic straight-on front view showing the full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, symmetrical pearlescent white-to-lavender teardrop body #F4EEFF to #A66BFF with indigo scalloped base #3F2E78, wide symmetrical nebula-pink curved veil sleeves #FF8CE0, chunky golden crescent ornaments framing both sides of the head, golden halo ring centered behind the shoulders, and peaceful luminous golden eyes looking directly forward. Soft even studio lighting, clean smooth vinyl finish, no sparkles or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`lumelle` — `NB3-A07-SIDE`, avec `NB3-A07-3Q` en référence)
```text
Using the exact same stylized 3D floating ether sprite creature from the reference image, generate a strict orthographic pure left side profile view facing left, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, graceful hovering teardrop silhouette in pearl white #F4EEFF and lavender #A66BFF, smooth nebula-pink curved veil wing #FF8CE0, chunky golden crescent near the side of the head, and the golden astral halo ring cleanly positioned behind the upper back. Soft even studio lighting, clean smooth vinyl finish, no sparkles or smoke, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`lumelle` — `NB3-A07-BACK`, avec `NB3-A07-3Q` en référence)
```text
Using the exact same stylized 3D floating ether sprite creature from the reference image, generate a strict orthographic straight-on rear back view, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Keep identical proportions, smooth lavender and astral indigo rear teardrop body #A66BFF to #3F2E78, symmetrical back view of the nebula-pink curved veil sleeves #FF8CE0, the solid golden astral halo ring #FDE68A centered across the upper back, and the pair of golden head crescents visible on either side. Soft even studio lighting, clean smooth vinyl finish, no sparkles or particles, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A08` — `foudroche` (Foudroche — Hybride T1 `volt_mineral`, Conductrice, P1)
*Commentaire FR : Hybride T1 conducteur né de `voltine` + `ferroc`. **Traits hérités explicites** : de `ferroc` -> torse et avant-bras blindés en blocs de basalte facettés `#545B69`, bagues de cuivre massif `#D47A3A` et stature de golem ancré ; de `voltine` -> deux grandes antennes paratonnerres en éclair jaune-cuivre `#FFE14D`/`#D9843B` sur les épaules, queue-éclair rigide et fentes électriques cyan `#3AD6FF` traversant la roche.*

#### Vue 3/4 Maître (`foudroche` — `NB3-A08-3Q`)
```text
Stylized 3D collectible toy creature design of a powerful friendly thunder-stone golem hybrid monster combining traits of an electric fox and a mineral battery-golem, standing firmly on sturdy legs, front three-quarter view at 30 degrees angle, full body completely visible and centered with generous margin on a solid flat neutral light gray background #E8ECF0. Inherited from its mineral parent: broad chamfered basalt-gray rock torso #545B69, lighter slate armor plates #8690A2, and massive blocky forearms banded with thick polished copper cuffs #D47A3A. Inherited from its electric parent: glowing cyan energy seams #3AD6FF running cleanly through the rock chest, two tall bold copper-and-volt-yellow zigzag lightning-rod antennae #D9843B and #FFE14D tipped with glowing cyan spheres rising from the shoulders, and a chunky solid volt-yellow lightning-bolt tail #FFE14D. Expressive armored face with bright glowing cyan-yellow eyes and a confident friendly expression. Clean simplified vinyl and brushed metal collectible style, solid bold shapes for 3D modeling, soft even studio lighting, no loose lightning arcs, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`foudroche` — `NB3-A08-FRONT`, avec `NB3-A08-3Q` en référence)
```text
Using the exact same stylized 3D thunder-stone golem hybrid creature from the reference image, generate a strict orthographic straight-on front view showing the full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: chamfered basalt-gray rock torso #545B69 with glowing cyan lightning chest seam #3AD6FF, massive arms with copper cuffs #D47A3A held slightly outward in a neutral standing pose, sturdy rock legs, bright confident eyes looking directly forward, and symmetrical tall copper-and-yellow zigzag lightning-rod antennae tipped with cyan spheres rising from both shoulders. Soft even studio lighting, clean stylized rock and metal finish, no loose sparks or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`foudroche` — `NB3-A08-SIDE`, avec `NB3-A08-3Q` en référence)
```text
Using the exact same stylized 3D thunder-stone golem hybrid creature from the reference image, generate a strict orthographic pure left side profile view facing left, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: sturdy broad-shouldered basalt golem silhouette #545B69, heavy rock arm with copper cuff #D47A3A, tall copper-and-yellow zigzag lightning-rod antenna with cyan tip sphere rising from the shoulder, and the chunky solid volt-yellow lightning-bolt tail extending cleanly from the lower back. Soft even studio lighting, clean stylized rock and metal finish, no sparks or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`foudroche` — `NB3-A08-BACK`, avec `NB3-A08-3Q` en référence)
```text
Using the exact same stylized 3D thunder-stone golem hybrid creature from the reference image, generate a strict orthographic straight-on rear back view, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: beveled basalt-gray rock back #545B69 with slate plates #8690A2 and a glowing cyan power ridge #3AD6FF, symmetrical tall copper-and-yellow zigzag shoulder antennae tipped with cyan spheres, copper-cuffed arms, and the chunky volt-yellow lightning-bolt tail centered at the lower back. Soft even studio lighting, clean stylized rock and metal finish, no sparks or particles, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A09` — `vapeurix` (Vapeurix — Hybride T1 `ember_frost`, P1)
*Commentaire FR : Hybride T1 né de `braison` + `givreau`. **Traits hérités explicites** : de `braison` -> corps agile de dragonneau-lézard rouge-braise `#E84A2F`, noyau ventral incandescent `#FF8A2B` et petites cornes charbon ; de `givreau` -> collerette de cristaux de glace bleu glacier `#6FD8FF` et crête dorsale givrée. **Synthèse** : volutes de vapeur blanche `#EDF8FF` sculptées en gros nuages solides stylisés aux épaules et au bout de la queue.*

#### Vue 3/4 Maître (`vapeurix` — `NB3-A09-3Q`)
```text
Stylized 3D collectible toy creature design of a charming steam-dragon hybrid monster combining traits of an ember lizard and a frost bear-penguin, standing bipedally on sturdy legs, front three-quarter view at 30 degrees angle, full body completely visible and centered with generous margin on a solid flat neutral light gray background #E8ECF0. Inherited from its ember parent: agile rounded ember-red lizard torso #E84A2F, warm glowing orange belly core #FF8A2B framed by dark charcoal #3D2D30, two short charcoal horns, and a playful curved tail. Inherited from its frost parent: a bold collar of chunky faceted translucent glacier-blue ice crystals #6FD8FF around the neck and smooth glacier-blue ice dorsal spikes along the back. Signature hybrid synthesis: chunky sculpted solid snow-white stylized cloud puffs #EDF8FF resting cleanly on the shoulders and forming a fluffy sculpted steam-cloud plume at the tip of the tail. Big expressive amber-and-ice-blue glossy eyes with bright white highlights and a happy grin. Clean simplified vinyl collectible toy style, solid chunky volumes for 3D modeling, soft even studio lighting, no realistic smoke, no mist, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`vapeurix` — `NB3-A09-FRONT`, avec `NB3-A09-3Q` en référence)
```text
Using the exact same stylized 3D steam-dragon hybrid creature from the reference image, generate a strict orthographic straight-on front view showing the full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: ember-red bipedal body #E84A2F, glowing orange belly core #FF8A2B, symmetrical faceted glacier-blue ice crystal collar #6FD8FF around the neck, chunky sculpted solid white cloud puffs #EDF8FF on both shoulders, short arms held slightly outward in a neutral friendly pose, two short charcoal horns, and big cheerful eyes looking directly forward. Soft even studio lighting, clean smooth vinyl and ice finish, no wispy smoke or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`vapeurix` — `NB3-A09-SIDE`, avec `NB3-A09-3Q` en référence)
```text
Using the exact same stylized 3D steam-dragon hybrid creature from the reference image, generate a strict orthographic pure left side profile view facing left, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: compact bipedal ember-red lizard silhouette #E84A2F, orange belly core #FF8A2B, glacier-blue faceted ice crystal collar #6FD8FF and ice dorsal spikes along the spine, sculpted solid white steam-cloud shoulder puff #EDF8FF, and the curved ember tail ending in a chunky sculpted solid white steam-cloud plume. Soft even studio lighting, clean vinyl and ice finish, no wispy mist or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`vapeurix` — `NB3-A09-BACK`, avec `NB3-A09-3Q` en référence)
```text
Using the exact same stylized 3D steam-dragon hybrid creature from the reference image, generate a strict orthographic straight-on rear back view, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: smooth ember-red back #E84A2F lined with rounded glacier-blue ice dorsal spikes #6FD8FF, rear view of the faceted ice collar and symmetrical sculpted solid white cloud shoulder puffs #EDF8FF, short charcoal horns, and the curved tail tipped with a chunky solid white steam-cloud puff. Soft even studio lighting, clean vinyl and ice finish, no wispy mist or particles, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A10` — `sylvamp` (Sylvamp — Hybride T1 `flora_ether`, P1)
*Commentaire FR : Hybride T1 né de `brindille` + `lumelle`. **Traits hérités explicites** : de `brindille` -> corps en bulbe d'écorce chaleureuse `#8C5E3C`, deux grandes feuilles vertes en V `#4FBF67` et petites lianes arrondies ; de `lumelle` -> corolle-lanterne florale bioluminescente lavande-rose `#A66BFF`/`#FF8CE0`, deux croissants dorés `#FDE68A` et posture lévitante douce.*

#### Vue 3/4 Maître (`sylvamp` — `NB3-A10-3Q`)
```text
Stylized 3D collectible toy creature design of a magical floating forest-lantern hybrid monster combining traits of a forest bulb creature and an ether sprite, hovering gently above the ground line, front three-quarter view at 30 degrees angle, full body completely visible and centered with generous margin on a solid flat neutral light gray background #E8ECF0. Inherited from its forest parent: a chubby warm brown smooth bark bulb body #8C5E3C with cute rounded short vine tendrils beneath and two large thick vibrant green V-shaped sprout leaves #4FBF67 with lime tips #A3E65E crowning the top. Inherited from its ether parent: a glowing bell-shaped bioluminescent flower-lantern hood and scalloped skirt in ether-lavender #A66BFF and nebula-pink #FF8CE0 glowing softly from within, plus two chunky smooth golden crescent moons #FDE68A framing the leafy crown. Big serene glowing golden eyes with crisp white highlights and a gentle smile. Clean simplified vinyl toy proportions, solid sculptural shapes for 3D modeling, soft even studio lighting, no fireflies, no sparkles, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`sylvamp` — `NB3-A10-FRONT`, avec `NB3-A10-3Q` en référence)
```text
Using the exact same stylized 3D floating forest-lantern hybrid creature from the reference image, generate a strict orthographic straight-on front view showing the full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: warm brown smooth bark bulb center #8C5E3C, symmetrical glowing lavender-and-pink bell flower-lantern petals #A66BFF and #FF8CE0, two large symmetrical thick green V-shaped crown leaves #4FBF67, chunky golden crescents #FDE68A framing both sides, short rounded vine tendrils below, and serene glowing golden eyes facing directly forward. Soft even studio lighting, clean vinyl toy finish, no sparkles or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`sylvamp` — `NB3-A10-SIDE`, avec `NB3-A10-3Q` en référence)
```text
Using the exact same stylized 3D floating forest-lantern hybrid creature from the reference image, generate a strict orthographic pure left side profile view facing left, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: hovering bell-lantern silhouette combining the warm brown bark core #8C5E3C, glowing lavender-pink translucent flower hood #A66BFF and #FF8CE0, thick green crown leaf #4FBF67 angled cleanly upward, golden crescent ornament #FDE68A, and soft rounded vine tendrils hanging neatly underneath. Soft even studio lighting, clean vinyl toy finish, no sparkles or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`sylvamp` — `NB3-A10-BACK`, avec `NB3-A10-3Q` en référence)
```text
Using the exact same stylized 3D floating forest-lantern hybrid creature from the reference image, generate a strict orthographic straight-on rear back view, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: glowing lavender-and-pink scalloped flower-lantern back petals #A66BFF and #FF8CE0 over the warm brown bark bulb #8C5E3C, symmetrical rear view of the two large thick green V-shaped leaves #4FBF67 and golden crescents #FDE68A, and neat rounded vine tendrils below. Soft even studio lighting, clean vinyl toy finish, no sparkles or particles, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A11` — `pyrotonnerre` (Pyrotonnerre — Hybride T2 `flora_ember_volt`, Conductrice, P2)
*Commentaire FR : Hybride royal T2 conducteur né de `pinflamme` + `voltine`. **Traits hérités explicites** : de `pinflamme` -> cuirasse d'écailles de bois-pomme de pin `#8C5E3C` fendues de braise `#E84A2F`, collerette de feuilles rousses-dorées ignifugées et crinière de flammes sculptées `#FF8A2B` ; de `voltine` -> double paratonnerre monumental en cuivre-éclair `#D9843B`/`#FFE14D` avec sphères cyan `#3AD6FF`, anneaux conducteurs aux poignets et queue double-éclair enflammé.*

#### Vue 3/4 Maître (`pyrotonnerre` — `NB3-A11-3Q`)
```text
Stylized 3D collectible toy creature design of a majestic heroic tier-two hybrid monster combining a pinecone-flame creature and an electric fox, standing tall and proud bipedally on sturdy athletic legs, front three-quarter view at 30 degrees angle, full body completely visible and centered with generous margin on a solid flat neutral light gray background #E8ECF0. Inherited from its pinecone-flame parent: armored warm dark-bark pinecone-scaled torso #8C5E3C with glowing molten ember seams #E84A2F, a regal neck collar of broad fiery autumn-gold and bronze leaves #D9843B, and a bold sculpted solid flame mane #FF8A2B to #FFD447 framing the head. Inherited from its electric parent: two monumental metallic copper-and-volt-yellow lightning-rod antennae #D9843B and #FFE14D tipped with glowing cyan conductive spheres #3AD6FF rising prominently through the flame mane, sleek copper-and-cyan conductive wrist rings, dark slate-blue athletic claws #2A3347, and a striking solid sculpted double-bolt tail blending volt yellow #FFE14D with orange flame #FF8A2B. Expressive noble face with luminous cyan-gold eyes and a confident warm expression. Clean high-craft vinyl collectible figurine aesthetic, solid bold sculptural forms for 3D modeling, soft even studio lighting, no realistic fire, no loose sparks, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`pyrotonnerre` — `NB3-A11-FRONT`, avec `NB3-A11-3Q` en référence)
```text
Using the exact same stylized 3D majestic pinecone-flame-lightning tier-two hybrid creature from the reference image, generate a strict orthographic straight-on front view showing the full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: pinecone-scaled bark chest #8C5E3C with ember seams #E84A2F, broad autumn-gold leaf collar #D9843B, symmetrical sculpted solid flame mane #FF8A2B to #FFD447, monumental twin copper-and-yellow lightning-rod antennae with cyan spheres #3AD6FF rising cleanly from the crown, athletic arms with copper-cyan wrist rings held slightly outward in a proud neutral pose, sturdy legs, and noble glowing eyes looking directly forward. Soft even studio lighting, clean vinyl and brushed metal finish, no loose sparks or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`pyrotonnerre` — `NB3-A11-SIDE`, avec `NB3-A11-3Q` en référence)
```text
Using the exact same stylized 3D majestic pinecone-flame-lightning tier-two hybrid creature from the reference image, generate a strict orthographic pure left side profile view facing left, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: proud tall bipedal stance, pinecone-scaled bark torso #8C5E3C, autumn-gold leaf collar, sculpted solid flame mane swept cleanly backward, tall copper-and-yellow lightning-rod antenna with cyan tip sphere #3AD6FF, copper wrist ring, and the bold solid sculpted flame-and-lightning double-bolt tail extending dramatically behind. Soft even studio lighting, clean vinyl and metal finish, no loose sparks or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`pyrotonnerre` — `NB3-A11-BACK`, avec `NB3-A11-3Q` en référence)
```text
Using the exact same stylized 3D majestic pinecone-flame-lightning tier-two hybrid creature from the reference image, generate a strict orthographic straight-on rear back view, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: overlapping warm dark-bark pinecone armor scales #8C5E3C down the back with subtle ember glow #E84A2F, rear autumn-gold collar leaves #D9843B, sculpted solid flame mane, symmetrical twin monumental copper lightning-rod antennae topped with cyan spheres #3AD6FF, and the bold solid sculpted yellow-and-orange lightning-flame tail centered behind. Soft even studio lighting, clean vinyl and metal finish, no sparks or particles, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A12` — `astralys` (Astralys — Hybride T2 `ether_frost`, P2)
*Commentaire FR : Hybride céleste T2 né de `sylvamp` + `vapeurix`. **Traits hérités explicites** : de `sylvamp` -> lévitation gracieuse, couronne de pétales-voiles lavande `#A66BFF`, grand anneau astral doré `#FDE68A` et forme florale opalescente ; de `vapeurix` -> grandes ailes/collerette en cristaux de glace facettés `#6FD8FF`, cœur chaud de nébuleuse ambre-rose `#FF8CE0`/`#FFD447` et queue-comète en volutes givrées sculptées.*

#### Vue 3/4 Maître (`astralys` — `NB3-A12-3Q`)
```text
Stylized 3D collectible toy creature design of a majestic celestial tier-two hybrid monster combining a forest-lantern ether sprite and a frost-steam dragon, hovering gracefully above the ground line, front three-quarter view at 30 degrees angle, full body completely visible and centered with generous margin on a solid flat neutral light gray background #E8ECF0. Inherited from its flora-ether parent: a graceful pearlescent and astral-indigo hovering torso #F4EEFF to #3F2E78, a regal crown of glowing ether-lavender petal veils #A66BFF around the head, and a large smooth golden astral halo ring #FDE68A behind the upper back. Inherited from its frost-ember parent: grand symmetrical wings made of chunky faceted translucent glacier-blue ice crystals #6FD8FF, a warm glowing rose-and-gold nebula heart core #FF8CE0 and #FFD447 shining cleanly at the chest, and a sweeping solid sculpted icy-white and lavender comet-steam tail curving neatly below. Serene luminous golden eyes with crisp white highlights and a calm benevolent expression. Clean high-craft vinyl and translucent crystal collectible figurine aesthetic, solid chunky volumes for 3D modeling, soft even studio lighting, no stardust, no mist, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`astralys` — `NB3-A12-FRONT`, avec `NB3-A12-3Q` en référence)
```text
Using the exact same stylized 3D majestic celestial frost-ether tier-two hybrid creature from the reference image, generate a strict orthographic straight-on front view showing the full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: graceful hovering pearl-and-indigo torso #F4EEFF to #3F2E78, glowing rose-gold chest nebula core #FF8CE0 and #FFD447, grand symmetrical faceted translucent glacier-blue ice crystal wings #6FD8FF spread cleanly to the sides, glowing lavender petal-veil crown #A66BFF, large smooth golden astral halo ring #FDE68A centered behind the shoulders, and serene luminous eyes looking directly forward. Soft even studio lighting, clean vinyl and crystal finish, no stardust or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`astralys` — `NB3-A12-SIDE`, avec `NB3-A12-3Q` en référence)
```text
Using the exact same stylized 3D majestic celestial frost-ether tier-two hybrid creature from the reference image, generate a strict orthographic pure left side profile view facing left, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: hovering celestial silhouette in pearl white #F4EEFF and astral indigo #3F2E78, lavender petal-veil crown #A66BFF, faceted glacier-blue crystal wing #6FD8FF angled gracefully backward, golden astral halo ring behind the upper back, and the sweeping solid sculpted icy-white and lavender comet-steam tail flowing smoothly behind and below. Soft even studio lighting, clean vinyl and crystal finish, no mist or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`astralys` — `NB3-A12-BACK`, avec `NB3-A12-3Q` en référence)
```text
Using the exact same stylized 3D majestic celestial frost-ether tier-two hybrid creature from the reference image, generate a strict orthographic straight-on rear back view, full body centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions and hybrid traits: smooth astral indigo and lavender back #3F2E78 and #A66BFF, large smooth golden astral halo ring #FDE68A centered across the upper back, grand symmetrical rear view of the faceted translucent glacier-blue crystal wings #6FD8FF, lavender petal crown, and the solid sculpted icy-white comet-steam tail flowing cleanly downward. Soft even studio lighting, clean vinyl and crystal finish, no stardust or particles, no harsh shadows, no text, no cropped parts.
```

---

## A.2 Les 3 Œufs (`egg_meadow`, `egg_storm`, `egg_abyss`)

---

### `NB3-A13` — `egg_meadow` (Œuf de Clairière — Flore / Braise, P0 Pilote)
*Commentaire FR : Œuf de base contenant `brindille` (50 %) et `braison` (50 %). Coquille crème `#F2EAD3`, base enveloppée de feuilles vertes sculptées `#4FBF67`, veinures chaudes orange braise `#FF8A2B` vers le sommet et petite pousse-feuille au faîte.*

#### Vue 3/4 Maître (`egg_meadow` — `NB3-A13-3Q`)
```text
Stylized 3D collectible game prop of a charming oversized monster egg blending forest and ember themes, front three-quarter view at 30 degrees angle, whole object centered with generous margin on a solid flat neutral light gray background #E8ECF0. Smooth rounded cream eggshell #F2EAD3 cradled at the bottom by chunky sculpted overlapping vibrant green leaves #4FBF67 and warm bark curls #8C5E3C, while the upper shell features bold smooth glowing orange-amber magma ribbon bands #FF8A2B curving upward toward a cute chunky sculpted green sprout leaf paired with a small solid orange flame curl at the very top. Clean simplified vinyl toy proportions, chunky sculpted relief suitable for 3D modeling, smooth satin finish, soft even studio lighting, no nest scenery, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`egg_meadow` — `NB3-A13-FRONT`, avec `NB3-A13-3Q` en référence)
```text
Using the exact same stylized 3D forest-and-ember monster egg from the reference image, generate a strict orthographic straight-on front view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact oval egg proportions, cream shell #F2EAD3, sculpted green leaf cup and warm bark curls #4FBF67 and #8C5E3C around the lower half, bold glowing orange-amber sculpted bands #FF8A2B on the upper shell, and the top green sprout and small solid flame curl. Soft even studio lighting, clean vinyl toy finish, no particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`egg_meadow` — `NB3-A13-SIDE`, avec `NB3-A13-3Q` en référence)
```text
Using the exact same stylized 3D forest-and-ember monster egg from the reference image, generate a strict orthographic pure left side profile view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact oval silhouette, sculpted green base leaves #4FBF67, cream shell #F2EAD3, smooth orange-amber curved stripes #FF8A2B, and the top green sprout and small solid orange curl clearly readable in profile. Soft even studio lighting, clean vinyl toy finish, no particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`egg_meadow` — `NB3-A13-BACK`, avec `NB3-A13-3Q` en référence)
```text
Using the exact same stylized 3D forest-and-ember monster egg from the reference image, generate a strict orthographic straight-on rear back view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact oval proportions, continuous green leaf base #4FBF67 and bark curls #8C5E3C wrapping cleanly around the rear, cream shell #F2EAD3 with smooth orange-amber ribbon bands #FF8A2B meeting seamlessly, and the rear silhouette of the top sprout. Soft even studio lighting, clean vinyl toy finish, no particles, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A14` — `egg_storm` (Œuf d'Orage — Foudre / Givre, P1)
*Commentaire FR : Œuf déblocable contenant `voltine` (55 %) et `givreau` (45 %). Calotte supérieure ardoise-cyan `#2A3347`/`#3AD6FF` ceinturée d'un anneau cuivre conducteur et zigzags `#FFE14D`, base incrustée de cristaux de glace `#6FD8FF`.*

#### Vue 3/4 Maître (`egg_storm` — `NB3-A14-3Q`)
```text
Stylized 3D collectible game prop of an oversized monster egg blending lightning and frost themes, front three-quarter view at 30 degrees angle, whole object centered with generous margin on a solid flat neutral light gray background #E8ECF0. Smooth dark slate-blue upper shell #2A3347 decorated with bold raised volt-yellow zigzag stripes #FFE14D and a sleek central metallic copper conductive belt #D9843B with two tiny glowing cyan nodes #3AD6FF, while the lower half is snow-white #EDF8FF ringed with chunky faceted translucent glacier-blue ice crystals #6FD8FF. Clean simplified vinyl and metal collectible toy style, bold sculptural geometry for 3D modeling, soft even studio lighting, no sparks, no snowflakes, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`egg_storm` — `NB3-A14-FRONT`, avec `NB3-A14-3Q` en référence)
```text
Using the exact same stylized 3D storm-and-frost monster egg from the reference image, generate a strict orthographic straight-on front view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact oval egg proportions, dark slate-blue upper shell #2A3347 with raised volt-yellow zigzag motifs #FFE14D, metallic copper conductive belt #D9843B with cyan nodes #3AD6FF, snow-white lower shell #EDF8FF, and faceted glacier-blue base ice crystals #6FD8FF. Soft even studio lighting, clean stylized toy finish, no sparks or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`egg_storm` — `NB3-A14-SIDE`, avec `NB3-A14-3Q` en référence)
```text
Using the exact same stylized 3D storm-and-frost monster egg from the reference image, generate a strict orthographic pure left side profile view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact oval silhouette, symmetrical metallic copper conductive belt #D9843B wrapping horizontally around the center, raised yellow zigzag relief on the slate-blue top half, and chunky faceted glacier-blue ice crystals #6FD8FF framing the lower half. Soft even studio lighting, clean stylized toy finish, no sparks or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`egg_storm` — `NB3-A14-BACK`, avec `NB3-A14-3Q` en référence)
```text
Using the exact same stylized 3D storm-and-frost monster egg from the reference image, generate a strict orthographic straight-on rear back view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact oval proportions, continuous dark slate-blue upper shell #2A3347 with clean yellow zigzag stripes #FFE14D, unbroken copper conductive belt #D9843B around the equator, and symmetrical faceted glacier-blue ice crystals #6FD8FF around the snow-white base. Soft even studio lighting, clean stylized toy finish, no sparks or particles, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A15` — `egg_abyss` (Œuf de Nébuleuse — Minéral / Éther, P1)
*Commentaire FR : Œuf déblocable contenant `ferroc` (55 %) et `lumelle` (45 %). Coquille facettée basalte `#545B69` bordée de cuivre `#D47A3A`, fenêtre centrale lumineuse lavande-rose `#A66BFF`/`#FF8CE0` et fin anneau orbital doré `#FDE68A`.*

#### Vue 3/4 Maître (`egg_abyss` — `NB3-A15-3Q`)
```text
Stylized 3D collectible game prop of an oversized monster egg blending mineral basalt and cosmic ether themes, front three-quarter view at 30 degrees angle, whole object centered with generous margin on a solid flat neutral light gray background #E8ECF0. Faceted beveled basalt-gray stone outer shell #545B69 trimmed with polished copper ribs #D47A3A, opening cleanly around a smooth glowing ether-lavender and nebula-pink crystal core #A66BFF and #FF8CE0 visible through geometric windows, with a thick tilted golden orbital ring #FDE68A encircling the egg closely. Clean simplified vinyl, stone, and metal collectible style, chunky solid forms for 3D modeling, soft even studio lighting, no stardust, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`egg_abyss` — `NB3-A15-FRONT`, avec `NB3-A15-3Q` en référence)
```text
Using the exact same stylized 3D mineral-and-ether monster egg from the reference image, generate a strict orthographic straight-on front view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact oval faceted proportions, basalt-gray stone shell #545B69 with copper trim ribs #D47A3A, centered glowing lavender-pink crystal window #A66BFF and #FF8CE0, and the smooth tilted golden orbital ring #FDE68A around the egg. Soft even studio lighting, clean stylized finish, no stardust or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`egg_abyss` — `NB3-A15-SIDE`, avec `NB3-A15-3Q` en référence)
```text
Using the exact same stylized 3D mineral-and-ether monster egg from the reference image, generate a strict orthographic pure left side profile view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact faceted oval silhouette, basalt-gray plates #545B69, polished copper vertical ribs #D47A3A, glowing lavender-pink inner core slits, and the tilted golden orbital ring #FDE68A clearly visible in side profile. Soft even studio lighting, clean stylized finish, no stardust or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`egg_abyss` — `NB3-A15-BACK`, avec `NB3-A15-3Q` en référence)
```text
Using the exact same stylized 3D mineral-and-ether monster egg from the reference image, generate a strict orthographic straight-on rear back view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact faceted oval proportions, basalt-gray rear stone plates #545B69 bordered by symmetrical copper ribs #D47A3A, subtle lavender-pink glow between the rear seams #A66BFF, and the smooth golden orbital ring #FDE68A wrapping behind. Soft even studio lighting, clean stylized finish, no stardust or particles, no harsh shadows, no text, no cropped parts.
```

---

## A.3 Bâtiments, Terrain et Éléments Météo

---

### `NB3-A16` — `bldg_fusion_lab` (Laboratoire de fusion, P0 Pilote)
*Commentaire FR : Station ouverte de fusion sur le terrain du joueur (`14 × 10 × 10` studs). Deux plateformes circulaires gauche/droite (Parent A et Parent B) reliées par une arche scientifique blanche-acier `#F5F7FA`/`#4A5D75` convergeant vers un prisme-cœur central cyan-ambre `#3AD6FF`/`#FFAA33`.*

#### Vue 3/4 Maître (`bldg_fusion_lab` — `NB3-A16-3Q`)
```text
Stylized 3D game environment architecture of a friendly futuristic monster fusion laboratory station, front three-quarter view at 30 degrees angle, entire structure centered with generous margin on a solid flat neutral light gray background #E8ECF0. Wide clean rounded white-and-slate-blue laboratory platform #F5F7FA and #4A5D75 featuring two circular glowing fusion pads on the left and right sides, joined by two smooth sweeping metallic arch arms meeting above a central glass-and-copper synthesis core glowing softly cyan #3AD6FF and warm amber #FFAA33, with a small tidy control console podium at the front center. Chunky readable Roblox stylized toy-lab proportions, crisp chamfered edges, smooth satin plastic and brushed steel surfaces, no tiny text screens, no loose cables, no particles, no ground scenery, soft even studio lighting, no harsh shadows, no watermark.
```

#### Vue de Face (`bldg_fusion_lab` — `NB3-A16-FRONT`, avec `NB3-A16-3Q` en référence)
```text
Using the exact same stylized 3D monster fusion laboratory station from the reference image, generate a strict orthographic straight-on front view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact symmetry and proportions: wide white-and-slate platform #F5F7FA and #4A5D75, symmetrical left and right circular parent fusion pads, sweeping arch arms converging on the central glowing cyan-amber synthesis core #3AD6FF and #FFAA33, and the neat front control podium. Soft even studio lighting, clean stylized surfaces, no text, no particles, no harsh shadows, no cropped parts.
```

#### Vue de Profil (`bldg_fusion_lab` — `NB3-A16-SIDE`, avec `NB3-A16-3Q` en référence)
```text
Using the exact same stylized 3D monster fusion laboratory station from the reference image, generate a strict orthographic pure left side profile view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions: stepped white-and-slate base platform #F5F7FA and #4A5D75, left circular fusion pad profile, sweeping metallic arch profile rising to the central glowing cyan-amber core, and the small front control console protruding cleanly at the front edge. Soft even studio lighting, clean stylized surfaces, no text, no particles, no harsh shadows, no cropped parts.
```

#### Vue de Dos (`bldg_fusion_lab` — `NB3-A16-BACK`, avec `NB3-A16-3Q` en référence)
```text
Using the exact same stylized 3D monster fusion laboratory station from the reference image, generate a strict orthographic straight-on rear back view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact symmetry and proportions: clean curved white-and-slate rear casing #F5F7FA and #4A5D75 with sturdy copper cooling fins #D47A3A, rear of the two circular fusion pads, and the rear structural spine supporting the central glowing cyan-amber synthesis core. Soft even studio lighting, clean stylized surfaces, no text, no particles, no harsh shadows, no cropped parts.
```

---

### `NB3-A17` — `bldg_incubator_main` (Couveuse principale, P0 Pilote)
*Commentaire FR : Couveuse centrale du terrain (`5.0 × 6.2 × 5.0` studs) qui reçoit les œufs ET capte l'arc électrique conducteur pendant les orages. Socle blanc-acier, dôme transparent `#BCEBFF` ouvert/détachable et petit paratonnerre récepteur en cuivre au sommet.*

#### Vue 3/4 Maître (`bldg_incubator_main` — `NB3-A17-3Q`)
```text
Stylized 3D game environment prop of a cute high-tech monster egg incubator pod, front three-quarter view at 30 degrees angle, entire object centered with generous margin on a solid flat neutral light gray background #E8ECF0. Sturdy octagonal white-and-slate-blue pedestal base #F5F7FA and #4A5D75 with a warm cushioned egg cradle in the middle, enclosed by a clean crystal-clear pale-cyan glass dome #BCEBFF framed by three chunky slate-blue ribs, topped with a polished copper conductive receiver ring and finial #D9843B glowing softly cyan #3AD6FF to attract storm energy. Empty inside with no egg, clean simplified Roblox stylized toy-lab proportions, smooth satin surfaces, soft even studio lighting, no particles, no sparks, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`bldg_incubator_main` — `NB3-A17-FRONT`, avec `NB3-A17-3Q` en référence)
```text
Using the exact same stylized 3D monster egg incubator pod from the reference image, generate a strict orthographic straight-on front view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions: symmetrical octagonal white-and-slate base #F5F7FA and #4A5D75, front status light strip glowing cyan #3AD6FF, empty cushioned interior cradle visible through the clear pale-cyan glass dome #BCEBFF, chunky frame ribs, and top polished copper conductive receiver finial #D9843B. Soft even studio lighting, clean stylized finish, no egg inside, no particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`bldg_incubator_main` — `NB3-A17-SIDE`, avec `NB3-A17-3Q` en référence)
```text
Using the exact same stylized 3D monster egg incubator pod from the reference image, generate a strict orthographic pure left side profile view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact silhouette: sturdy octagonal white-and-slate pedestal #F5F7FA and #4A5D75, domed clear glass capsule #BCEBFF with chunky frame ribs, empty cushioned cradle visible inside, and the top copper conductive receiver finial #D9843B centered on the crown. Soft even studio lighting, clean stylized finish, no particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`bldg_incubator_main` — `NB3-A17-BACK`, avec `NB3-A17-3Q` en référence)
```text
Using the exact same stylized 3D monster egg incubator pod from the reference image, generate a strict orthographic straight-on rear back view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions: sturdy white-and-slate octagonal base #F5F7FA and #4A5D75 with a neat copper power conduit at the rear, rear structural rib supporting the pale-cyan glass dome #BCEBFF, and symmetrical top copper conductive receiver finial #D9843B. Soft even studio lighting, clean stylized finish, no particles, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A18` — `bldg_mutation_zone_2` (Zone de mutation 2 / Couveuse Bi-Climat post-Dc, P2)
*Commentaire FR : Déblocage majeur post-Dc (`dualMutationZone` / `dualClimateIncubator`). Couveuse avancée à double anneau concentrique (cuivre-orage + cristal-givre) et prisme supérieur violet astral `#A66BFF`, clairement plus prestigieuse que la couveuse principale.*

#### Vue 3/4 Maître (`bldg_mutation_zone_2` — `NB3-A18-3Q`)
```text
Stylized 3D game environment architecture of an advanced prestige dual-climate monster mutation incubator chamber, front three-quarter view at 30 degrees angle, entire structure centered with generous margin on a solid flat neutral light gray background #E8ECF0. Wide hexagonal dark slate-indigo and white marble-like base platform #3F2E78 and #F5F7FA supporting an open central crystal egg pedestal, framed by two chunky interlocking gyroscopic rings—one polished copper-and-volt-gold #D9843B and #FFE14D for storm energy, one translucent glacier-blue ice crystal #6FD8FF for blizzard energy—crowned by a floating faceted ether-lavender prism #A66BFF at the top. Empty pedestal center with no egg, chunky stylized collectible-lab proportions, crisp chamfered geometry, soft even studio lighting, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`bldg_mutation_zone_2` — `NB3-A18-FRONT`, avec `NB3-A18-3Q` en référence)
```text
Using the exact same stylized 3D prestige dual-climate mutation incubator from the reference image, generate a strict orthographic straight-on front view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact symmetry and proportions: hexagonal slate-indigo and white base #3F2E78 and #F5F7FA, empty central egg pedestal, twin interlocking copper-gold and glacier-blue gyroscopic rings, and top faceted ether-lavender prism #A66BFF. Soft even studio lighting, clean stylized surfaces, no particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`bldg_mutation_zone_2` — `NB3-A18-SIDE`, avec `NB3-A18-3Q` en référence)
```text
Using the exact same stylized 3D prestige dual-climate mutation incubator from the reference image, generate a strict orthographic pure left side profile view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact silhouette: stepped hexagonal base #3F2E78 and #F5F7FA, central open pedestal, angled copper-gold and glacier-blue interlocking rings, and top faceted lavender prism #A66BFF aligned vertically over the center. Soft even studio lighting, clean stylized surfaces, no particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`bldg_mutation_zone_2` — `NB3-A18-BACK`, avec `NB3-A18-3Q` en référence)
```text
Using the exact same stylized 3D prestige dual-climate mutation incubator from the reference image, generate a strict orthographic straight-on rear back view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions: clean rear hexagonal base #3F2E78 and #F5F7FA with symmetrical copper-and-crystal stabilizers, rear view of the two interlocking copper-gold and glacier-blue rings, and top faceted lavender prism #A66BFF. Soft even studio lighting, clean stylized surfaces, no particles, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A19` — `bldg_shop_kiosk` (Boutique d'œufs et d'améliorations, P1)
*Commentaire FR : Kiosque accueillant et coloré (`12 × 9 × 8` studs) présentant 3 niches d'exposition pour les 3 œufs, auvent rayé crème/vert-sarcelle et enseigne sculptée en forme d'œuf doré (sans texte écrit).*

#### Vue 3/4 Maître (`bldg_shop_kiosk` — `NB3-A19-3Q`)
```text
Stylized 3D game environment building of a cozy colorful monster egg shop kiosk, front three-quarter view at 30 degrees angle, entire structure centered with generous margin on a solid flat neutral light gray background #E8ECF0. Rounded warm wood and clean cream-white boutique booth #8C5E3C and #F5F7FA with a cheerful scalloped awning striped in soft teal-blue #3B6FA8 and warm gold #F5C542, wide front counter holding three neat circular velvet display cushions for eggs (empty cushions, no eggs), cozy lantern bulbs on the front posts, and a chunky sculpted golden egg emblem mounted on top of the roof with zero text. Stylized Roblox toy-village architecture, bold simplified shapes, smooth matte surfaces, soft even studio lighting, no characters, no particles, no ground grass, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`bldg_shop_kiosk` — `NB3-A19-FRONT`, avec `NB3-A19-3Q` en référence)
```text
Using the exact same stylized 3D monster egg shop kiosk from the reference image, generate a strict orthographic straight-on front view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact symmetry and proportions: warm wood and cream-white booth #8C5E3C and #F5F7FA, wide front counter with three symmetrical empty circular display cushions, teal-and-gold scalloped striped awning, warm lantern bulbs, and the sculpted golden egg roof emblem with no text. Soft even studio lighting, clean stylized finish, no particles, no harsh shadows, no cropped parts.
```

#### Vue de Profil (`bldg_shop_kiosk` — `NB3-A19-SIDE`, avec `NB3-A19-3Q` en référence)
```text
Using the exact same stylized 3D monster egg shop kiosk from the reference image, generate a strict orthographic pure left side profile view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions: rounded wooden and cream side wall with a small decorative display shelf, protruding scalloped teal-and-gold awning over the front counter, roof slope, and side profile of the top golden egg emblem. Soft even studio lighting, clean stylized finish, no text, no particles, no harsh shadows, no cropped parts.
```

#### Vue de Dos (`bldg_shop_kiosk` — `NB3-A19-BACK`, avec `NB3-A19-3Q` en référence)
```text
Using the exact same stylized 3D monster egg shop kiosk from the reference image, generate a strict orthographic straight-on rear back view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact proportions: clean rounded cream-white and warm wood rear wall #F5F7FA and #8C5E3C with a tidy wooden back door and small round window, neat shingle roof back, and rear silhouette of the sculpted golden egg roof emblem. Soft even studio lighting, clean stylized finish, no text, no particles, no harsh shadows, no cropped parts.
```

---

### `NB3-A20` — `env_player_plot` (Plateforme de terrain joueur, P0 Pilote)
*Commentaire FR : Îlot-clairière modulaire (`48 × 2 × 48` studs) où le joueur dispose jusqu'à 12 socles autour de la couveuse centrale et du laboratoire. Bordure en pierre claire `#DCE3EC`, herbe douce `#68C76E`, dalles de chemin crème `#EEF2F7` — zéro encombrement vertical pour ne jamais bloquer la caméra.*

#### Vue 3/4 Maître (`env_player_plot` — `NB3-A20-3Q`)
```text
Stylized 3D game environment asset of a clean square rounded-corner garden sanctuary island platform for collecting monsters, elevated front three-quarter view at 35 degrees angle, entire platform centered with generous margin on a solid flat neutral light gray background #E8ECF0. Flat bright meadow-green stylized grass top surface #68C76E bordered by chunky beveled light-gray stone curbing #DCE3EC and low decorative rounded wooden fence corner posts #8C5E3C, with neat recessed light cream stone pathway tiles #EEF2F7 forming a clear symmetrical courtyard leading to a central circular plaza and clean open meadow areas for creature pedestals. Completely empty of buildings or creatures, clean low-clutter Roblox stylized diorama platform, smooth matte colors, soft even studio lighting, no trees blocking view, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`env_player_plot` — `NB3-A20-FRONT`, avec `NB3-A20-3Q` en référence)
```text
Using the exact same stylized 3D garden sanctuary platform from the reference image, generate a strict orthographic straight-on front elevation view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact low-profile slab thickness, beveled light-gray stone border wall #DCE3EC, front entrance stone pathway step #EEF2F7, rounded wooden corner fence posts #8C5E3C, and flat green grass top edge #68C76E. Soft even studio lighting, clean stylized surfaces, no text, no particles, no harsh shadows, no cropped parts.
```

#### Vue de Profil (`env_player_plot` — `NB3-A20-SIDE`, avec `NB3-A20-3Q` en référence)
```text
Using the exact same stylized 3D garden sanctuary platform from the reference image, generate a strict orthographic pure left side profile elevation view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact low slab profile, beveled light-gray stone outer edge #DCE3EC, symmetrical wooden corner posts #8C5E3C, and flat green meadow top line #68C76E. Soft even studio lighting, clean stylized surfaces, no text, no particles, no harsh shadows, no cropped parts.
```

#### Vue de Dos (`env_player_plot` — `NB3-A20-BACK`, avec `NB3-A20-3Q` en référence)
```text
Using the exact same stylized 3D garden sanctuary platform from the reference image, generate a strict orthographic straight-on rear back elevation view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact low-profile slab thickness, beveled light-gray stone rear border #DCE3EC, rounded wooden corner posts #8C5E3C, and flat green grass top edge #68C76E matching the front proportions cleanly. Soft even studio lighting, clean stylized surfaces, no text, no particles, no harsh shadows, no cropped parts.
```

---

### `NB3-A21` — `env_creature_pedestal` (Socle de créature 1..12, P0 Pilote)
*Commentaire FR : Disque-socle plat (`4.6 × 0.6 × 4.6` studs) sur lequel chaque monstre posé se tient. Surface supérieure parfaitement plane, anneau lumineux périphérique modulable en jeu (neutre, sélectionné, conducteur actif).*

#### Vue 3/4 Maître (`env_creature_pedestal` — `NB3-A21-3Q`)
```text
Stylized 3D game prop of a sleek circular creature display pedestal pad, elevated front three-quarter view at 30 degrees angle, entire object centered with generous margin on a solid flat neutral light gray background #E8ECF0. Low chunky circular beveled light stone-cream disc #EEF2F7 ringed by a sturdy slate-blue metallic rim #4A5D75 with four tiny brushed copper anchor notches #D9843B evenly spaced at 90 degrees and a thin recessed glowing cyan status ring #3AD6FF inlaid around the flat circular top surface. Completely flat walkable top center, clean simplified Roblox stylized toy-lab finish, smooth satin surfaces, soft even studio lighting, no creature on top, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`env_creature_pedestal` — `NB3-A21-FRONT`, avec `NB3-A21-3Q` en référence)
```text
Using the exact same stylized 3D circular creature pedestal pad from the reference image, generate a strict orthographic straight-on front view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact low cylindrical height, beveled stone-cream base #EEF2F7, slate-blue metallic side rim #4A5D75, copper notch detail #D9843B, and crisp flat top surface. Soft even studio lighting, clean stylized finish, no particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`env_creature_pedestal` — `NB3-A21-SIDE`, avec `NB3-A21-3Q` en référence)
```text
Using the exact same stylized 3D circular creature pedestal pad from the reference image, generate a strict orthographic pure left side profile view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact low symmetrical disc profile, slate-blue metallic rim #4A5D75, beveled cream base #EEF2F7, copper side notch #D9843B, and flat top plane. Soft even studio lighting, clean stylized finish, no particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`env_creature_pedestal` — `NB3-A21-BACK`, avec `NB3-A21-3Q` en référence)
```text
Using the exact same stylized 3D circular creature pedestal pad from the reference image, generate a strict orthographic straight-on rear back view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact radial symmetry matching the front view: low beveled stone-cream base #EEF2F7, slate-blue rim #4A5D75, copper anchor notch #D9843B, and flat top surface. Soft even studio lighting, clean stylized finish, no particles, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A22` — `prop_weather_beacon` (Balise météo locale Orage / Blizzard / Boréale, P1)
*Commentaire FR : Pilier-antenne scientifique (`3.6 × 7.5 × 3.6` studs) permettant d'activer un micro-orage (`storm`), un micro-blizzard (`blizzard`) ou une Tempête Boréale (`boreal`). Trois anneaux bobines en cuivre `#D9843B` entourant une sphère météo lumineuse cyan `#3AD6FF`.*

#### Vue 3/4 Maître (`prop_weather_beacon` — `NB3-A22-3Q`)
```text
Stylized 3D game environment prop of a friendly high-tech weather control beacon tower, front three-quarter view at 30 degrees angle, entire object centered with generous margin on a solid flat neutral light gray background #E8ECF0. Sturdy tripod white-and-slate-blue laboratory base #F5F7FA and #4A5D75 tapering up into a tall sleek column wrapped with three stacked thick metallic copper Tesla coil rings #D9843B, cradling a large smooth translucent glowing cyan-and-white weather orb #3AD6FF at the summit held by three curved white prongs. Clean simplified Roblox stylized toy-lab proportions, solid bold volumes for 3D modeling, smooth satin plastic and brushed copper finish, soft even studio lighting, no lightning bolts, no snow, no particles, no harsh shadows, no text, no watermark.
```

#### Vue de Face (`prop_weather_beacon` — `NB3-A22-FRONT`, avec `NB3-A22-3Q` en référence)
```text
Using the exact same stylized 3D weather control beacon tower from the reference image, generate a strict orthographic straight-on front view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact tall proportions, sturdy white-and-slate tripod base #F5F7FA and #4A5D75, three symmetrical stacked copper coil rings #D9843B along the mast, curved white prongs, and the large smooth glowing cyan weather orb #3AD6FF centered at the top. Soft even studio lighting, clean stylized finish, no lightning or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Profil (`prop_weather_beacon` — `NB3-A22-SIDE`, avec `NB3-A22-3Q` en référence)
```text
Using the exact same stylized 3D weather control beacon tower from the reference image, generate a strict orthographic pure left side profile view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact tall vertical silhouette, white-and-slate base leg stance #F5F7FA and #4A5D75, three evenly spaced metallic copper coil rings #D9843B, curved prongs, and top glowing cyan weather orb #3AD6FF. Soft even studio lighting, clean stylized finish, no lightning or particles, no harsh shadows, no text, no cropped parts.
```

#### Vue de Dos (`prop_weather_beacon` — `NB3-A22-BACK`, avec `NB3-A22-3Q` en référence)
```text
Using the exact same stylized 3D weather control beacon tower from the reference image, generate a strict orthographic straight-on rear back view centered with generous margin on a solid flat neutral light gray background #E8ECF0. Preserve exact radial symmetry: white-and-slate tripod base #F5F7FA and #4A5D75, vertical column with three stacked copper coil rings #D9843B, curved prongs, and top smooth glowing cyan weather orb #3AD6FF. Soft even studio lighting, clean stylized finish, no lightning or particles, no harsh shadows, no text, no cropped parts.
```

---

### `NB3-A23` — Référence visuelle VFX : Arc électrique conducteur & Ambiances Météo (Guide pour `WorldFXController.luau`, P1)
*Commentaire FR : Cette image est une **référence visuelle de direction VFX** pour calibrer les `Beam`, anneaux au sol et éclairages dans Roblox Studio (ne pas envoyer dans Meshy). Elle montre précisément la lecture du couloir électrisé (rayon 12 studs) reliant deux créatures conductrices autour de la couveuse pendant un orage.*

#### Référence VFX Arc Conducteur & Orage (`NB3-A23-VFX`)
```text
Stylized 3D Roblox game VFX concept reference sheet on a clean dark slate storm background #2C3E5A showing a clear readable conductive lightning arc setup from an elevated three-quarter gameplay camera angle. Two stylized glowing copper-and-cyan conductive terminal posts spaced apart emit a crisp bright stylized electric energy beam—pure white inner core #FFFFFF, vibrant electric cyan outer ribbon #3AD6FF, and sharp volt-yellow spark arcs #FFE14D—spanning cleanly between them over a central glass egg incubator pod. On the ground beneath the arc midpoint, a crisp translucent glowing cyan circular energy zone ring highlights the electrified hatching corridor around the incubator, making the spatial mechanic instantly readable at a glance on mobile screens. Clean vibrant stylized game VFX aesthetic, uncluttered, high readability, no photorealistic smoke, no text, no UI labels, no watermark.
```

---

# PARTIE B — Références Mutations (Avant/Après) et Tailles

> **Rappel important** : Ces images servent de **références de lookdev / shaders / accessoires Roblox** (ne pas les envoyer en génération de mesh complet). Attachez toujours la vue 3/4 approuvée de la créature témoin **`pinflamme` (`NB3-A03-3Q`)** comme référence principale afin de comparer exactement le même individu avant et après mutation.

---

### `NB3-B01` — Avant/Après Mutation `Golden` (Doré `★`, `#F5C542`)
*Commentaire FR : Sur `pinflamme`, la surface principale passe en or satiné `#F5C542`, les feuilles en bronze-or chaleureux `#C4A73B`, les yeux restent 100 % lisibles et une petite couronne-étoile dorée flotte au-dessus du crâne.*

```text
Side-by-side before-and-after stylized 3D game lookdev comparison on a clean solid neutral light gray background #E8ECF0, using the exact same pinecone-flame hybrid creature from the reference image in identical front three-quarter standing pose. On the left side: the original normal creature with warm brown pinecone wood scales #8C5E3C, vibrant green leaf collar #4FBF67, and orange-yellow sculpted flames. On the right side: the exact same creature transformed by the Golden mutation—its pinecone bark body rendered in luminous satin metallic gold #F5C542 with warm burnished bronze-gold collar leaves #C4A73B, radiant pale-gold sculpted flames #FFF2B2, a small floating stylized five-point golden star crown hovering just above the head, and a few crisp golden star glints around it, while keeping its original dark glossy eyes with bright white highlights completely clear and unaltered. Identical silhouette and proportions on both sides, soft studio lighting, no text, no labels, no arrows, no watermark.
```

---

### `NB3-B02` — Avant/Après Mutation `Frozen` (Givré `❄`, `#6FD8FF`)
*Commentaire FR : Sur `pinflamme`, les extrémités se cristallisent en bleu glacier translucide `#6FD8FF` et blanc givre `#EDF8FF`, des grappes de cristaux se fixent aux épaules basses et au pied (`RootAttachment`), sans jamais masquer le visage.*

```text
Side-by-side before-and-after stylized 3D game lookdev comparison on a clean solid neutral light gray background #E8ECF0, using the exact same pinecone-flame hybrid creature from the reference image in identical front three-quarter standing pose. On the left side: the original normal creature with warm brown pinecone wood scales #8C5E3C, vibrant green leaf collar #4FBF67, and orange-yellow sculpted flames. On the right side: the exact same creature transformed by the Frozen mutation—its pinecone scales frosted in translucent glacier blue #6FD8FF and crisp snow white #EDF8FF, its flame plume crystallized into shiny translucent pale-cyan ice spires, chunky faceted translucent glacier-blue ice crystal clusters attached neatly around its lower shoulders and around its feet, and subtle tiny ice sparkles, while keeping its expressive dark glossy eyes with white highlights completely clear and readable. Identical silhouette and proportions on both sides, soft studio lighting, no text, no labels, no arrows, no watermark.
```

---

### `NB3-B03` — Avant/Après Mutation `Electric` (Électrique `⚡`, `#FFE14D`)
*Commentaire FR : Sur `pinflamme`, la palette d'espèce reste lisible mais s'illumine d'un contour jaune volt `#FFE14D` et de petits arcs électriques cyan-jaune `#3AD6FF`/`#FFE14D` crépitant entre deux mini-bobines latérales.*

```text
Side-by-side before-and-after stylized 3D game lookdev comparison on a clean solid neutral light gray background #E8ECF0, using the exact same pinecone-flame hybrid creature from the reference image in identical front three-quarter standing pose. On the left side: the original normal creature with warm brown pinecone wood scales #8C5E3C, vibrant green leaf collar #4FBF67, and orange-yellow sculpted flames. On the right side: the exact same creature transformed by the Electric mutation—retaining its recognizable pinecone-flame species colors while gaining a crisp glowing volt-yellow rim highlight #FFE14D along its silhouette, two compact glowing copper-and-cyan electric arc nodes flanking the temples, and clean stylized bright yellow-and-cyan zigzag lightning ribbons #FFE14D and #3AD6FF crackling cleanly around the shoulders and flame crest without obscuring the face or eyes. Identical silhouette and proportions on both sides, soft studio lighting, no text, no labels, no arrows, no watermark.
```

---

### `NB3-B04` — Avant/Après Mutation `Galaxy` (Galaxie `✦`, `#A66BFF`)
*Commentaire FR : Sur `pinflamme`, le corps devient indigo cosmique constellé d'étoiles `#1C1638`/`#A66BFF`/`#FDE68A`, entouré d'un anneau orbital incliné portant 3 mini-étoiles (`BodyAttachment`).*

```text
Side-by-side before-and-after stylized 3D game lookdev comparison on a clean solid neutral light gray background #E8ECF0, using the exact same pinecone-flame hybrid creature from the reference image in identical front three-quarter standing pose. On the left side: the original normal creature with warm brown pinecone wood scales #8C5E3C, vibrant green leaf collar #4FBF67, and orange-yellow sculpted flames. On the right side: the exact same creature transformed by the Galaxy mutation—its pinecone body coated in deep cosmic indigo #1C1638 and glowing ether-lavender #A66BFF patterned with crisp golden-white star constellations #FDE68A, nebula-pink glowing flame tips #FF8CE0, a sleek tilted glowing lavender orbital ring carrying three tiny golden stars revolving cleanly around the torso, and luminous bright golden-white eyes that remain highly readable against the dark cosmic finish. Identical silhouette and proportions on both sides, soft studio lighting, no text, no labels, no arrows, no watermark.
```

---

### `NB3-B05` — Avant/Après Mutation `Void` (Néant `◉`, `#522B7A`)
*Commentaire FR : Sur `pinflamme`, le corps passe en obsidienne-velours sombre `#180D2B` découpé par un contour violet néon `#D98CFF` haute lisibilité, surmonté d'une auréole-éclipse sombre derrière la tête, tandis que les yeux passent en blanc-or lumineux pour ne jamais se perdre.*

```text
Side-by-side before-and-after stylized 3D game lookdev comparison on a clean solid neutral light gray background #E8ECF0, using the exact same pinecone-flame hybrid creature from the reference image in identical front three-quarter standing pose. On the left side: the original normal creature with warm brown pinecone wood scales #8C5E3C, vibrant green leaf collar #4FBF67, and orange-yellow sculpted flames. On the right side: the exact same creature transformed by the Void mutation—its entire pinecone body rendered in deep velvety obsidian purple-black #180D2B outlined cleanly by a crisp luminous neon-violet rim aura #D98CFF and deep void purple glow #522B7A along the scale grooves, a dark eclipse disc ringed in bright violet hovering cleanly behind the head, and high-contrast glowing pale-gold luminous eyes #FFF2B2 ensuring the face and silhouette remain unmistakably clear. Identical silhouette and proportions on both sides, soft studio lighting, no text, no labels, no arrows, no watermark.
```

---

### `NB3-B06` — Référence des 3 Tailles (`Tiny`, `Normal`, `Titanic`) avec Silhouette Avatar R15
*Commentaire FR : Planche d'échelle exacte alignée sur `CONTRACTS.md` : de gauche à droite, un avatar Roblox R15 neutre de référence (`5.5` studs), puis `pinflamme` en `Tiny` (`0.72` -> `~3.0` studs), `Normal` (`1.00` -> `4.2` studs) et `Titanic` (`1.55` -> `6.5` studs), tous posés sur la même ligne de sol.*

```text
Stylized 3D game scale comparison lineup standing side by side on a single flat horizontal ground line against a solid flat neutral light gray background #E8ECF0, straight-on orthographic front view with generous margin. From left to right: first, a clean blank neutral gray Roblox R15 blocky humanoid avatar silhouette of height 5.5 units for scale reference; second, the exact stylized pinecone-flame hybrid creature from the reference image scaled down to Tiny size at 0.72 scale (roughly waist height on the avatar, adorable compact proportion); third, the exact same creature at Normal 1.00 scale (reaching chest-to-shoulder height on the avatar); fourth, the exact same creature scaled up to Titanic 1.55 scale (towering clearly above the avatar head with impressive heroic presence). All three creatures share the exact same mesh proportions, colors, and neutral friendly standing pose, differing strictly in uniform scale. Soft even studio lighting, no harsh shadows, no ruler lines, no text, no labels, no watermark.
```

---

# PARTIE C — Icônes UI (64×64) et Illustrations Promotionnelles

> **Rappel important** : Les icônes UI ci-dessous sont optimisées pour rester **instantanément lisibles réduites à `64×64` pixels** sur téléphone (gros bustes centrés, fort contraste silhouette/fond, aplats nets). Elles sont totalement séparées des références 3D de la Partie A.

## C.1 Icônes des 12 Espèces (`NB3-C01` à `NB3-C12`)

### `NB3-C01` — Icône UI `brindille` (P0)
```text
Clean stylized 3D game UI portrait icon of a cute small forest bulb monster with warm brown bark face #8C5E3C, big glossy dark eyes with white highlights, happy smile, and two bold vibrant green V-shaped sprout leaves #4FBF67 on its head. Tight centered head-and-shoulders bust composition filling 80 percent of the square frame, thick crisp silhouette readable at 64x64 pixels, soft clean pastel mint-cream radial backdrop #EAF7EC, vibrant toy-collectible shading, zero text, zero frame border, zero watermark.
```

### `NB3-C02` — Icône UI `braison` (P0)
```text
Clean stylized 3D game UI portrait icon of a playful small ember-red lizard imp monster #E84A2F with big bright amber-gold eyes #FFD447, mischievous smile, two tiny dark charcoal horns #3D2D30, and a bold sculpted solid orange-yellow flame crest #FF8A2B on top of its head. Tight centered head-and-shoulders bust composition filling 80 percent of the square frame, crisp readable silhouette at 64x64 pixels, soft warm peach-cream radial backdrop #FFF0E6, vibrant toy-collectible shading, zero text, zero border, zero watermark.
```

### `NB3-C03` — Icône UI `pinflamme` (P0)
```text
Clean stylized 3D game UI portrait icon of a friendly pinecone-flame hybrid monster featuring chunky warm brown pinecone wood cheeks #8C5E3C with subtle glowing ember grooves #E84A2F, a bold collar of vibrant green leaves #4FBF67, expressive glossy eyes, and a bright sculpted solid orange-yellow flame plume #FF8A2B to #FFD447 crowning its head. Tight centered bust composition filling 80 percent of the square frame, ultra-readable silhouette at 64x64 pixels, soft warm cream-amber radial backdrop #FBF3E4, zero text, zero border, zero watermark.
```

### `NB3-C04` — Icône UI `voltine` (P1)
```text
Clean stylized 3D game UI portrait icon of an alert electric fox-jerboa monster with bright volt-yellow face #FFE14D, expressive cyan-highlighted eyes, copper collar accent, and two prominent V-shaped metallic copper lightning-rod antennae ears #D9843B tipped with glowing cyan spheres #3AD6FF. Tight centered bust composition filling 80 percent of the square frame, instantly recognizable silhouette at 64x64 pixels, soft cool sky-slate radial backdrop #E4F2FC, zero text, zero border, zero watermark.
```

### `NB3-C05` — Icône UI `givreau` (P1)
```text
Clean stylized 3D game UI portrait icon of an adorable snow-white frost bear-penguin monster #EDF8FF with round snow ears, glossy navy-blue eyes #1B2A4A, gentle smile, and a bold collar of faceted translucent glacier-blue ice crystals #6FD8FF framing its cheeks. Tight centered bust composition filling 80 percent of the square frame, bold readable silhouette at 64x64 pixels, soft cool ice-indigo radial backdrop #DFEFFC, zero text, zero border, zero watermark.
```

### `NB3-C06` — Icône UI `ferroc` (P1)
```text
Clean stylized 3D game UI portrait icon of a stout friendly basalt-gray rock battery-golem monster #545B69 with beveled slate brow #8690A2, warm glowing pyrite-gold eyes #E8B84B, glimpse of an amber hexagonal chest core #FF9F38, and two bold vertical polished copper terminal rods #D47A3A rising from its shoulders. Tight centered bust composition filling 80 percent of the square frame, crisp readable silhouette at 64x64 pixels, soft warm sand-gray radial backdrop #EFECE8, zero text, zero border, zero watermark.
```

### `NB3-C07` — Icône UI `lumelle` (P1)
```text
Clean stylized 3D game UI portrait icon of a serene floating ether sprite monster with pearlescent white-to-lavender face #F4EEFF and #A66BFF, luminous golden starry eyes #FDE68A, nebula-pink curved veil shoulders #FF8CE0, and two smooth golden crescent moons framing its head. Tight centered bust composition filling 80 percent of the square frame, bold readable silhouette at 64x64 pixels, soft pastel lavender-indigo radial backdrop #ECE6FA, zero text, zero border, zero watermark.
```

### `NB3-C08` — Icône UI `foudroche` (P1)
```text
Clean stylized 3D game UI portrait icon of a powerful friendly thunder-stone golem hybrid monster with chamfered basalt-gray armored head #545B69, glowing cyan energy eyes and chest seam #3AD6FF, polished copper accents #D47A3A, and twin bold copper-and-volt-yellow zigzag lightning-rod antennae rising behind its shoulders. Tight centered bust composition filling 80 percent of the square frame, crisp readable silhouette at 64x64 pixels, soft cool steel-blue radial backdrop #E2EDF7, zero text, zero border, zero watermark.
```

### `NB3-C09` — Icône UI `vapeurix` (P1)
```text
Clean stylized 3D game UI portrait icon of a cheerful steam-dragon hybrid monster with ember-red face #E84A2F, two short dark charcoal horns, bright amber-and-ice eyes, a collar of faceted glacier-blue ice crystals #6FD8FF, and chunky sculpted white steam-cloud puffs #EDF8FF resting on both shoulders. Tight centered bust composition filling 80 percent of the square frame, high-contrast silhouette at 64x64 pixels, soft pastel ice-peach radial backdrop #EDF3F8, zero text, zero border, zero watermark.
```

### `NB3-C10` — Icône UI `sylvamp` (P1)
```text
Clean stylized 3D game UI portrait icon of a magical forest-lantern hybrid monster with warm brown bark face #8C5E3C, luminous golden eyes, glowing lavender-and-pink bell flower petals #A66BFF and #FF8CE0 framing its head, two large vibrant green V-shaped sprout leaves #4FBF67 on top, and tiny golden crescents #FDE68A. Tight centered bust composition filling 80 percent of the square frame, bold readable silhouette at 64x64 pixels, soft mint-lavender radial backdrop #EDE8FA, zero text, zero border, zero watermark.
```

### `NB3-C11` — Icône UI `pyrotonnerre` (P2)
```text
Clean stylized 3D game UI portrait icon of a majestic heroic tier-two hybrid monster with dark bark pinecone-armored brow #8C5E3C, glowing cyan-gold eyes, sculpted fiery orange-yellow flame mane #FF8A2B, fiery autumn-gold leaf collar, and two prominent metallic copper-and-yellow lightning-rod antennae tipped with cyan spheres #3AD6FF. Tight centered bust composition filling 80 percent of the square frame, regal bold silhouette at 64x64 pixels, rich warm navy-amber radial backdrop #2A3550, zero text, zero border, zero watermark.
```

### `NB3-C12` — Icône UI `astralys` (P2)
```text
Clean stylized 3D game UI portrait icon of a majestic celestial tier-two hybrid monster with serene pearlescent face #F4EEFF, glowing golden eyes, ether-lavender petal-veil crown #A66BFF, large golden astral halo behind its head #FDE68A, and faceted translucent glacier-blue ice crystal wing tips #6FD8FF framing the sides. Tight centered bust composition filling 80 percent of the square frame, regal crisp silhouette at 64x64 pixels, rich deep astral-indigo radial backdrop #241F4A, zero text, zero border, zero watermark.
```

---

## C.2 Icônes des 3 Œufs (`NB3-C13` à `NB3-C15`)

### `NB3-C13` — Icône UI `egg_meadow` (P0)
```text
Clean stylized 3D game UI icon of a plump collectible forest-and-ember monster egg centered on a solid soft light neutral backdrop #F2F5F8. Cream eggshell #F2EAD3 cradled in chunky vibrant green leaves #4FBF67 at the bottom, warm orange-amber magma ribbon stripes #FF8A2B on top, and a cute green leaf sprout at the peak. Bold simplified silhouette filling 78 percent of the square frame, instantly readable at 64x64 pixels, glossy vinyl toy shading, zero text, zero shadow clutter, zero watermark.
```

### `NB3-C14` — Icône UI `egg_storm` (P1)
```text
Clean stylized 3D game UI icon of a plump collectible storm-and-frost monster egg centered on a solid soft light neutral backdrop #F2F5F8. Dark slate-blue upper shell #2A3347 with bright volt-yellow zigzag stripes #FFE14D, central metallic copper belt #D9843B with cyan node #3AD6FF, and chunky translucent glacier-blue ice crystals #6FD8FF ringing the snow-white base. Bold readable silhouette filling 78 percent of the square frame at 64x64 pixels, zero text, zero watermark.
```

### `NB3-C15` — Icône UI `egg_abyss` (P1)
```text
Clean stylized 3D game UI icon of a plump collectible mineral-and-ether monster egg centered on a solid soft light neutral backdrop #F2F5F8. Faceted basalt-gray shell #545B69 with polished copper trim ribs #D47A3A, glowing ether-lavender and nebula-pink crystal core window #A66BFF and #FF8CE0, encircled by a smooth tilted golden orbital ring #FDE68A. Bold readable silhouette filling 78 percent of the square frame at 64x64 pixels, zero text, zero watermark.
```

---

## C.3 Badges UI des 5 Mutations, 3 Tailles et 4 Icônes HUD (`NB3-C16` à `NB3-C27`)

### `NB3-C16` — Badge UI Mutation `Golden` (`★` `#F5C542`, P1)
```text
Clean stylized 3D glossy game UI badge icon of a bold chunky five-pointed metallic golden star #F5C542 with crisp bright pale-gold beveled highlights #FFF2B2, centered with clean padding on a solid flat dark slate background #1F2636 for easy transparency extraction. Simple iconic geometric shape instantly readable at 32x32 and 64x64 pixels, smooth toy-game specular polish, zero text, zero background clutter, zero watermark.
```

### `NB3-C17` — Badge UI Mutation `Frozen` (`❄` `#6FD8FF`, P1)
```text
Clean stylized 3D glossy game UI badge icon of a bold chunky six-pointed translucent glacier-blue crystal snowflake #6FD8FF with crisp snow-white beveled edges #EDF8FF, centered with clean padding on a solid flat dark slate background #1F2636. Simple thick geometric arms instantly readable at 32x32 and 64x64 pixels, glossy ice finish, zero text, zero watermark.
```

### `NB3-C18` — Badge UI Mutation `Electric` (`⚡` `#FFE14D`, P1)
```text
Clean stylized 3D glossy game UI badge icon of a bold chunky jagged lightning bolt in bright volt yellow #FFE14D with a crisp electric cyan glowing core edge #3AD6FF, centered with clean padding on a solid flat dark slate background #1F2636. Simple iconic silhouette instantly readable at 32x32 and 64x64 pixels, smooth beveled game icon shading, zero text, zero watermark.
```

### `NB3-C19` — Badge UI Mutation `Galaxy` (`✦` `#A66BFF`, P2)
```text
Clean stylized 3D glossy game UI badge icon of a bold four-pointed cosmic sparkle star in glowing ether lavender #A66BFF surrounded by a crisp tilted golden orbital ring #FDE68A and two tiny dots, centered with clean padding on a solid flat dark slate background #1F2636. Thick readable silhouette at 32x32 and 64x64 pixels, smooth jewel-like polish, zero text, zero watermark.
```

### `NB3-C20` — Badge UI Mutation `Void` (`◉` `#522B7A`, P2)
```text
Clean stylized 3D glossy game UI badge icon of a bold dark obsidian eclipse orb #140B24 surrounded by a sharp luminous neon-violet corona ring #A66BFF and deep void purple outer bevel #522B7A, centered with clean padding on a solid flat dark slate background #1F2636. High-contrast unmistakable silhouette at 32x32 and 64x64 pixels, zero text, zero watermark.
```

### `NB3-C21` — Badge UI Taille `Tiny` (P1)
```text
Clean stylized 3D game UI icon representing compact Tiny scale: a cute chunky stylized mint-green paw-or-gem emblem #4FBF67 framed by four small neat inward-pointing white chevron accents, centered on a solid flat dark slate background #1F2636. Simple bold graphic silhouette readable at 48x48 pixels, glossy vinyl UI finish, zero text, zero numbers, zero watermark.
```

### `NB3-C22` — Badge UI Taille `Normal` (P1)
```text
Clean stylized 3D game UI icon representing balanced Normal scale: a crisp chunky sky-blue rounded diamond emblem #6FD8FF with clean white chamfered rim, centered on a solid flat dark slate background #1F2636. Simple bold graphic silhouette readable at 48x48 pixels, glossy vinyl UI finish, zero text, zero numbers, zero watermark.
```

### `NB3-C23` — Badge UI Taille `Titanic` (P1)
```text
Clean stylized 3D game UI icon representing massive Titanic scale: a bold chunky regal golden-amber crown-gem emblem #FF8A2B and #F5C542 framed by four bold outward-pointing bright gold expansion chevrons, centered on a solid flat dark slate background #1F2636. Unmistakable heroic silhouette readable at 48x48 pixels, glossy vinyl UI finish, zero text, zero numbers, zero watermark.
```

### `NB3-C24` — Icône HUD Monnaie `Pièces` (P0)
```text
Clean stylized 3D game HUD icon of a chunky glossy golden coin #F5C542 tilted slightly at a friendly 15-degree angle with a bold embossed paw-spark emblem in the center and crisp bright gold rim highlights #FFF2B2, centered with clean margin on a solid flat dark slate background #1F2636. Instantly readable at 48x48 pixels, smooth collectible toy-game finish, zero text, zero numbers, zero watermark.
```

### `NB3-C25` — Icône HUD `Laboratoire de fusion` (P0)
```text
Clean stylized 3D game HUD icon of two small colorful glowing flasks—one vibrant green #4FBF67 and one ember orange #FF8A2B—merging cleanly into a bright cyan-gold energy sparkle prism #3AD6FF in the center, centered on a solid flat dark slate background #1F2636. Chunky simplified silhouette readable at 64x64 pixels, smooth toy-lab shading, zero text, zero watermark.
```

### `NB3-C26` — Icône HUD Météo `Orage` (`storm`, P1)
```text
Clean stylized 3D game HUD icon of a plump dark slate-blue stylized storm cloud #3B4E6B with a bold bright volt-yellow and cyan lightning bolt #FFE14D and #3AD6FF striking cleanly underneath, centered on a solid flat dark slate background #1F2636. Thick simplified silhouette readable at 64x64 pixels, smooth toy-game shading, zero text, zero watermark.
```

### `NB3-C27` — Icône HUD Météo `Blizzard` (`blizzard`, P1)
```text
Clean stylized 3D game HUD icon of a plump snow-white and pale-blue stylized winter cloud #EDF8FF and #9FD8F0 with three chunky bright glacier-blue crystal snowflakes #6FD8FF falling cleanly beneath, centered on a solid flat dark slate background #1F2636. Thick simplified silhouette readable at 64x64 pixels, smooth toy-game shading, zero text, zero watermark.
```

---

## C.4 Illustrations Promotionnelles (`NB3-C28` et `NB3-C29`)

> **Usage** : Vignette Roblox, bannière de présentation et écran de chargement uniquement — jamais utilisées comme références de modélisation 3D.

### `NB3-C28` — Key Art 16:9 : Le Moment Signature (Orage + Arc entre Conducteurs, P2)
*Commentaire FR : Illustre exactement la mécanique signature du jeu : sous un ciel d'orage vibrant, `voltine` (renard électrique) et `ferroc` (golem cuivre) placés sur leurs socles créent un arc électrique éclatant cyan-or enveloppant la couveuse centrale où pulse un `egg_storm`, tandis qu'un `pinflamme` joyeux observe devant le laboratoire de fusion lumineux.*

```text
Vibrant high-craft stylized 3D Roblox game key art illustration in 16:9 widescreen composition depicting a joyful magical monster sanctuary during an exciting dramatic storm. On a lush stylized floating garden courtyard bordered in pale stone, two adorable conductive collectible toy monsters stand on glowing circular pedestals flanking a central glass egg incubator: on the left, a sleek bright yellow electric fox monster with tall copper lightning-rod ears tipped in cyan; on the right, a stout friendly basalt rock golem monster with twin polished copper shoulder battery rods and an amber chest core. A dazzling, crisp stylized electric energy arc—pure white core, glowing electric cyan ribbons, and volt-yellow sparks—bridges dynamically between the two monsters' copper rods, bathing the central glass incubator pod and the striped storm egg inside in a luminous circular energy field. In the foreground, a charming pinecone-flame hybrid monster with green collar leaves and a glowing sculpted flame plume watches in excited wonder beside a gleaming white-and-cyan futuristic fusion laboratory station. Deep dramatic slate-blue storm sky filled with stylized swirling clouds and glowing distant lightning, dynamic cinematic rim lighting, polished vinyl-toy collectible 3D render style, crisp colorful readability, friendly cozy adventure vibe with zero violence, zero text, zero UI, zero watermark.
```

### `NB3-C29` — Icône Carrée Roblox 1:1 : Fusion de la Famille Pilote (P2)
*Commentaire FR : Icône carrée du jeu mettant en scène la promesse immédiate de MixAMonster : `brindille` (gauche) et `braison` (droite) encadrant fièrement leur hybride `pinflamme` au premier plan devant un halo de fusion cyan-or, sans texte.*

```text
Vibrant high-craft stylized 3D Roblox game square icon composition in 1:1 aspect ratio showcasing adorable collectible monster fusion magic. Centered prominently in the foreground: a joyful chunky pinecone-flame hybrid monster with warm brown pinecone scales, vibrant green leaf collar, big sparkling eyes, and a bright sculpted orange-yellow flame crown, beaming happily toward the viewer. Framing the hybrid cleanly on the left and right slightly behind: its two small starter parents—on the left, a chubby cute forest bulb monster with big V-shaped green sprout leaves; on the right, a playful ember-red lizard imp with a sculpted flame crest. Swirling bright cyan and golden fusion energy rings glow cleanly behind them against a rich cheerful sky-blue and sunny teal gradient backdrop, crisp stylized vinyl-toy 3D shading, bold silhouette readability even at small thumbnail size, joyful friendly tone, zero text, zero logo letters, zero watermark.
```
