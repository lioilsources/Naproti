# Ukázky pro obchod v appce (handoff pro MacBook)

Obchod v appce (`app/lib/src/shop/shop_screen.dart`, `specs/meta.md` Odemčení) ukazuje u každé kategorie řadu
ukázek her a u každého světa jeho ukázku. Ukázky mají lákat ke koupi: hra v plném běhu, figurky na desce,
žádné menu ani pauza. Chybějící obrázek appka nahradí názvem, takže můžou přibývat postupně.

## Co nafotit

Simulátor iPhone (6,1" nebo 6,9"), build `--profile` z `main`, jazyk zařízení čeština. Herní plocha
nesmí obsahovat text, který se liší mezi jazyky; když tam text je, foť v češtině.

1. **Hry:** všech 50 her z `content/games/catalog.yaml`, svět **Farma**, partie rozehraná zhruba do poloviny.
   Výřez na výšku **4 : 7** ze středu stolu, uložit jako **360 × 630 px WebP** (kvalita 80):
   `app/assets/shop/games/<id hry>.webp` (např. `dama.webp`, `krtek.webp`).
2. **Světy:** 8 placených světů (`ocean`, `vesmir`, `dino`, `hrad`, `cukrarna`, `led`, `zahrada`, `hrackarna`).
   Ve světě rozehraná Dáma nebo Pexeso, výřez na šířku **16 : 9** s figurkami a deskou, **960 × 540 px WebP**:
   `app/assets/shop/worlds/<id světa>.webp`. Svět stáhni v appce (dlaždice se šipkou dolů ve výběru světa).

Galerie (podržet horní roh domova, rodičovská brána) spustí i zamčené hry.

## Jak předat

Jeden PR do `lioilsources/Naproti` jen s obrázky; nic jiného neměnit. Velikost všech obrázků dohromady pod
6 MB. V popisu PR seznam her, které se nepovedly, a proč.
