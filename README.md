# Sladi

Ylhäältä kuvattu autopeli, jossa pääosassa on sivuluisu. Henki on haettu Slicks 'n' Slidesista, mutta fysiikka on puolirealistinen. Natiivi macOS-sovellus: Swift ja SpriteKit, ei web-teknologiaa eikä ulkoisia riippuvuuksia. Grafiikka ja äänet tehdään koodilla, joten pelissä ei ole yhtään asset-tiedostoa.

## Rakentaminen

```bash
./scripts/build_app.sh            # -> dist/Sladi.app (arm64)
UNIVERSAL=1 ./scripts/build_app.sh  # arm64 + x86_64
open dist/Sladi.app
```

Vaatii Xcoden komentorivityökalut (Swift 5.9+) ja macOS 13:n tai uudemman.

## Ohjaus

| Näppäin | Toiminto |
|---|---|
| ↑ / W | kaasu (peruuttaessa jarru) |
| ↓ / S | jarru; pysähdyksissä pohjassa pitäminen vaihtaa peruutukselle |
| ← → / A D | ohjaus |
| Välilyönti | käsijarru (kytkin irti takavetoisissa) |
| E / Q | vaihde ylös / alas (manuaalitilassa) |
| M | automaatti ↔ manuaali |
| C | seurantakamera ↔ koko rata |
| + / − | zoom |
| G | haamuauto päälle/pois |
| R | aloita alusta |
| P | tauko |
| T | säädöt |
| H | ohjeet |
| Esc | valikkoon |

### Peliohjain

Xbox-, PlayStation- ja muut MFi-ohjaimet toimivat GameController-kehyksen kautta. Ohjaimen voi kytkeä kesken pelin.

| Ohjain | Toiminto |
|---|---|
| Vasen tikku / ristiohjain | ohjaus (analoginen) |
| RT / LT | kaasu / jarru (analogiset) |
| A | käsijarru (valikoissa: valitse) |
| B | valikoissa: takaisin |
| RB / LB | vaihde ylös / alas |
| X | kamera |
| Y | aloita alusta |
| ≡ (Menu) | tauko |
| ⧉ (View/Options) | valikkoon |

## Säädöt

Valikon kohdasta **SÄÄDÖT** (tai pelissä T) pelituntumaa voi säätää pykälittäin. Keskipykälä on auton oma tuntuma.

| Säätö | Vaikutus |
|---|---|
| Pito | renkaiden kokonaispito (×0,8 … ×1,22) |
| Tasapaino | etu- ja takapidon suhde: paljon aliohjaava … paljon yliohjaava |
| Luiston luonne | pidon pudotus huipun jälkeen: terävä … kelluva |
| Teho | moottorin vääntö (×0,7 … ×1,45) |
| Painonsiirto | painopisteen korkeus ja jousituksen viive: jäykkä … keinuva |
| Ohjausnopeus | pyörien kääntönopeus |
| Ohjausapu | pois / kevyt / normaali / vahva |

Säädöt koskevat kaikkia autoja. Ennätykset ja haamut tallennetaan erikseen, jos säädöt poikkeavat oletuksista.

## Sisältö

- **Radat:** Kesäpuisto (nurmi ja rengasvallit), Satama (betoni, laiturit ja paljon öljyä) ja Jäärata (pakkaslunta, jonka pito on noin 45 % asfaltista).
- **Harjoittelukenttä:** 300 × 220 m:n asfalttikenttä ilman seiniä. Kentälle on maalattu kaksi ympyrää, kahdeksikko, pujottelurivi ja katkoviivainen ohjauslenkki. Kun auto ajaa nurmen yli kentän reunalta, se tulee takaisin vastakkaiselta puolelta. Kentällä ei ole kierroksia eikä lähtölaskentaa, vain driftipisteet ja paras drifti.
- **Autot:** Kärppä (kevyt takaveto, sladiopettaja), Sisu GTi (etuveto), Ukkonen V8 (raskas takaveto) ja Routa 4x4 (neliveto).
- **Aika-ajo:** kierrosajat ja ennätys tallennetaan rata- ja autokohtaisesti. Paras kierros ajetaan uudelleen haamuautona.
- **Driftipisteet:** pisteet kertyvät kulman ja nopeuden mukaan. Pitkä ketju kasvattaa kerrointa ×5:een asti. Seinään osuminen tai radalta poistuminen vie kertyneet pisteet.

## Fysiikka lyhyesti (`Sources/Sladi/Car.swift`)

- Simulaatio ajetaan kiinteällä 120 Hz:n tahdilla, ja jokainen askel jaetaan 16 alivaiheeseen (1920 Hz). Piirto interpoloi askelten välillä.
- **Renkaat:** normalisoitu yhdistetty luisto. Pitkittäis- ja sivuluisto skaalataan huippuarvoihinsa, ja voima jaetaan kitkaympyrän mukaan. Huipun jälkeen pito putoaa liukukitkaan (noin 0,85 × huippu), ja juuri tästä syntyy driftaus. Kuormitettu rengas saa suhteessa vähemmän pitoa.
- **Painonsiirto** pitkittäin ja sivuttain lasketaan suodatetusta kiihtyvyydestä, mikä mallintaa jousituksen viiveen.
- **Voimansiirto:** vääntökäyrä, vaihteet ja vetoakselin lukkotasauspyörästö. Moottorin hitaus vaikuttaa pyöriin välityksen neliön kautta. Kytkin luistaa lähdössä, ja moottorijarrutus sekä kierrosrajoitin on mallinnettu. Käsijarru kytkee kytkimen irti, joten "kytkinpotku" syntyy itsestään.
- **Ohjausavustin** (valikosta, oletuksena päällä): ohjauskulma mitataan etuakselin liikesuunnasta. Kun näppäimen päästää irti, pyörät hakeutuvat luiston suuntaan kuten oikeassa autossa casterin ansiosta. Vauhdissa näppäin kääntää pyöriä vain renkaan pidon huippuun asti. Driftissä kaarteen sisään ohjaava näppäin antaa etupäälle vain osittaisen pidon, joten driftikulmaa säädetään kaasulla.
- **Rata:** keskilinja on Catmull–Rom-käyrä. Pinta (asfaltti, reunakivi, nurmi, betoni, öljy tai lumi) ja seinät määräytyvät etäisyydestä keskilinjaan, ja haku on nopea ruudukon avulla.

## Kehitystyökalut

```bash
.build/release/Sladi --selftest              # fysiikkatestit ja tekoälykierrokset
.build/release/Sladi --render-tracks DIR     # radat ja autot PNG:ksi
.build/release/Sladi --snapshot out.png --track 0 --car 0 --time 10 [--overview]
.build/release/Sladi --menu-snapshot out.png
```

`--snapshot` ajaa pelin tekoälykuskilla ja tallentaa ruudun annetun ajan kuluttua.

## Seuraavia askelia

- Tekoälyvastustajat. `AIDriver` on jo olemassa ja ajaa kierroksen kaikilla autoilla.
- Ohjaimen tärinä (haptiikka) driftiin ja törmäyksiin.
- Kaksinpeli samalla ruudulla.
- Ratojen määrittely tiedostosta ja rataeditori.
