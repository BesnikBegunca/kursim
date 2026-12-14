"""Static pages served by the API: privacy policy and support (linked from the App Store)."""

CONTACT = "besnikbegunca@gmail.com"

_STYLE = """
<style>
 body{font-family:-apple-system,BlinkMacSystemFont,Inter,Segoe UI,sans-serif;max-width:760px;margin:0 auto;
      padding:32px 20px 64px;color:#111214;background:#F6F6F3;line-height:1.6}
 h1{font-size:30px;margin:0 0 4px} h2{font-size:20px;margin-top:32px} .muted{color:#5B5F66}
 a{color:#1F3DFF} hr{border:0;border-top:1px solid #E4E4DF;margin:40px 0}
 .logo{font-weight:800;font-size:22px} .logo span{color:#1F3DFF}
</style>
"""

PRIVACY_HTML = f"""<!doctype html><html lang="sq"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Kursim — Politika e privatësisë</title>{_STYLE}</head>
<body>
<div class="logo">kursim<span>.</span></div>
<h1>Politika e privatësisë</h1>
<p class="muted">Përditësuar më 14 dhjetor 2026</p>

<p>Kursim është një aplikacion që mbledh çmimet publike të dyqaneve të modës në Kosovë dhe tregon
historikun e tyre. Ne nuk shesim asgjë dhe nuk kërkojmë llogari.</p>

<h2>Çfarë ruajmë</h2>
<ul>
<li><b>Një ID anonime të instalimit</b>, të krijuar nga aplikacioni. Nuk lidhet me emrin, email-in apo numrin tënd.</li>
<li><b>Produktet që monitoron</b>, çmimin objektiv dhe masën që zgjedh, që të të lajmërojmë kur ndryshojnë.</li>
<li><b>Njoftimet</b> që të kemi dërguar dhe cilësimet e tyre.</li>
<li><b>Token-in e njoftimeve push</b> nga Apple/Google, vetëm nëse i lejon njoftimet.</li>
</ul>
<p>Masa jote dhe dyqanet e preferuara ruhen vetëm në telefon.</p>

<h2>Çfarë nuk mbledhim</h2>
<p>Nuk mbledhim emër, email, numër telefoni, vendndodhje, kontakte, foto apo të dhëna pagese.
Nuk përdorim reklama, gjurmim (tracking) apo analitikë të palëve të treta, dhe nuk i shesim të dhënat askujt.</p>

<h2>Lidhjet me dyqanet</h2>
<p>Kur shtyp "Hap në …", hapet faqja zyrtare e dyqanit. Aty vlen politika e privatësisë e atij dyqani.
Kursim nuk është i lidhur me asnjë nga dyqanet; emrat dhe fotot e produkteve u përkasin pronarëve përkatës.</p>

<h2>Fshirja e të dhënave</h2>
<p>Fshije aplikacionin dhe ID-ja e instalimit humbet. Nëse do që t'i fshijmë edhe të dhënat në server,
na shkruaj në <a href="mailto:{CONTACT}">{CONTACT}</a> dhe i fshijmë brenda 30 ditëve.</p>

<h2>Kontakti</h2>
<p>Besnik Begunca — <a href="mailto:{CONTACT}">{CONTACT}</a></p>

<hr>
<h1>Privacy Policy (English)</h1>
<p>Kursim collects public prices from fashion stores' Kosovo websites and shows their history. There are no accounts.</p>
<p><b>What we store:</b> a random install ID created by the app (not linked to your identity), the products you
watch with your target price and size, the alerts we sent you, and a push token if you allow notifications.
Your size and favourite stores stay on your phone.</p>
<p><b>What we don't collect:</b> name, email, phone number, location, contacts, photos or payment data.
No ads, no tracking, no third-party analytics, and we never sell data.</p>
<p><b>Store links:</b> "Open in …" takes you to the store's own website, where its privacy policy applies.
Kursim is not affiliated with any store; names and product images belong to their owners.</p>
<p><b>Deletion:</b> deleting the app removes the install ID. To delete server data too, email
<a href="mailto:{CONTACT}">{CONTACT}</a> and we will do it within 30 days.</p>
</body></html>"""

SUPPORT_HTML = f"""<!doctype html><html lang="sq"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Kursim — Ndihmë</title>{_STYLE}</head>
<body>
<div class="logo">kursim<span>.</span></div>
<h1>Ndihmë</h1>
<p>Pyetje, gabime apo ide? Na shkruaj në <a href="mailto:{CONTACT}?subject=Kursim">{CONTACT}</a>.</p>

<h2>Si e dini nëse një zbritje është reale?</h2>
<p>Ruajmë çmimin e çdo produkti çdo ditë. Nëse çmimi i sotëm është të paktën 10% nën çmimin e zakonshëm
të 90 ditëve të fundit, zbritja është <b>reale</b>. Nëse dyqani e shfaq si zbritje, por çmimi nuk ka rënë,
ose u ngrit pak para "zbritjes", e shënojmë si <b>të rreme</b>.</p>

<h2>Pse disa produkte shkruajnë "Ende pa histori"?</h2>
<p>Për produktet e reja na duhen rreth dy javë çmime para se të gjykojmë.</p>

<h2>Si blej?</h2>
<p>Kursim nuk shet. Shtyp "Hap në …" dhe blen direkt në faqen zyrtare të dyqanit.</p>

<h2>Njoftimet</h2>
<p>Te Monitoro mund të zgjedhësh: çdo rënie çmimi, kthimi i masës tënde, vetëm zbritje reale dhe kur nisin
zbritjet e sezonit. Njoftimet i fik edhe te Cilësimet e iPhone → Kursim.</p>

<p><a href="/privacy">Politika e privatësisë</a></p>
<hr>
<p class="muted">Support (English): email <a href="mailto:{CONTACT}?subject=Kursim">{CONTACT}</a>.
Kursim shows public prices from fashion stores in Kosovo, tells you whether a discount is real, compares stores and
alerts you when prices drop. It sells nothing — purchases happen on the store's own website.</p>
</body></html>"""
