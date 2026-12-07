# Onderhoud en noodgevallen – SFC Security Dashboard

Live site: https://stellenboschfc-security.github.io/SFC-Dashboard/
Code: deze repository (`index.html` is het hele dashboard; GitHub Pages toont branch `site`, houd `main` en `site` gelijk).
Gegevens en accounts: Supabase, organisatie "Stellenbosch FC Security", project `sfc-dashboard` (gratis abonnement).

## Wat vanzelf gebeurt
- **Keep site online** (`.github/workflows/keepalive.yml`) draait om de 2 dagen:
  doet een echte databasevraag zodat Supabase niet in slaap valt, controleert de live site en de 3D-bibliotheek,
  en houdt zichzelf aan (schrijft af en toe een hartslag naar branch `keepalive`; die branch niet weggooien).
  Mislukt een run, dan krijgt het account dat het workflowbestand het laatst wijzigde een e-mail van GitHub.
  Handmatig starten: tab **Actions** → *Keep site online* → **Run workflow**.
- Elke wijziging in de gedeelde versie komt ook in de tabel `sfc_history` (oude versies terug te halen).

## Zonder internet
- `sw.js` bewaart de pagina en de 3D-bibliotheek op het toestel. Met internet wordt altijd eerst de nieuwste versie geladen;
  zonder internet (of als het netwerk langer dan 8 seconden nodig heeft) opent de bewaarde kopie, met de laatst gesynchroniseerde plannen.
- Zonder internet toont de kaart een stratenkaart van de drie stadions; die zit in `index.html` zelf (OpenStreetMap-gegevens van 7 dec 2026).
- Installeren: op iPhone Safari → Deel → *Zet op beginscherm*; op Android Chrome → menu → *App installeren*.
- Wie de site nog nooit met internet heeft geopend, kan hem offline niet openen.

## Het dashboard laadt niet / pill zegt "Offline"
1. Open https://supabase.com/dashboard → project `sfc-dashboard`. Staat er **Paused**: druk op **Restore** (duurt een paar minuten). Gegevens blijven bewaard.
2. Kijk op https://status.supabase.com en https://www.githubstatus.com of er een storing is.
3. Kaart zonder luchtfoto? Dan levert Esri geen foto's; het dashboard schakelt vanzelf over op een OpenStreetMap-kaart.
4. Geen 3D? De 3D-bibliotheek komt van jsDelivr, met unpkg als reserve. Beide plat = wachten; de kaart werkt gewoon.

## Wachtwoord kwijt
- Een admin kan van elk ander account het wachtwoord wijzigen: menu → *Accounts & access*.
- Er zijn twee admins (Jurre en SFC). Zijn beide wachtwoorden kwijt: in Supabase → **SQL Editor**:

```sql
-- 1) welke accounts zijn er?
select email, label, role, active from public.sfc_profiles order by role, label;
-- 2) nieuw wachtwoord (minimaal 8 tekens) voor één account; vul e-mail uit stap 1 in
update auth.users
   set encrypted_password = extensions.crypt('NIEUW-WACHTWOORD-HIER', extensions.gen_salt('bf')), updated_at = now()
 where email = 'accountnaam@sfc-dashboard.local';
```

## Back-up
- Supabase gratis maakt geen back-ups die je kunt downloaden. Laat een admin **elke maand** in het dashboard op **Export** drukken
  en het JSON-bestand bewaren (bijv. in de SFC Google Drive).
- Oude versie terugzetten van één document (bijv. een wedstrijdplan): SQL Editor,
  `select id, version, updated_at from public.sfc_history where id = 'plan:...' order by version desc;` en vraag hulp bij het terugzetten.

## Om in de gaten te houden
- Mails van Supabase en GitHub gaan naar de eigenaren van de organisaties (SFC-Gmail en Jurre). Lees ze: daar staan
  aankondigingen in van verplichte upgrades of limieten.
- Gratis limieten Supabase: 500 MB database (nu ± 12 MB), 5 GB dataverkeer per maand. Bij veel stewards op wedstrijddagen
  het verbruik bekijken: Supabase → Organization → **Usage**.
- Luchtfoto's komen van Esri (gratis, zonder account). Esri kan dat ooit beperken; dan valt het dashboard terug op OpenStreetMap.
