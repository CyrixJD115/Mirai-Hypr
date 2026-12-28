// Your own Hyprland plugin. It runs inside Hyprland, so a mistake here can
// end your session; try it in a window first:
//     den plugin try NAME        build it and run it in a second Hyprland
//     den plugin on NAME         load it, now and at every login
//     den plugin dev NAME        try again each time you save
// What can be used: /usr/include/hyprland/src
#include <stdexcept>
#include <vector>

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/config/values/types/BoolValue.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowMetadata.hpp>

using namespace Config::Values;

static HANDLE                           g_handle = nullptr;
static SP<CBoolValue>                   g_greet;
static std::vector<CHyprSignalListener> g_listeners;

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    g_handle = handle;
    if (std::string{__hyprland_api_get_hash()} != __hyprland_api_get_client_hash())
        throw std::runtime_error("[NAME] built for a different Hyprland: rebuild it");

    // Den finds settings like this one by itself and gives them a switch.
    g_greet = makeShared<CBoolValue>("plugin:NAME:greet", "Say hello to each new window", true);
    if (!HyprlandAPI::addConfigValueV2(handle, g_greet))
        throw std::runtime_error("[NAME] could not register its settings");

    // Other events: Event::bus()->m_events
    g_listeners.emplace_back(Event::bus()->m_events.window.openLate.listen([](PHLWINDOW w) {
        if (w && g_greet->value())
            HyprlandAPI::addNotification(g_handle, "Hello, " + w->metadata().appID(), CHyprColor{0.F, 0.88F, 0.94F, 1.F}, 2000);
    }));
    return {"NAME", "My own plugin", "me", "0.1"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    // Nothing of ours may outlive the library.
    g_listeners.clear();
    g_greet.reset();
}
