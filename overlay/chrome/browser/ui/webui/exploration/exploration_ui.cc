// Copyright 2026 The Chromium Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#include "chrome/browser/ui/webui/exploration/exploration_ui.h"

#include "chrome/browser/profiles/profile.h"
#include "chrome/common/webui_url_constants.h"
#include "chrome/grit/exploration_resources.h"
#include "chrome/grit/exploration_resources_map.h"
#include "content/public/browser/web_ui.h"
#include "content/public/browser/web_ui_data_source.h"
#include "services/network/public/mojom/content_security_policy.mojom.h"
#include "ui/webui/webui_util.h"

ExplorationUI::ExplorationUI(content::WebUI* web_ui)
    : content::WebUIController(web_ui) {
  content::WebUIDataSource* source = content::WebUIDataSource::CreateAndAdd(
      Profile::FromWebUI(web_ui), chrome::kChromeUIExplorationHost);

  webui::SetupWebUIDataSource(source, kExplorationResources,
                              IDR_EXPLORATION_EXPLORATION_HTML);

  // Page 100 % locale : on autorise explicitement les ressources de même
  // origine (polices OFL embarquées, favicon, images data:).
  source->OverrideContentSecurityPolicy(
      network::mojom::CSPDirectiveName::FontSrc, "font-src 'self' data:;");
  source->OverrideContentSecurityPolicy(
      network::mojom::CSPDirectiveName::ImgSrc, "img-src 'self' data:;");
}

ExplorationUI::~ExplorationUI() = default;

WEB_UI_CONTROLLER_TYPE_IMPL(ExplorationUI)
