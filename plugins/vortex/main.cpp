// furarchy-vortex: open and close effects using Hyprland's public plugin
// interfaces (window transformers and fadeouts), no function hooks.
#include <algorithm>
#include <chrono>
#include <cstdio>
#include <format>
#include <utility>
#include <vector>

#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/animation/AnimationManager.hpp>
#include <hyprland/src/config/ConfigValue.hpp>
#include <hyprland/src/config/values/types/BoolValue.hpp>
#include <hyprland/src/config/values/types/ColorValue.hpp>
#include <hyprland/src/config/values/types/FloatValue.hpp>
#include <hyprland/src/config/values/types/IntValue.hpp>
#include <hyprland/src/desktop/state/FadingOutState.hpp>
#include <hyprland/src/desktop/state/WindowState.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/desktop/view/window/WindowEffectsController.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopManager.hpp>
#include <hyprland/src/managers/eventLoop/EventLoopTimer.hpp>
#include <hyprland/src/managers/fullscreen/FullscreenController.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/render/gl/GLFramebuffer.hpp>
#include <hyprland/src/render/transformer/TransformerList.hpp>

#include "vortex_gl.hpp"

using Clock = std::chrono::steady_clock;
using namespace Config::Values;
using Render::GL::g_pHyprOpenGL;

static HANDLE g_handle = nullptr;

static struct {
    SP<CBoolValue>  enabled;
    SP<CIntValue>   openMs, closeMs, budgetUs, openStyle, closeStyle, fps;
    SP<CFloatValue> twist, glow;
    SP<CColorValue> accent;
} g_cfg;

static std::vector<CHyprSignalListener>  g_listeners;
static SP<IPC::Socket1::SCommand>        g_command;

// What Den's tuner asked for: per cent of the frame rate, and no fine detail.
// Not a setting, so that a reload of the config can't write it down.
static struct {
    int  percent = 100;
    bool plain   = false;
    int  limit   = 240;
    int  floor   = 5;
} g_tune;

// Frames a second, or 0 for every frame of the screen.
static float frameRate(PHLMONITOR monitor) {
    const float SCREEN = monitor && monitor->m_refreshRate > 1.F ? monitor->m_refreshRate : 60.F;
    const float CAP    = std::min<float>(SCREEN, g_tune.limit);
    const float FULL   = g_cfg.fps->value() > 0 ? std::min<float>(g_cfg.fps->value(), CAP) : CAP;
    const float RATE   = std::max(FULL * g_tune.percent / 100.F, std::min<float>(FULL, g_tune.floor));
    return RATE >= SCREEN - 0.01F ? 0.F : RATE;
}

// Lets a tick through when the next frame is due.
struct SPace {
    Clock::time_point next = {};

    bool due(PHLMONITOR monitor) {
        const float RATE = frameRate(monitor);
        const auto  NOW  = Clock::now();
        if (RATE <= 0.F)
            return true;
        const auto STEP = std::chrono::duration_cast<Clock::duration>(std::chrono::duration<float>(1.F / RATE));
        // Half a tick early is closer than a whole one late.
        if (NOW + std::chrono::milliseconds(2) < next)
            return false;
        next = next < NOW - STEP ? NOW + STEP : next + STEP;
        return true;
    }
};

static float progressSince(Clock::time_point start, int ms) {
    return std::clamp(std::chrono::duration<float, std::milli>(Clock::now() - start).count() / std::max(ms, 1), 0.F, 1.F);
}

static GLuint fbID(const SP<Render::IFramebuffer>& fb) {
    const auto GLFB = dynamicPointerCast<Render::GL::CGLFramebuffer>(fb);
    return GLFB ? GLFB->getFBID() : 0;
}

// 6 is a surprise: another one each time.
static int chosen(const SP<CIntValue>& v) {
    const int S = v->value();
    if (S != 6)
        return S;
    // The upper bound includes 0, excluding the surprise selector itself.
    const int R = Clock::now().time_since_epoch().count() / 1000 % *v->m_max;
    return R < 6 ? R : R + 1;
}
static float seed() {
    return float(Clock::now().time_since_epoch().count() / 1000 % 997) / 997.F;
}

