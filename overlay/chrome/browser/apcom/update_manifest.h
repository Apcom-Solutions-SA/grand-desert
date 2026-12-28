// Copyright 2026 apcom solutions SA
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#ifndef CHROME_BROWSER_APCOM_UPDATE_MANIFEST_H_
#define CHROME_BROWSER_APCOM_UPDATE_MANIFEST_H_

#include <stdint.h>

#include <array>
#include <optional>
#include <string>
#include <string_view>

#include "base/containers/span.h"
#include "url/gurl.h"

namespace apcom {

// Fichier de mise à jour, signature vérifiée. Format : packaging/update.
struct UpdateManifest {
  std::string version;
  GURL notes_url;
  GURL url;
  int64_t size = 0;
  std::array<uint8_t, 32> sha256 = {};
};

// Rend le contenu de `json` pour `platform` si l'une des `keys` (Ed25519, en
// base64) l'a signé et si chaque champ est conforme. La signature est contrôlée
// avant toute lecture du contenu.
std::optional<UpdateManifest> ParseUpdateManifest(
    std::string_view json,
    std::string_view platform,
    base::span<const std::string_view> keys);

// Vrai si `candidate` dépasse strictement `current`.
bool IsNewerVersion(std::string_view candidate, std::string_view current);

}  // namespace apcom

#endif  // CHROME_BROWSER_APCOM_UPDATE_MANIFEST_H_
