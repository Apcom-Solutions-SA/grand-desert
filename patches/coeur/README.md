# Patches de chaînes

Remplacent « Chromium » par « Grand-Désert » dans les réglages, les composants et les extensions.

Ils passent après la substitution des domaines, car leur contexte contient des domaines déjà substitués.

| Patch | Fichiers |
|---|---|
| `60-brand-strings.patch` | `settings_chromium_strings.grdp`, `components_chromium_strings.grd`, `extensions_chromium_strings.grdp`, `settings_strings.grdp` |
| `61-brand-fr-xtb.patch` | Traductions françaises : `chromium_strings_fr.xtb`, `generated_resources_fr.xtb`, `components_chromium_strings_fr.xtb`, `extensions_strings_fr.xtb` |

L'attribution à Chromium, page « À propos », est conservée.

L'identifiant d'une traduction dépend du texte anglais. Modifier un message impose de le recalculer avec `grit.extern.tclib.GenerateMessageId`, sinon la traduction est ignorée.
Un message jamais traduit en amont reste en anglais.