// Last opening frame. Reverse from here on quick dismissal, even if the
// window closes before its first draw.
struct SReveal {
    int   style;
    float seed;
    float remaining = 1.F;
    bool  detailed  = true;
};

static void applyLook(Vortex::SDraw& d, SReveal& reveal) {
    const auto C = g_cfg.accent->value();
    d.style      = reveal.style;
    d.seed       = reveal.seed;
    d.accent     = {((C >> 16) & 0xFF) / 255.F, ((C >> 8) & 0xFF) / 255.F, (C & 0xFF) / 255.F};
    d.twist      = g_cfg.twist->value();
    d.glow       = g_cfg.glow->value();
    // Once over budget, keep the lighter path until the next transition.
    // Toggling detail frame by frame makes the particle net flicker.
    const auto BUDGET = g_cfg.budgetUs->value();
    if (!BUDGET || g_tune.plain || Vortex::stats().recentUs > BUDGET)
        reveal.detailed = false;
    d.fringe = reveal.detailed;
}

// Asks for the next tick at a time, not at once: scheduling a frame makes
// Hyprland draw one, whether something changed or not.
static SP<CEventLoopTimer> g_alarm;
static Clock::time_point   g_alarmAt = Clock::time_point::max();

static void wakeAt(Clock::time_point when) {
    if (!g_alarm || when >= g_alarmAt)
        return;
    g_alarmAt = when;
    g_alarm->updateTimeout(std::max(std::chrono::duration_cast<std::chrono::milliseconds>(when - Clock::now()), std::chrono::milliseconds(1)));
}

static void nudge(PHLMONITOR monitor) {
    if (monitor)
        monitor->scheduleFrame(Aquamarine::IOutput::AQ_SCHEDULE_ANIMATION);
    if (Animation::mgr())
        Animation::mgr()->requestTick();
}

// Opening ------------------------------------------------------------------

static float openingProgress(int style, float remaining) {
    return style > 6 ? remaining : style ? remaining * remaining : remaining * remaining * remaining;
}

class CVortexTransformer : public Render::IWindowTransformer {
  public:
    CVortexTransformer(PHLWINDOWREF window) : m_window(window), m_start(Clock::now()), m_ms(g_cfg.openMs->value()), m_reveal{chosen(g_cfg.openStyle), seed()} {}

    Render::SWindowTransformBuffer transform(Render::CRenderContext& ctx, const Render::SWindowTransformBuffer& in, const Render::SWindowTransformContext& c) override {
        if (!m_active || c.standalone || c.renderingSnapshot || !c.monitor || !in.framebuffer || !in.framebuffer->getTexture())
            return in;

        // One spare pixel all round: what Hyprland expects back from a stage.
        const double SCALE  = c.monitor->m_scale;
        const CBox   CANVAS = Render::pixelBoxForLogical(c.outputBox.copy().expand(1.0 / SCALE), SCALE);
        if (CANVAS.empty())
            return in;

        const auto   OUT = g_pHyprRenderer->getWorkBuffer(ctx, CANVAS.size());
        const GLuint ID  = fbID(OUT);
        if (!OUT || !ID || ID == GLuint(-1))
            return in;

        const auto    TEX = in.framebuffer->getTexture();
        const CBox    WIN = c.currentBox.copy().scale(SCALE);
        // A client updating its own content can force extra compositor paints.
        // Keep the same transition position until the next effect tick.
        if (std::exchange(m_due, false))
            m_reveal.remaining = 1.F - progressSince(m_start, m_ms);
        Vortex::SDraw d;
        d.srcTexture     = TEX->m_texID;
        d.dstFramebuffer = ID;
        d.dstW           = CANVAS.w;
        d.dstH           = CANVAS.h;
        d.dstX           = CANVAS.x;
        d.dstY           = CANVAS.y;
        d.srcX           = in.box.x;
        d.srcY           = in.box.y;
        d.srcW           = TEX->m_size.x;
        d.srcH           = TEX->m_size.y;
        d.boxX           = WIN.x;
        d.boxY           = WIN.y;
        d.boxW           = WIN.w;
        d.boxH           = WIN.h;
        d.progress       = openingProgress(m_reveal.style, m_reveal.remaining);
        applyLook(d, m_reveal);
        Vortex::draw(d);
        return {.framebuffer = OUT, .box = CANVAS};
    }

