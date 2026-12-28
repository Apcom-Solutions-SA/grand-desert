// Copyright 2026 apcom solutions SA
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#include "chrome/common/apcom/grand_desert_search_header_throttle.h"

#include <string_view>

#include "net/http/http_request_headers.h"
#include "net/url_request/redirect_info.h"
#include "services/network/public/cpp/http_request_headers_update_params.h"
#include "services/network/public/cpp/resource_request.h"
#include "services/network/public/mojom/network_context.mojom.h"
#include "services/network/public/mojom/url_response_head.mojom-forward.h"
#include "third_party/blink/public/common/loader/url_loader_throttle.h"
#include "url/gurl.h"
#include "url/url_constants.h"

#ifndef GRAND_DESERT_SEARCH_TOKEN
#define GRAND_DESERT_SEARCH_TOKEN ""
#endif

namespace apcom {

namespace {

// En-tête de « gate » reconnu par le moteur grand-desert.ch.
constexpr char kGrandDesertHeader[] = "X-Grand-Desert";

// Hôte souverain, et le SEUL, vers lequel le jeton est envoyé.
constexpr std::string_view kApcomSearchHost = "grand-desert.ch";

// Jeton compilé (vide par défaut : aucun secret dans l'arbre versionné).
constexpr std::string_view kToken = GRAND_DESERT_SEARCH_TOKEN;

// Vrai uniquement pour une URL HTTPS dont l'hôte est EXACTEMENT
// grand-desert.ch. On exige HTTPS pour ne jamais transmettre le secret en
// clair, et une égalité d'hôte stricte pour qu'un sous-domaine ou un hôte
// ressemblant ne reçoive pas le jeton.
bool IsApcomSearchUrl(const GURL& url) {
  return url.SchemeIs(url::kHttpsScheme) && url.host() == kApcomSearchHost;
}

class GrandDesertSearchHeaderThrottle : public blink::URLLoaderThrottle {
 public:
  GrandDesertSearchHeaderThrottle() = default;
  ~GrandDesertSearchHeaderThrottle() override = default;

  GrandDesertSearchHeaderThrottle(const GrandDesertSearchHeaderThrottle&) =
      delete;
  GrandDesertSearchHeaderThrottle& operator=(
      const GrandDesertSearchHeaderThrottle&) = delete;

  // blink::URLLoaderThrottle:
  void DetachFromCurrentSequence() override {}

  void WillStartRequest(network::ResourceRequest* request,
                        bool* defer) override {
    if (IsApcomSearchUrl(request->url)) {
      // cors_exempt_headers (et non headers) : seule voie autorisée pour qu'un
      // throttle renderer ajoute un en-tête non CORS-safelisted à une
      // sous-ressource. Déclaré exempt via AddGrandDesertCorsExemptHeader.
      request->cors_exempt_headers.SetHeader(kGrandDesertHeader, kToken);
    }
  }

  void WillRedirectRequest(
      net::RedirectInfo* redirect_info,
      const network::mojom::URLResponseHead& /*response_head*/,
      bool* /*defer*/,
      network::HttpRequestHeadersUpdateParams* headers_update_params) override {
    if (!redirect_info || !headers_update_params) {
      return;
    }
    if (IsApcomSearchUrl(redirect_info->new_url)) {
      headers_update_params->SetCorsExemptHeader(kGrandDesertHeader, kToken);
    } else {
      // Redirection vers un autre hôte : le jeton ne doit JAMAIS fuiter.
      // RemoveHeader retire de `headers` ET de `cors_exempt_headers`.
      headers_update_params->RemoveHeader(kGrandDesertHeader);
    }
  }
};

}  // namespace

std::unique_ptr<blink::URLLoaderThrottle>
MaybeCreateGrandDesertSearchHeaderThrottle() {
  // if constexpr : sans jeton compilé, seule la branche nullptr existe (build
  // no-op) ; avec jeton, seule la branche de création existe. Évite tout code
  // mort (-Wunreachable-code-return) quelle que soit la valeur du secret.
  if constexpr (kToken.empty()) {
    return nullptr;
  } else {
    return std::make_unique<GrandDesertSearchHeaderThrottle>();
  }
}

void AddGrandDesertCorsExemptHeader(
    network::mojom::NetworkContextParams* params) {
  if constexpr (!kToken.empty()) {
    if (params) {
      params->cors_exempt_header_list.push_back(kGrandDesertHeader);
    }
  }
}

}  // namespace apcom
