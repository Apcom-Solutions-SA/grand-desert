// Copyright 2026 apcom solutions SA
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#ifndef CHROME_COMMON_APCOM_GRAND_DESERT_SEARCH_HEADER_THROTTLE_H_
#define CHROME_COMMON_APCOM_GRAND_DESERT_SEARCH_HEADER_THROTTLE_H_

#include <memory>

namespace blink {
class URLLoaderThrottle;
}  // namespace blink

namespace network {
namespace mojom {
class NetworkContextParams;
}  // namespace mojom
}  // namespace network

namespace apcom {

// Grand-Désert — « gate par jeton du navigateur » pour le moteur souverain
// grand-desert.ch.
//
// Renvoie un blink::URLLoaderThrottle qui ajoute l'en-tête de requête
// « X-Grand-Desert: <jeton> » AUX SEULES requêtes HTTPS vers l'hôte
// grand-desert.ch (jamais vers un autre hôte, y compris après une
// redirection cross-hôte où l'en-tête est explicitement retiré).
//
// Vit dans chrome/common pour être partagé par les deux fournisseurs de
// throttles : côté navigateur (ChromeContentBrowserClient, navigations) ET
// côté renderer (URLLoaderThrottleProviderImpl, sous-ressources et XHR), de
// la même façon que GoogleURLLoaderThrottle. Le jeton part donc sur TOUTE
// requête vers grand-desert.ch, quel qu'en soit le type.
//
// L'en-tête est posé dans `cors_exempt_headers` (et déclaré exempt de CORS,
// cf. AddGrandDesertCorsExemptHeader) : c'est obligatoire pour qu'un throttle
// renderer puisse ajouter un en-tête non « CORS-safelisted » à une
// sous-ressource sans déclencher le NOTREACHED de ThrottlingURLLoader.
//
// Le jeton est compilé via le define GRAND_DESERT_SEARCH_TOKEN (injecté au
// gn gen depuis un fichier local non versionné). S'il est vide (build sans
// secret), renvoie nullptr : aucune en-tête n'est posée — dégradation sûre.
std::unique_ptr<blink::URLLoaderThrottle>
MaybeCreateGrandDesertSearchHeaderThrottle();

// Déclare « X-Grand-Desert » dans la liste des en-têtes exempts de CORS du
// contexte réseau. À appeler là où Chrome configure les contextes réseau
// (système ET profils), sans quoi l'en-tête posé par le throttle serait
// filtré. No-op si le build n'embarque pas de jeton.
void AddGrandDesertCorsExemptHeader(
    network::mojom::NetworkContextParams* params);

}  // namespace apcom

#endif  // CHROME_COMMON_APCOM_GRAND_DESERT_SEARCH_HEADER_THROTTLE_H_
