# ⚡ Schichtrechner

Schichtplan-App mit Lohnberechnung: Arbeitsplätze, Plan-Upload (Foto, PDF, Excel), eigene Zeiten,
Sonntag +50 %, Feiertag +100 % (Rheinland-Pfalz), Gehalt eintragen, Monats- und Jahresübersicht.

Läuft komplett als eine Datei (`index.html`) auf GitHub Pages. Login und Speicherung laufen über **Supabase** (kostenlos).
Jeder Nutzer sieht und ändert nur seine eigenen Daten (Row Level Security).

---

## 1. Supabase einrichten (ca. 5 Minuten)

1. Auf <https://supabase.com> kostenlos registrieren → **New project** anlegen (Region: Frankfurt).
2. Links **SQL Editor** → **New query** → Inhalt von `supabase.sql` einfügen → **Run**.
3. **Project Settings → API** (bzw. **API Keys**) öffnen und kopieren:
   - **Project URL** (z. B. `https://abcdefgh.supabase.co`)
   - **anon public** Key bzw. **Publishable key** (`sb_publishable_…`)
   - ⚠️ **Niemals** den `service_role` / Secret Key benutzen!
4. In `index.html` ganz oben im `<script>` eintragen:

```js
const CONFIG={
  SUPABASE_URL:'https://abcdefgh.supabase.co',
  SUPABASE_ANON_KEY:'sb_publishable_xxx'
};
```

Der anon/publishable Key darf öffentlich auf GitHub stehen. Den Schutz übernimmt die Datenbank (RLS),
nicht der Key.

## 2. Auf GitHub hosten

1. Neues Repository anlegen, z. B. `schichtrechner` (Public).
2. `index.html` hochladen (**Add file → Upload files**). `README.md` und `supabase.sql` können mit rein.
3. **Settings → Pages** → Source: *Deploy from a branch* → Branch `main`, Ordner `/ (root)` → Save.
4. Nach 1–2 Minuten läuft die Seite unter `https://DEINNAME.github.io/schichtrechner/`.

## 3. Login-Links richtig einstellen

In Supabase unter **Authentication → URL Configuration**:

- **Site URL:** `https://DEINNAME.github.io/schichtrechner/`
- **Redirect URLs:** dieselbe Adresse hinzufügen

Sonst führen die Links aus den Bestätigungs- und Passwort-Mails ins Leere.

Optional: Unter **Authentication → Sign In / Providers → Email** kannst du „Confirm email“ ausschalten.
Dann ist man direkt nach dem Registrieren drin, ohne Bestätigungsmail.

## Hinweise

- Ohne eingetragene Supabase-Daten läuft die Seite im Offline-Modus. Die Daten liegen dann nur im Browser.
- Plan-Fotos werden **im Browser** gelesen (tesseract.js) und nicht hochgeladen. Gespeichert werden nur die Schichten.
- Beträge sind **brutto** berechnet: Stundenlohn × Zeit + Zuschläge, ohne Steuern und Abgaben.
