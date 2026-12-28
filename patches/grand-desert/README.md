# Patches Grand-Désert

Modifications apcom appliquées PAR-DESSUS Chromium 159.0.8154.112 (socle ungoogled-chromium),
en complément du branding (patches `0001`–`0003`) et de l'overlay d'icônes.

## Modèle d'application
- **Nouveaux fichiers** (page `chrome://exploration`, UI WebUI) : fournis par
  l'**overlay** (`overlay/...`, étape 1 de `apply.ps1`).
- **Fichiers modifiés** : ces patches, appliqués à l'étape **4b** de `apply.ps1`
  (après les patches ungoogled, avec les patches locaux corporate, AVANT le
  domain substitution). Chaque patch ne contient QUE le hunk Grand-Désert
  (les hunks ungoogled/domsub de ces mêmes fichiers sont exclus) et ne référence
  aucun domaine à substituer → neutre vis-à-vis du domain substitution.
- Contrôle : `python scripts\verifier-patches.py`.

## Inventaire

### A. Thème Dark Alpine (couleurs du navigateur)
- `10-theme-dark-alpine-defaults.patch` : `themes/theme_service.cc` : défauts de
  profil = mode sombre, graine couleur Glacier `#438AB8`, variante tonal spot.
- `11-native-color-mixer-dark-alpine.patch` : `ui/color/win/native_chrome_color_mixer_win.cc`
  : surfaces exactes de la charte (Abyss/Midnight/Deep/Mountain/Mist…) en mode
  sombre contraste normal.