    int  priority() const override { return 20; }
    bool active() const override { return m_active; }

    // Returns false once finished.
    bool tick() {
        const auto W = m_window.lock();
        if (!m_active || !W)
            return false;
        const auto MON  = W->m_monitor.lock();
        const bool OVER = progressSince(m_start, m_ms) >= 1.F;
        if (m_pace.due(MON) || OVER) {
            m_due = true;
            g_pHyprRenderer->damageWindow(W);
            nudge(MON);
        } else
            wakeAt(std::min(m_pace.next, m_start + std::chrono::milliseconds(m_ms)));
        if (OVER)
            m_active = false;
        return m_active;
    }
    SReveal stop() {
        m_active = false;
        return m_reveal;
    }

  private:
    PHLWINDOWREF      m_window;
    Clock::time_point m_start;
    int               m_ms     = 0;
    SReveal           m_reveal;
    SPace             m_pace;
    bool              m_due = true;
    bool              m_active = true;
};

// Closing ------------------------------------------------------------------

class CVortexFadeout : public Desktop::IFadeout {
  public:
    static SP<CVortexFadeout> create(PHLWINDOW w, SReveal reveal) {
        const auto MON = w->m_monitor.lock();
        if (!MON)
            return nullptr;
        const auto SNAP = g_pHyprRenderer->makeSnapshotFB(w);
        if (!SNAP || !SNAP->getTexture())
            return nullptr;

        auto f         = SP<CVortexFadeout>(new CVortexFadeout());
        f->m_mon       = MON;
        f->m_snapshot  = SNAP;
        f->m_workspace = w->m_workspace;
        f->m_source    = {
               .type          = Desktop::eFadeoutSource::WINDOW,
               .workspace     = w->m_workspace,
               .pinned        = w->isFloating() && (w->m_state & Desktop::View::WINDOW_STATE_PINNED),
               .noScreenShare = w->m_ruleApplicator->noScreenShare().valueOrDefault(),
        };
        f->m_floating  = w->isFloating();
        const auto& WS = Desktop::windowState()->windows();
        f->m_z         = std::distance(WS.begin(), std::ranges::find(WS, w));

        // Only the window's own pixels are drawn and damaged, not the monitor.
        const Vector2D POS  = w->position(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
        const Vector2D SIZE = w->size(Desktop::View::IGeometric::GEOMETRIC_CURRENT);
        f->m_global         = CBox{POS, SIZE}.expand(4);
        const CBox LOCAL    = CBox{POS - MON->m_position, SIZE};
        f->m_window         = LOCAL.copy().scale(MON->m_scale);
        f->m_canvas         = Render::pixelBoxForLogical(LOCAL.copy().expand(4), MON->m_scale);
        if (f->m_canvas.empty())
            return nullptr;

        f->m_framebuffer = g_pHyprRenderer->createFB("vortex");
        if (!f->m_framebuffer || !f->m_framebuffer->alloc(f->m_canvas.w, f->m_canvas.h, SNAP->m_drmFormat))
            return nullptr;
        f->m_framebuffer->setImageDescription(SNAP->imageDescription());
        f->m_ms     = g_cfg.closeMs->value();
        f->m_reveal = reveal;
        f->m_start  = Clock::now() - std::chrono::milliseconds(int(f->m_ms * reveal.remaining));
        f->render();
        return f;
    }
    ~CVortexFadeout() override {
        if (g_pHyprRenderer)
            g_pHyprRenderer->damageBox(m_global);
    }

    void render() {
        const auto    TEX = m_snapshot->getTexture();
        const float   T   = progressSince(m_start, m_ms);
        Vortex::SDraw d;
        d.srcTexture     = TEX->m_texID;
        d.dstFramebuffer = fbID(m_framebuffer);
        d.dstW           = m_canvas.w;
        d.dstH           = m_canvas.h;
        d.dstX           = m_canvas.x;
        d.dstY           = m_canvas.y;
        d.srcW           = TEX->m_size.x;
        d.srcH           = TEX->m_size.y;
        d.boxX           = m_window.x;
        d.boxY           = m_window.y;
        d.boxW           = m_window.w;
        d.boxH           = m_window.h;
        if (m_reveal.remaining > 0.F)
            d.progress = openingProgress(m_reveal.style, std::max(T, m_reveal.remaining));
        else
            d.progress = m_reveal.style > 6 ? T : T * T * (3.F - 2.F * T);
        applyLook(d, m_reveal);
        Vortex::draw(d);
    }
    void tick() {
        const auto MON = m_mon.lock();
        if (m_pace.due(MON) || done()) {
            m_due = true;
            g_pHyprRenderer->damageBox(m_global);
            nudge(MON);
        } else
            wakeAt(std::min(m_pace.next, m_start + std::chrono::milliseconds(m_ms)));
    }
    // Whether there is a new picture to make since the last one.
    bool take() { return std::exchange(m_due, false); }

    PHLMONITORREF          monitor() const override { return m_mon; }
    Desktop::eFadeoutPlane plane() const override { return m_floating ? Desktop::FADEOUT_PLANE_WINDOW_FLOATING : Desktop::FADEOUT_PLANE_WINDOW_TILED; }
    int                    zIndex() const override { return m_z; }
    CBox                   renderBox() const override { return m_canvas; }
    float                  alpha() const override { return done() ? 0.F : 1.F; }
    bool                   done() const override { return progressSince(m_start, m_ms) >= 1.F; }

    Vector2D               position(eGeometricValueType) const override { return m_global.pos(); }
    Vector2D               size(eGeometricValueType) const override { return m_global.size(); }
    CBox                   geometricBox(eGeometricValueType) const override { return m_global; }
    void                   finishAnimation() override { m_ms = 0; }

  private:
    CVortexFadeout() = default;

    PHLMONITORREF            m_mon;
    SP<Render::IFramebuffer> m_snapshot;
    CBox                     m_global, m_window, m_canvas;
    Clock::time_point        m_start;
    int                      m_ms = 0, m_z = 0;
    SReveal                  m_reveal{};
    SPace                    m_pace;
    bool                     m_floating = false, m_due = false;
};

static std::vector<WP<CVortexFadeout>> g_closing;
static std::vector<PHLWINDOWREF>       g_opening;
static std::vector<PHLWINDOWREF>       g_muted; // stock close animation switched off by us

// Events -------------------------------------------------------------------

static bool wants(PHLWINDOW w) {
    static const auto ANIMATIONS = CConfigValue<Config::INTEGER>("animations:enabled");
    if (!w || !*ANIMATIONS || !g_cfg.enabled->value() || !g_tune.percent || !w->m_ruleApplicator || w->m_ruleApplicator->noAnim().valueOrDefault())
        return false;
    if (w->backend().traits().suggestsNoBorder || w->isHidden()) // menus, tooltips
        return false;
    const auto SIZE = w->size(Desktop::View::IGeometric::GEOMETRIC_GOAL);
    return SIZE.x >= 80 && SIZE.y >= 80 && !Fullscreen::controller()->isFullscreen(w, Fullscreen::FSMODE_FULLSCREEN); // maximized is fine
}

static void setMuted(PHLWINDOW w, bool muted) {
    using namespace Desktop::Types;
    if (muted)
        w->m_ruleApplicator->noAnimOverride(COverridableVar<bool>(true, PRIORITY_SET_PROP));
    else
        w->m_ruleApplicator->noAnimOverride(COverridableVar<bool>());
}

static void onOpen(PHLWINDOW w) {
    if (!wants(w))
        return;
    w->effects().transformers()->emplace<CVortexTransformer>(PHLWINDOWREF{w});
    g_opening.emplace_back(w);
    g_pHyprRenderer->damageWindow(w);
    nudge(w->m_monitor.lock());
}

static void onClose(PHLWINDOW w) {
    if (!wants(w) || !g_pHyprRenderer->shouldRenderWindow(w))
        return;
    auto reveal = SReveal{chosen(g_cfg.closeStyle), seed(), 0.F};
    if (auto* T = w->effects().transformers()->get<CVortexTransformer>(); T && T->active())
        reveal = T->stop();
    g_pHyprOpenGL->makeEGLCurrent();
    const auto F = CVortexFadeout::create(w, reveal);
    if (!F)
        return; // Hyprland's own animation plays instead
    setMuted(w, true);
    g_muted.emplace_back(w);
    Desktop::fadingOutState()->add(F);
    g_closing.emplace_back(F);
    F->tick();
}

static void onTick() {
    std::erase_if(g_opening, [](const auto& ref) {
        const auto W = ref.lock();
        if (!W)
            return true;
        auto* T = W->effects().transformers()->template get<CVortexTransformer>();
        if (T && T->tick())
            return false;
        W->effects().transformers()->removeInactive();
        return true;
    });
    std::erase_if(g_closing, [](const auto& ref) {
        const auto F = ref.lock();
        if (F)
            F->tick();
        return !F;
    });
}

static void onPreRender(PHLMONITOR monitor) {
    for (const auto& ref : g_closing) {
        const auto F = ref.lock();
        if (!F || F->monitor() != monitor || F->done() || !F->take())
            continue;
        g_pHyprOpenGL->makeEGLCurrent();
        F->render();
    }
}

static std::string report() {
    const auto& S = Vortex::stats();
    return std::format("vortex: {}\n  running:    {} opening, {} closing\n  draws:      {} ({} simplified)\n"
                       "  GPU per draw: avg {:.0f} us, recent {:.0f} us, worst {:.0f} us ({} timed)\n  budget:     {} us\n"
                       "  frames:     {} a second, tuned to {}%{}\n"
                       "  limits:     {} fps max, {} fps floor\n",
                       g_cfg.enabled->value() ? "on" : "off", g_opening.size(), g_closing.size(), S.draws, S.simplified, S.avgUs, S.recentUs, S.maxUs, S.samples,
                       g_cfg.budgetUs->value(), g_cfg.fps->value() ? std::to_string(g_cfg.fps->value()) : "all", g_tune.percent, g_tune.plain ? ", without fine detail" : "",
                       g_tune.limit, g_tune.floor);
}

// vortex tune PERCENT plain|full [CAP FLOOR]. Short commands restore default bounds.
static void tune(const std::string& words) {
    int  percent = 100, limit = 240, floor = 5;
    char how[8]  = {};
    if (sscanf(words.c_str(), "%d %7s %d %d", &percent, how, &limit, &floor) < 1)
        return;
    g_tune = {.percent = std::clamp(percent, 0, 100), .plain = std::string_view{how} == "plain",
              .limit = std::clamp(limit, 1, 240), .floor = std::clamp(floor, 1, 60)};
}

// Plugin -------------------------------------------------------------------

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    g_handle = handle;
    g_tune   = {};
    if (std::string{__hyprland_api_get_hash()} != __hyprland_api_get_client_hash())
        throw std::runtime_error("[furarchy-vortex] built for a different Hyprland: rebuild it");

