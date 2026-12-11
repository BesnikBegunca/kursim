# Kursim — zbritjet reale nga të gjitha dyqanet

Aplikacion mobil (Flutter) + backend (FastAPI) që mbledh produktet nga Zara, Bershka, Pull&Bear,
Stradivarius, Mango, LC Waikiki, Reserved etj., ruan historikun e çmimeve dhe tregon:

- **Zbritje reale / e rreme / çmimi më i ulët në 90 ditë** (`backend/app/pricing.py`)
- **Krahaso**: i njëjti ose produkt i ngjashëm në dyqanet e tjera, më i liri i pari (`backend/app/matching.py`)
- **Monitoro**: çmim objektiv, rënie çmimi, kthim i masës në stok, paralajmërim për zbritje të rreme (`backend/app/alerts.py`)

Asgjë nuk blihet në aplikacion: butoni "Hap në …" të çon te dyqani.

```
backend/            FastAPI + SQLAlchemy + scraper-at + teste (Dockerfile, railway.json)
app/                Flutter: lib/, assets/ (ikona, splash, fonte), tool/setup_platforms.sh, test/
.github/workflows/  ci.yml · ios-testflight.yml · android-apk.yml
```

## 1. Backend lokalisht

```bash
cd backend
python -m venv .venv && source .venv/bin/activate      # Windows: .venv\Scripts\activate
pip install -r requirements.txt
python -m app.jobs scrape          # mbush DB me të dhëna demo (12 produkte, 120 ditë histori)
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Dokumentimi i API-së: http://localhost:8000/docs  ·  Testet: `pip install pytest && pytest -q`

## 2. Aplikacioni Flutter

Dosjet `ios/` dhe `android/` krijohen nga skripti (një herë, ose sa herë të duash):

```bash
cd app
bash tool/setup_platforms.sh      # flutter create + bundle ID, emri, ikona, splash, leje
flutter run                        # emulator Android -> http://10.0.2.2:8000
flutter run --dart-define=API_URL=https://<app>.up.railway.app
```

- Bundle ID / applicationId: **com.besnikbegunca.kursim** · emri në telefon: **Kursim** · vetëm iPhone, vetëm portrait.
- Ekrane: Prezantimi (herën e parë) · Kreu (dyqanet, kategoritë, renditja, "Vetëm reale") · Produkti (historiku,
  vendimi, më lirë diku tjetër, Monitoro, Shpërndaje, Hap në dyqan) · Krahaso · Monitoro (objektivat, njoftimet,
  cilësimet) · Profili (masa ime, dyqanet e mia, si funksionon, privatësia).
- Opsionale: `--dart-define=SUPPORT_EMAIL=ti@email.com` shfaq butonin "Na shkruaj" te Profili.

## 2b. iOS → TestFlight (pa Mac, me GitHub Actions)

Një herë:

1. developer.apple.com → Certificates, IDs & Profiles → Identifiers → **+** → App IDs → `com.besnikbegunca.kursim`.
2. App Store Connect → Apps → **+ New App** → iOS, emri "Kursim" (ose "Kursim: Zbritje reale"), bundle ID i mësipërm, SKU `kursim`.
3. App Store Connect → Users and Access → Integrations → **App Store Connect API** → Generate key me rol **Admin**.
   Shkarko `AuthKey_XXXX.p8` (shkarkohet vetëm një herë).
4. GitHub → repo → Settings → Secrets and variables → Actions:
   - Secrets: `APPSTORE_ISSUER_ID`, `APPSTORE_KEY_ID`, `APPSTORE_PRIVATE_KEY` (gjithë teksti i .p8), `APPLE_TEAM_ID`
   - Variables: `API_URL` = adresa https e backend-it në Railway

Çdo build: GitHub → Actions → **iOS → TestFlight** → Run workflow (ose `git tag v1.0.1 && git push --tags`).
Pas ~10–20 min build-i del te App Store Connect → TestFlight. Testuesit e brendshëm e marrin menjëherë;
për testues të jashtëm (link publik) Apple bën një kontroll të shkurtër (Beta App Review) herën e parë.

Nënshkrimi bëhet automatikisht me çelësin API (certifikata dhe profili krijohen nga Xcode), prandaj s'ka nevojë për .p12.

Android: Actions → **Android APK** → shkarko APK-në nga "Artifacts".

## 3. Lidhja me dyqanet e vërteta

`backend/stores.yaml` fillon me `use_real: false` (të dhëna demo). Për çdo dyqan:

1. Hap faqen e zbritjeve në Chrome → DevTools → Network → filtro `products` (Zara) ose `itxrest` (Bershka, Pull&Bear, Stradivarius).
2. Kopjo ID-të (country, category_ids, store_id, catalog_id) te seksioni `real:`.
3. Vendos `use_real: true` dhe provo vetëm atë dyqan: `python -m app.jobs scrape zara`.

| Dyqani | Tipi | Shënim |
|---|---|---|
| Zara | `zara` | JSON i faqeve të kategorive |
| Bershka, Pull&Bear, Stradivarius, Massimo Dutti | `itxrest` | API e njëjtë Inditex, ID të ndryshme për çdo shtet |
| Mango, LC Waikiki, Reserved, të tjerë | `jsonld` | lexon schema.org Product nga faqja e produktit; çmimin e vjetër me `original_price_pattern` |

Endpoint-et e dyqaneve ndryshojnë herë pas here: nëse një dyqan kthen `error`, të tjerët vazhdojnë.
Mbaj `REQUEST_DELAY_SECONDS` ≥ 1.5, mos e skano më shpesh se çdo 6 orë, dhe lexo kushtet e përdorimit të çdo dyqani.

## 4. Deploy në Railway

1. New Project → Deploy from GitHub → zgjidh këtë repo, **Root Directory** `backend` (përdor Dockerfile).
2. Shto **PostgreSQL**; te shërbimi vendos `DATABASE_URL=${{Postgres.DATABASE_URL}}`, `SCRAPE_EVERY_HOURS=6`, `ADMIN_KEY=...`.
3. Generate Domain → përdore si `API_URL` te Flutter.
4. Skanim manual: `curl -X POST -H "X-Admin-Key: ..." https://<app>/admin/scrape`

(Alternativë: një shërbim i dytë Cron me komandën `python -m app.jobs scrape` dhe `0 */6 * * *`.)

## 5. Njoftimet push (hapi tjetër)

Tani njoftimet ruhen në server dhe aplikacioni i shfaq te "Monitoro → Njoftimet" (kontrollon çdo 5 min kur është hapur).
Për push edhe kur aplikacioni është i mbyllur: krijo projekt Firebase, shto `firebase_messaging` te Flutter,
dërgo token-in me `Api.instance.registerDevice(pushToken: token)` dhe vendos `FIREBASE_CREDENTIALS` në backend —
`app/notifier.py` është gati.

## Si vendoset "zbritje e rreme"

- Merren çmimet ditore të 90 ditëve të fundit. "Çmimi i zakonshëm" = mediana para se të fillonte çmimi i sotëm.
- **E rreme**: dyqani shfaq çmim të vjetër të prerë, por çmimi i sotëm nuk është më i ulët se zakonisht,
  ose çmimi u ngrit > 10% më pak se 3 javë para "zbritjes".
- **Reale**: ≥ 10% nën çmimin e zakonshëm.  **Më i ulëti**: çmimi më i ulët i periudhës.
- Me më pak se 14 ditë histori: "Ende pa histori" — prandaj scraper-i duhet të nisë sa më shpejt.