### B. Nouvel onglet « Nouvelle exploration » (`chrome://exploration`)
- `20-webui-url-constants-exploration.patch` : host + URL de la WebUI.
- `21-resources-build-exploration.patch` : dépendance `exploration:resources`.
- `22-ui-webui-build-exploration.patch` : dépendance du controller WebUI.
- `23-web-ui-configs-exploration.patch` : enregistrement `ExplorationUIConfig`.
- `24-profile-ntp-default.patch` : `profiles/profile_impl.cc` : défaut du pref
  `kNewTabPageLocationOverride` = `chrome://exploration/` (le hook de redirection
  NTP, prioritaire sur le résolveur d'origine, lit ce pref).
- `25-resource-ids-exploration.patch` : `gritsettings/resource_ids.spec` : plage
  d'IDs de ressources (id 10240).
- `26-chrome-paks-exploration.patch` : `chrome_paks.gni` : `exploration_resources.pak`
  ajouté au repack (sinon la WebUI renvoie ERR_FAILED).
- Nouveaux fichiers (overlay) : `chrome/browser/resources/exploration/`
  (`BUILD.gn`, `exploration.html/.css/.ts`, `favicon.svg`) et
  `chrome/browser/ui/webui/exploration/` (`BUILD.gn`, `exploration_ui.h/.cc`).
  Polices Inter + IBM Plex Mono embarquées en base64 dans le CSS (contrainte
  `build_webui` : woff2 non supporté en fichier statique).
  - **Champ de recherche** : un `<form method="get"
    action="https://grand-desert.ch/search">` (input `name="q"`, autofocus) sous
    la signature. Soumet directement à grand-desert.ch (pas de JS : `form-action`
    n'hérite pas de `default-src`, donc autorisé par la CSP WebUI). La barre d'URL
    (omnibox) part elle aussi sur grand-desert.ch via le moteur par défaut (patch 50).
  - **Fond vivant (scène canvas)** : `exploration.ts` dessine une scène animée
    dans l'esprit de grand-desert.ch : ciel dégradé, étoiles qui scintillent et
    dérivent, aurores, astre bas, crêtes alpines générées par champ fractal
    (jamais la même montagne) et grille désert en perspective. Cinq ambiances
    (nuit, aube, synthwave, aurore, brume) sont tirées au sort à chaque ouverture
    d'onglet. `<canvas id="gd-sky">` plein écran, `z-index:0`, derrière le
    contenu ; respecte `prefers-reduced-motion` (rendu statique) et se met en
    pause quand l'onglet est caché. Pur canvas 2D, aucun réseau. Le script est
    chargé en module same-origin (`<script type="module" src="exploration.js">`),
    autorisé par `script-src 'self'` sans heurter les Trusted Types.

### C. Premier lancement
- `30-first-run-branded-tab.patch` : `chrome_browser_main.cc` : onglet de premier
  lancement = `chrome://exploration/` (au lieu de la page blanche ungoogled, qui
  reste accessible via `chrome://ungoogled-first-run`).
- `31-no-signin-intro.patch` : `ui/startup/first_run_service.cc` : défaut
  `kFirstRunFinished = true` → pas d'intro de connexion à un compte ni de sélecteur de
  profil.

### D. Préinstallation du gestionnaire de mots de passe Proton Pass
- `40-external-file-provider-win.patch` : `extensions/external_provider_impl.cc` :
  active sous Windows une source d'extensions externes PAR FICHIER lisant
  `<DIR_MODULE>/extensions/external_extensions.json` (CRX locale,
  hors-ligne, sans Web Store ni registre), flag `WAS_INSTALLED_BY_DEFAULT`.
- `41-preinstall-no-external-nag.patch` : `extensions/browser/extension_registrar.cc`
  : une extension préinstallée par l'éditeur (`was_installed_by_default`) n'est
  pas soumise à l'avertissement d'installation externe ; les sideloads tiers le
  restent.
- `42-default-pinned-extensions.patch` : `extensions/browser/extension_prefs.cc`
  : défaut du pref `extensions.pinned_extensions` = Proton Pass + uBO Lite, ET
  `GetPinnedExtensions()` lit la valeur EFFECTIVE (`GetList`, défaut inclus) au
  lieu de la seule valeur utilisateur → les deux extensions sont épinglées à la
  barre d'outils dès le 1er lancement, tout en restant désépinglables (un geste
  d'épinglage écrit une valeur utilisateur qui prime).
- Charge utile (hors git-source, binaire) : `extensions/external_extensions.json`
  + `extensions/proton-pass.crx` (Proton Pass v1.46.0,
  id `ghmbeldphafepmbegfdlkpapadhbakde`) + `extensions/ublock-origin-lite.crx`
  (uBlock Origin Lite v2026.1223.54 MV3, id `ddkjiahejlhfcafbddmgiahcphecmpfh`),
  tous deux vérifiés cryptographiquement (SHA-256 de la clé publique CRX = id
  officiel). `build.ps1` dépose `extensions/*` dans l'arbre source ; la règle GN
  `default_extensions` (surchargée par l'overlay) les copie dans la sortie. La
  règle amont livrait un manifeste VIDE qui écrasait le nôtre avec mini_installer.
  `build-installer.ps1` refuse une archive sans ces fichiers.
- `55-ublock-lite-default-rulesets.patch` : `managed_value_store_cache.cc` :
  active par défaut, via `storage.managed`, les listes uBO Lite cookies, fenêtres
  superposées, notifications et URL de traçage. Ces quatre listes ne peuvent pas
  être décochées dans uBO Lite ; le filtrage reste désactivable site par site.
- Mises à jour : aucun accès au Web Store. Extensions ET listes de filtres ne se
  rafraîchissent qu'avec une nouvelle version de Grand-Désert : actualiser les CRX
  et `external_version` à chaque release.

### E. Moteur de recherche par défaut (grand-desert.ch)
- `50-search-default-apcom.patch` : `search_engines/search_engine_type.h`
  (ajout `SEARCH_ENGINE_APCOM`), `regional_capabilities/regional_capabilities_utils.cc`
  (apcom forcé en TÊTE de la liste régionale toutes régions + moteur tiers retiré),
  `search_engines/template_url_prepopulate_data.cc` (fallback par défaut = apcom).
- `53-prepopulated-apcom.patch` : `third_party/search_engines_data/resources/`
  `definitions/prepopulated_engines.json` (SOUS-MODULE) : définition du moteur
  « Grand-Désert » (`grand-desert.ch/search?q={searchTerms}`, id 118,
  `kMaxPrepopulatedEngineID`/`kCurrentDataVersion` incrémentés).

### I. Gate par jeton du navigateur (accès grand-desert.ch)
- `54-apcom-search-header-gate.patch` : branche le throttle **des deux côtés**,
  pour couvrir TOUT trafic vers grand-desert.ch :
  - `chrome/browser/BUILD.gn` + `chrome/renderer/BUILD.gn` : dépendance
    `//chrome/common/apcom`.
  - `chrome/browser/chrome_content_browser_client.cc` : enregistrement dans
    `CreateURLLoaderThrottles` (navigations barre d'URL / « exploration »).
  - `chrome/renderer/url_loader_throttle_provider_impl.cc` : enregistrement dans
    `CreateThrottles` (**sous-ressources** et XHR émis par le renderer : CSS du
    thème, chunks JS, autocomplétion).
  - `chrome/browser/net/system_network_context_manager.cc` : déclare
    `X-Grand-Desert` dans `cors_exempt_header_list` via
    `apcom::AddGrandDesertCorsExemptHeader` (contextes réseau système ET profils).
- Nouveaux fichiers (overlay) : **`chrome/common/apcom/`** (`BUILD.gn`,
  `grand_desert_search_header_throttle.h/.cc`), placé dans `chrome/common` pour
  être partagé navigateur + renderer, comme `google_url_loader_throttle`. Un
  `blink::URLLoaderThrottle` natif ajoute `X-Grand-Desert: <jeton>` AUX SEULES
  requêtes **HTTPS** vers l'hôte **exact** `grand-desert.ch` ; sur une
  redirection cross-hôte, l'en-tête est explicitement **retiré** (zéro fuite).
- **cors_exempt_headers (impératif).** L'en-tête est posé dans
  `request->cors_exempt_headers` (et non `headers`) et déclaré exempt de CORS :
  c'est la SEULE voie autorisée pour qu'un throttle **renderer** ajoute un en-tête
  non « CORS-safelisted » à une sous-ressource. Sinon, `ThrottlingURLLoader`
  déclenche un `NOTREACHED` (crash). Même mécanisme que la variations header
  `X-Client-Data` de l'amont.
- Côté serveur, grand-desert.ch sert le moteur (200) si l'en-tête porte le bon jeton,
  sinon la page brandée « Accès réservé au navigateur Grand-Désert » (403).
  Remplace l'ancienne restriction géo Suisse-only (fragile avec un VPN à IP
  tournante). Comme le navigateur porte le jeton sur **toutes** les requêtes
  (y compris les assets), le rendu ne dépend plus du gating serveur des assets.
- **Secret de build** : le jeton n'est JAMAIS dans l'arbre versionné. Injecté dans
  l'arg gn `grand_desert_search_token` (déclaré dans `chrome/common/apcom/BUILD.gn`,
  défaut vide) au `gn gen`, lu par `build.ps1` depuis
  `config/apcom-search-token.local` (gitignoré). Arg vide ⇒
  `MaybeCreateGrandDesertSearchHeaderThrottle()` renvoie `nullptr` ⇒ throttle no-op
  ⇒ page brandée (dégradation sûre). Gate « soft » (jeton extractible du binaire :
  filtrage casual + expérience de marque), pas de l'authentification forte.

### F. Défauts confidentialité / sécurité
- `51-privacy-security-defaults.patch` : `browsing_data/core/pref_names.cc`
  (effacement à la fermeture : historique, téléchargements, cookies, cache),
  `net/default_dns_over_https_config_source.cc` (DoH `kSecure` + Quad9
  `https://dns.quad9.net/dns-query`), `ui/browser_ui_prefs.cc` (HTTPS-Only ON,
  Do Not Track ON), `renderer_preferences_util.cc` (Global Privacy Control ON).

### G. Modale « navigateur par défaut » honnête
- `46-default-browser-honest-copy.patch` : `chrome/app/chromium_strings.grd` :
  remplace la fausse allégation de synchronisation multi-appareils par un texte
  corporate véridique (le navigateur ne synchronise rien vers un cloud).

### H. Marque de l'installeur Windows
- `52-install-static-branding.patch` : `chrome/install_static/chromium_install_modes.h`
  : dossier d'installation `GrandDesert`, nom de raccourci « Grand-Désert »,
  `base_app_id` `GrandDesert`, préfixes ProgID `GrDesertHTM` / `GrDesertPDF`,
  scheme `grand-desert`. L'installeur (`mini_installer.exe`) pose donc
  « Grand-Désert » partout (raccourcis, entrée Ajout/Suppression de programmes
  avec éditeur « apcom solutions SA »).
  - **CONTRAINTE ProgID (39 car.)** : `shell_util.cc` (`LegalizeNewProgId`) fait
    `NOTREACHED()` si `préfixe + suffixe utilisateur` dépasse 39 caractères. Le
    suffixe spécifique à l'utilisateur fait 27 caractères, donc le préfixe doit
    rester **≤ 12** (d'où `GrDesertHTM` = 11, et non `GrandDesertHTM` = 14 qui
    faisait planter `setup.exe` à l'enregistrement ET `chrome.exe` au clic
    « définir par défaut », exception `0x80000003`).

### J. Pictogramme du produit
- `56-product-icon-webui.patch` : pictogramme Grand-Désert dans les réglages et
  les éléments WebUI. Logos PNG et icônes vectorielles (barre d'adresse, bandeau
  « navigateur par défaut ») : `overlay/`.

## Linux

- `70-linux-preinstalled-extensions.patch` : les extensions du dossier de
  l'application sont marquées « installées par l'éditeur », comme sous Windows.
  Dossier système : `/usr/share/grand-desert/extensions`.
- `71-linux-branding.patch` : identité de bureau (`grand-desert.desktop`,
  `ch.apcom.GrandDesert`), icône, profil dans `~/.config/grand-desert`.
- `72-linux-dark-alpine.patch` : teintes de la charte, identiques au patch 11.
  Le thème GTK ou Qt n'est plus appliqué d'office.

## Version

- `73-about-product-version.patch` : « À propos » affiche la version de
  Grand-Désert, définie dans `chrome/common/apcom/grand_desert_version.h`.

## Assistant en ligne

- `74-no-assistant-extension.patch` : l'extension interne d'assistant en ligne n'est
  plus chargée.

## Démarrage

- `75-startup-wait-10s.patch` : les tâches de fond du démarrage, dont
  l'installation des extensions, commencent au plus tard après 10 secondes.
  Chromium attend sinon le repos de la page visible, jusqu'à une minute.

## Paramètres

- `76-settings-dead-services.patch` : retire les lignes de services en ligne
  absents du navigateur (portefeuille, compte, traduction, sous-titres traduits,
  descriptions d'images, panneaux liés, aide en ligne). La page qui ne contenait
  plus que les suggestions de recherche porte leur nom.

## Mises à jour

- `77-update-service.patch` : branche le service de l'overlay (`chrome/browser/apcom/`)
  sur le démarrage, « À propos », les préférences et les avis. Le fichier signé, sa clé
  publique et les adresses admises se règlent dans `chrome/common/apcom/BUILD.gn`.