    g_cfg.enabled  = makeShared<CBoolValue>("plugin:vortex:enabled", "vortex window open/close effect", true);
    g_cfg.openMs   = makeShared<CIntValue>("plugin:vortex:open_ms", "opening time in ms", 640, SIntValueOptions{.min = 1, .max = 5000});
    g_cfg.closeMs  = makeShared<CIntValue>("plugin:vortex:close_ms", "closing time in ms", 420, SIntValueOptions{.min = 1, .max = 5000});
    g_cfg.budgetUs = makeShared<CIntValue>("plugin:vortex:budget_us", "GPU time per draw above which the effect simplifies", 1500, SIntValueOptions{.min = 0, .max = 100000});
    g_cfg.openStyle  = makeShared<CIntValue>("plugin:vortex:open_style", "opening: 0 vortex, 1 burn, 2 dust, 3 glitch, 4 tv, 5 tiles, 6 surprise, 7 hologram, 8 particles, 9 decode, 10 iris, 11 fold, 12 circuit, 13 veil", 7, SIntValueOptions{.min = 0, .max = 13});
    g_cfg.closeStyle = makeShared<CIntValue>("plugin:vortex:close_style", "closing: as open_style", 7, SIntValueOptions{.min = 0, .max = 13});
    g_cfg.fps      = makeShared<CIntValue>("plugin:vortex:fps", "frames per second, 0 for every frame of the screen", 0, SIntValueOptions{.min = 0, .max = 240});
    g_cfg.twist    = makeShared<CFloatValue>("plugin:vortex:twist", "how far the core turns, in radians", 7.F, SFloatValueOptions{.min = -40.F, .max = 40.F});
    g_cfg.glow     = makeShared<CFloatValue>("plugin:vortex:glow", "neon strength", 1.F, SFloatValueOptions{.min = 0.F, .max = 3.F});
    g_cfg.accent   = makeShared<CColorValue>("plugin:vortex:accent", "neon colour", 0xFF00E0F0);

