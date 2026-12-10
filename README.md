# Kursim — zbritjet reale nga të gjitha dyqanet

Aplikacion mobil (Flutter) + backend (FastAPI) që mbledh produktet nga Zara, Bershka, Pull&Bear,
Stradivarius, Mango, LC Waikiki, Reserved etj., ruan historikun e çmimeve dhe tregon:

- **Zbritje reale / e rreme / çmimi më i ulët në 90 ditë** (`backend/app/pricing.py`)
- **Krahaso**: i njëjti ose produkt i ngjashëm në dyqanet e tjera, më i liri i pari (`backend/app/matching.py`)
- **Monitoro**: çmim objektiv, rënie çmimi, kthim i masës në stok, paralajmërim për zbritje të rreme (`backend/app/alerts.py`)

Asgjë nuk blihet në aplikacion: butoni "Hap në …" të çon te dyqani.

```
backend/   FastAPI + SQLAlchemy + scraper-at + teste
app/       Flutter (lib/ + pubspec.yaml)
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

Platformat (android/ios) nuk janë në repo; krijoji një herë:

```bash
cd app
flutter create --org com.besnikbegunca --project-name kursim --platforms android,ios .
flutter pub get
flutter run                                   # emulator Android -> http://10.0.2.2:8000
flutter run --dart-define=API_URL=https://<app>.up.railway.app   # me serverin në Railway
```

Për Android shto në `android/app/src/main/AndroidManifest.xml`:

```xml
<uses-permission android:name="android.permission.INTERNET"/>
<!-- vetëm për testim me http:// lokal, brenda <application ...> -->
android:usesCleartextTraffic="true"
<!-- për "Hap në Zara" (url_launcher), brenda <manifest> -->
<queries><intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent></queries>
```

Në telefon fizik përdor IP-në e kompjuterit: `--dart-define=API_URL=http://192.168.x.x:8000`.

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
