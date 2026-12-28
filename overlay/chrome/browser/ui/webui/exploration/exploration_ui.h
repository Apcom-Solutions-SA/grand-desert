// Copyright 2026 The Chromium Authors
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

#ifndef CHROME_BROWSER_UI_WEBUI_EXPLORATION_EXPLORATION_UI_H_
#define CHROME_BROWSER_UI_WEBUI_EXPLORATION_EXPLORATION_UI_H_

#include "chrome/common/webui_url_constants.h"
#include "content/public/browser/web_ui_controller.h"
#include "content/public/browser/webui_config.h"
#include "content/public/common/url_constants.h"

namespace content {
class WebUI;
}

class ExplorationUI;

// Grand-Désert : page Nouvel onglet « Nouvelle exploration » (chrome://exploration).
class ExplorationUIConfig
    : public content::DefaultWebUIConfig<ExplorationUI> {
 public:
  ExplorationUIConfig()
      : DefaultWebUIConfig(content::kChromeUIScheme,
                           chrome::kChromeUIExplorationHost) {}
};

class ExplorationUI : public content::WebUIController {
 public:
  explicit ExplorationUI(content::WebUI* web_ui);

  ExplorationUI(const ExplorationUI&) = delete;
  ExplorationUI& operator=(const ExplorationUI&) = delete;

  ~ExplorationUI() override;

 private:
  WEB_UI_CONTROLLER_TYPE_DECL();
};

#endif  // CHROME_BROWSER_UI_WEBUI_EXPLORATION_EXPLORATION_UI_H_