    bool ok = true;
    for (const SP<IValue>& v : std::initializer_list<SP<IValue>>{g_cfg.enabled, g_cfg.openMs, g_cfg.closeMs, g_cfg.budgetUs, g_cfg.openStyle, g_cfg.closeStyle, g_cfg.fps, g_cfg.twist, g_cfg.glow, g_cfg.accent})
        ok = HyprlandAPI::addConfigValueV2(handle, v) && ok;
    if (!ok)
        throw std::runtime_error("[furarchy-vortex] could not register its settings");

    g_pHyprOpenGL->makeEGLCurrent();
    std::string error;
    if (!Vortex::init(error))
        throw std::runtime_error("[furarchy-vortex] " + error);

    g_alarmAt = Clock::time_point::max();
    g_alarm   = makeShared<CEventLoopTimer>(
        std::nullopt,
        [](SP<CEventLoopTimer> self, void*) {
            self->updateTimeout(std::nullopt);
            g_alarmAt = Clock::time_point::max();
            if (Animation::mgr())
                Animation::mgr()->requestTick();
        },
        nullptr);
    g_pEventLoopManager->addTimer(g_alarm);

    auto& EV = Event::bus()->m_events;
    g_listeners.emplace_back(EV.window.openEarly.listen([](PHLWINDOW w) {
        // A window we muted on close is being mapped again.
        if (std::erase_if(g_muted, [&](const auto& r) { return r.expired() || r.lock() == w; }) && w->m_ruleApplicator)
            setMuted(w, false);
    }));
    g_listeners.emplace_back(EV.window.openLate.listen([](PHLWINDOW w) { onOpen(w); }));
    g_listeners.emplace_back(EV.window.close.listen([](PHLWINDOW w) { onClose(w); }));
    g_listeners.emplace_back(EV.tick.listen([] { onTick(); }));
    g_listeners.emplace_back(EV.render.pre.listen([](PHLMONITOR m) { onPreRender(m); }));

