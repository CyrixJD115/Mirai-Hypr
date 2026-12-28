// Key sounds: plays a short sound when a key goes down.
//
// It looks at a key only to tell the large ones (Enter, Space, Backspace) from
// the rest. Nothing about keys is kept, written or sent anywhere, and it is
// silent while the screen is locked: there, even the number of keys is a secret.

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/config/values/types/BoolValue.hpp>
#include <hyprland/src/config/values/types/IntValue.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/managers/SessionLockManager.hpp>

#include <canberra.h>
#include <linux/input-event-codes.h>

#include <array>
#include <atomic>
#include <condition_variable>
#include <format>
#include <mutex>
#include <optional>
#include <thread>

using namespace Config::Values;

static HANDLE g_handle = nullptr;
static struct {
    SP<CIntValue> sound, volume;
} g_cfg;
static CHyprSignalListener                g_listener;
static constexpr std::array<const char*, 4> KINDS = {"soft", "clicky", "typewriter", "drops"};

// Playing has a thread of its own: a sound server that hangs must never hold up
// the desktop.
class CPlayer {
  public:
    CPlayer() : m_thread([this](std::stop_token s) { run(s); }) {}
    void play(int kind, bool big, int volume) {
        {
            std::lock_guard L(m_mutex);
            m_next = SNote{kind, big, volume};
        }
        m_ready.notify_one();
    }

  private:
    struct SNote {
        int  kind   = 0;
        bool big    = false;
        int  volume = 0;
    };

    void run(std::stop_token stop) {
        ca_context* ca = nullptr;
        if (ca_context_create(&ca) != 0)
            return;
        ca_context_change_props(ca, CA_PROP_APPLICATION_NAME, "Key sounds", CA_PROP_APPLICATION_ID, "furarchy.keysounds", nullptr);
        unsigned turn = 0;
        while (true) {
            SNote n;
            {
                std::unique_lock L(m_mutex);
                if (!m_ready.wait(L, stop, [this] { return m_next.has_value(); }))
                    break;
                n = *m_next;
                m_next.reset();
            }
            turn            = turn * 5 + 3; // the four take turns out of order
            const auto FILE = std::format("{}/{}/{}.wav", SOUNDS, KINDS[n.kind], n.big ? std::string{"big"} : std::to_string((turn >> 3) % 4 + 1));
            const auto LOUD = std::format("{:.1f}", (n.volume - 100) * 0.4); // decibels
            ca_context_play(ca, 0, CA_PROP_MEDIA_FILENAME, FILE.c_str(), CA_PROP_CANBERRA_VOLUME, LOUD.c_str(), CA_PROP_CANBERRA_CACHE_CONTROL, "permanent",
                            CA_PROP_MEDIA_ROLE, "event", nullptr);
        }
        ca_context_destroy(ca);
    }

    std::mutex                  m_mutex;
    std::condition_variable_any m_ready;
    std::optional<SNote>        m_next;
    std::jthread                m_thread; // last: it uses the others
};
static UP<CPlayer> g_player;

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    g_handle = handle;
    if (std::string{__hyprland_api_get_hash()} != __hyprland_api_get_client_hash())
        throw std::runtime_error("[furarchy-keysounds] built for a different Hyprland: rebuild it");

    g_cfg.sound  = makeShared<CIntValue>("plugin:keysounds:sound", "sound: 0 soft, 1 clicky, 2 typewriter, 3 drops", 0, SIntValueOptions{.min = 0, .max = 3});
    g_cfg.volume = makeShared<CIntValue>("plugin:keysounds:volume", "how loud, in percent", 60, SIntValueOptions{.min = 0, .max = 100});
    if (!HyprlandAPI::addConfigValueV2(handle, g_cfg.sound) || !HyprlandAPI::addConfigValueV2(handle, g_cfg.volume))
        throw std::runtime_error("[furarchy-keysounds] could not register its settings");

    g_player   = makeUnique<CPlayer>();
    g_listener = Event::bus()->m_events.input.keyboard.key.listen([](const IKeyboard::SKeyEvent& e, Event::SCallbackInfo&) {
        if (e.state != WL_KEYBOARD_KEY_STATE_PRESSED || g_cfg.volume->value() == 0 || g_pSessionLockManager->isSessionLocked())
            return;
        const bool BIG = e.keycode == KEY_ENTER || e.keycode == KEY_SPACE || e.keycode == KEY_BACKSPACE || e.keycode == KEY_KPENTER;
        g_player->play(g_cfg.sound->value(), BIG, g_cfg.volume->value());
    });
    return {"furarchy-keysounds", "A sound for every key", "FurArchy", "0.1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    g_listener.reset();
    g_player.reset(); // waits for the thread
    g_cfg = {};
}