    g_command = HyprlandAPI::registerHyprCtlCommand(handle,
                                                    IPC::Socket1::SCommand{
                                                        .name    = "vortex",
                                                        .match   = IPC::Socket1::COMMAND_MATCH_PREFIX,
                                                        .handler = [](const IPC::Socket1::SRequest& r) -> IPC::Socket1::SResponse {
                                                            if (r.command.contains("reset"))
                                                                Vortex::resetStats();
                                                            if (const auto AT = r.command.find("tune "); AT != std::string::npos)
                                                                tune(r.command.substr(AT + 5));
                                                            return report();
                                                        },
                                                    });
    return {"furarchy-vortex", "Window opening and closing effects", "FurArchy", "0.5.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    // Nothing of ours may outlive the library: no vtables, no callbacks.
    g_listeners.clear();
    if (g_alarm && g_pEventLoopManager)
        g_pEventLoopManager->removeTimer(g_alarm);
    g_alarm.reset();
    if (g_command)
        HyprlandAPI::unregisterHyprCtlCommand(g_handle, g_command);
    g_command.reset();
    for (const auto& W : Desktop::windowState()->windows()) {
        if (!W)
            continue;
        while (auto* T = W->effects().transformers()->get<CVortexTransformer>()) {
            T->stop();
            W->effects().transformers()->removeInactive();
        }
        g_pHyprRenderer->damageWindow(W);
    }
    Desktop::fadingOutState()->clear();
    g_closing.clear();
    g_opening.clear();
    g_muted.clear();
    g_cfg = {};
    g_pHyprOpenGL->makeEGLCurrent();
    Vortex::destroy();
}
