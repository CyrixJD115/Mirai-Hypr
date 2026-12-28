#include "bus.hpp"
#include "fyzen-explorer/src/qt.rs.h"
#include "images.hpp"
#include "model.hpp"
#include "portal.hpp"
#include "terminal.hpp"
#ifdef FYZEN_WINDOWSYSTEM
#include <KWindowSystem>
#endif
#include <QClipboard>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileSystemWatcher>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QJsonObject>
#include <QMimeData>
#include <QQmlApplicationEngine>
#include <QQmlComponent>
#include <QQmlContext>
#include <QThread>
#include <QThreadPool>
#include <QTimer>
#include <QUuid>

static QString from(rust::Str s) {
  return QString::fromUtf8(s.data(), s.size());
}
static rust::Str view(const QByteArray &a) {
  return {a.constData(), size_t(a.size())};
}

rust::Vec<rust::String> mime_info(rust::Str input) {
  auto path = from(input);
  thread_local QMimeDatabase db;
  QFileInfo file(path);
  auto mime = file.isDir() ? db.mimeTypeForName("inode/directory")
              : file.isSymLink() && !file.exists()
                  ? db.mimeTypeForName("inode/symlink")
                  : db.mimeTypeForFile(path, QMimeDatabase::MatchExtension);
  if (mime.isDefault() && file.isFile() && file.size() > 0)
    mime = db.mimeTypeForFile(path);
  rust::Vec<rust::String> info;
  for (auto s :
       {mime.name(), mime.comment(), mime.iconName(), mime.genericIconName()})
    info.push_back(s.toStdString());
  return info;
}
rust::Vec<int32_t> dimensions(rust::Str input) {
  auto size = QImageReader(from(input)).size();
  return {size.width(), size.height()};
}

static thread_local std::atomic_bool *stop = nullptr;
static thread_local std::function<void(QVariant)> report;
bool is_cancelled() { return stop && stop->load(); }
void send_partial(rust::Str result) {
  if (report && !is_cancelled())
    report(QJsonDocument::fromJson(QByteArray(result.data(), result.size()))
               .toVariant());
}

static QJsonArray invoke(const QByteArray &method, const QByteArray &args) {
  auto result = dispatch(view(method), view(args));
  return QJsonDocument::fromJson(
             QByteArray::fromRawData(result.data(), result.size()))
      .array();
}
static QByteArray serialize(const QVariantList &args) {
  return QJsonDocument(QJsonArray::fromVariantList(args))
      .toJson(QJsonDocument::Compact);
}

class Native : public QObject {
  Q_OBJECT
  Q_PROPERTY(QVariantMap clipboard READ clipboard NOTIFY clipboardChanged)
  QFileSystemWatcher watcher;
  QHash<QString, int> watches;
  QThreadPool workers;
  int counter = 0;
  QHash<int, std::shared_ptr<std::atomic_bool>> jobs;
  IconThemes icons;

public:
  Thumbnails *thumbs = nullptr;
  Native() {
    workers.setMaxThreadCount(std::clamp(QThread::idealThreadCount(), 3, 8));
    connect(QGuiApplication::clipboard(), &QClipboard::dataChanged, this,
            &Native::clipboardChanged);
    connect(&watcher, &QFileSystemWatcher::directoryChanged, this,
            &Native::changed);
    connect(&watcher, &QFileSystemWatcher::fileChanged, this,
            [this](const QString &path) {
              // Atomic replacement can drop the watch, even for identical data.
              if (watches.contains(path) && QFileInfo::exists(path) &&
                  !watcher.files().contains(path))
                watcher.addPath(path);
              emit changed(path);
            });
  }
  ~Native() {
    for (auto &job : std::as_const(jobs))
      *job = true;
    workers.clear();
    workers.waitForDone();
  }
  Q_INVOKABLE QVariant call(const QString &method, const QVariantList &args) {
    auto result = invoke(method.toUtf8(), serialize(args));
    if (result.size() > 1)
      emit error(result.at(1).toString());
    return result.at(0).toVariant();
  }
  Q_INVOKABLE int run(const QString &method, const QVariantList &args) {
    int id = ++counter;
    auto flag = std::make_shared<std::atomic_bool>(false);
    jobs.insert(id, flag);
    workers.start([this, id, flag, m = method.toUtf8(), a = serialize(args)]() {
      stop = flag.get();
      report = [this, id, flag](QVariant value) {
        QMetaObject::invokeMethod(
            this,
            [this, id, flag, value] {
              if (!*flag)
                emit partial(id, value);
            },
            Qt::QueuedConnection);
      };
      auto result = *flag ? QJsonArray() : invoke(m, a);
      report = {};
      stop = nullptr;
      QMetaObject::invokeMethod(
          this,
          [this, id, result, flag] {
            jobs.remove(id);
            if (!*flag)
              emit finished(id, result.at(0).toVariant(),
                            result.at(1).toString());
          },
          Qt::QueuedConnection);
    });
    return id;
  }
  Q_INVOKABLE void cancel(int id) {
    if (auto flag = jobs.value(id))
      *flag = true;
  }
  Q_INVOKABLE void watch(const QString &path) {
    if (!path.isEmpty() && ++watches[path] == 1)
      watcher.addPath(path);
  }
  Q_INVOKABLE void unwatch(const QString &path) {
    auto i = watches.find(path);
    if (i != watches.end() && --i.value() <= 0) {
      watches.erase(i);
      watcher.removePath(path);
    }
  }
  Q_INVOKABLE void colors(QColor base, QColor accent) {
    thumbs->colors(base, accent);
  }
  Q_INVOKABLE QStringList iconThemes() const { return icons.available(); }
  Q_INVOKABLE QString systemIcons() const { return icons.systemName(); }
  Q_INVOKABLE QString useIcons(const QString &name) const {
    return icons.select(name);
  }
  Q_INVOKABLE bool hasIcon(const QString &name) const {
    return QIcon::hasThemeIcon(name);
  }
  Q_INVOKABLE QString iconFile(const QString &path) const {
    const QFileInfo file(path);
    if (!file.isAbsolute() || !file.isFile() || file.size() > 16 * 1024 * 1024)
      return {};
    return QUrl::fromLocalFile(path).toString(QUrl::FullyEncoded);
  }
  Q_INVOKABLE QString token() {
    return QUuid::createUuid().toString(QUuid::Id128);
  }
  Q_INVOKABLE QVariantMap modifiers() {
    auto keys = QGuiApplication::queryKeyboardModifiers();
    return {{"ctrl", keys.testFlag(Qt::ControlModifier)},
            {"shift", keys.testFlag(Qt::ShiftModifier)},
            {"alt", keys.testFlag(Qt::AltModifier)}};
  }
  Q_INVOKABLE QString uri(const QString &path) {
    return QUrl::fromLocalFile(path).toString(QUrl::FullyEncoded);
  }
  Q_INVOKABLE QString local(const QString &url) {
    if (url.startsWith('/'))
      return url;
    QUrl u(url);
    return u.isLocalFile() && u.host().isEmpty() ? u.toLocalFile() : QString();
  }
  Q_INVOKABLE void copy(const QStringList &paths, const QString &mode) {
    auto clipboard = QGuiApplication::clipboard();
    if (mode == "clear") {
      clipboard->clear();
      return;
    }
    if (mode == "text") {
      clipboard->setText(paths.join('\n'));
      return;
    }
    if (paths.isEmpty())
      return;
    auto data = new QMimeData;
    QList<QUrl> urls;
    QByteArray gnome = mode == "cut" ? "cut" : "copy";
    for (const auto &path : paths) {
      urls << QUrl::fromLocalFile(path);
      gnome += '\n' + urls.last().toEncoded();
    }
    data->setUrls(urls);
    data->setText(paths.join('\n'));
    data->setData("application/x-kde-cutselection", mode == "cut" ? "1" : "0");
    data->setData("x-special/gnome-copied-files", gnome);
    clipboard->setMimeData(data);
  }
  QVariantMap clipboard() const {
    const auto *data = QGuiApplication::clipboard()->mimeData();
    bool cut = false;
    QStringList paths;
    if (data) {
      for (auto url : data->urls())
        if (url.isLocalFile() && url.host().isEmpty())
          paths << url.toLocalFile();
      cut = data->data("application/x-kde-cutselection").trimmed() == "1";
      if (data->hasFormat("x-special/gnome-copied-files")) {
        auto lines = data->data("x-special/gnome-copied-files").split('\n');
        cut = lines.takeFirst().trimmed() == "cut";
        if (paths.isEmpty())
          for (auto line : lines) {
            auto url = QUrl::fromEncoded(line.trimmed());
            if (url.isLocalFile() && url.host().isEmpty())
              paths << url.toLocalFile();
          }
      }
    }
    return {{"modo", paths.isEmpty() ? ""
                     : cut           ? "recortar"
                                     : "copiar"},
            {"quantidade", int(paths.size())},
            {"caminhos", paths}};
  }
signals:
  void error(QString message);
  void clipboardChanged();
  void changed(QString path);
  void failedThumbnail(QString path);
  void finished(int token, QVariant result, QString error);
  void partial(int token, QVariant result);
};
#include "qt.cpp.moc"

// Decide before creating the window. A new process (--no-dbus) can still be
// on Hyprland, and a Den theme can be present on another desktop.
static bool hyprlandWindow() {
  const auto platform = QGuiApplication::platformName();
  if (!platform.startsWith("wayland") && platform != "xcb")
    return false;

  // A nested Wayland session can inherit the outer desktop's environment.
  const auto signature = qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE");
  const auto runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
  const auto display = qEnvironmentVariable("WAYLAND_DISPLAY");
  if (!signature.isEmpty() && !runtime.isEmpty() && !display.isEmpty()) {
    QFile lock(runtime + "/hypr/" + signature + "/hyprland.lock");
    if (lock.open(QIODevice::ReadOnly)) {
      lock.readLine(64); // PID
      const auto socket = QString::fromUtf8(lock.readLine(256).trimmed());
      if (!socket.isEmpty())
        return QDir(runtime).absoluteFilePath(display) ==
               QDir(runtime).absoluteFilePath(socket);
    }
  }
  const auto desktop = qEnvironmentVariable(
      "XDG_CURRENT_DESKTOP", qEnvironmentVariable("XDG_SESSION_DESKTOP"));
  return desktop.split(':').contains("Hyprland", Qt::CaseInsensitive);
}

// Each request gets its own model, QML singletons and watchers. Keep the
// image providers alive until the request's window has been destroyed.
class WindowContext : public QObject {
  Native native;
  QQmlApplicationEngine engine;

public:
  QObject *controller = nullptr;
  explicit WindowContext(QObject *parent = nullptr) : QObject(parent) {}
  QQuickWindow *load(const QVariantMap &options, ChooserRequest *request = nullptr) {
    native.thumbs = new Thumbnails;
    native.thumbs->failed = [this](QString path) { emit native.failedThumbnail(path); };
    engine.addImageProvider("miniatura", native.thumbs);
    engine.addImageProvider("icone", new Icons);
    auto ctx = engine.rootContext();
    ctx->setContextProperty("Native", &native);
    ctx->setContextProperty("opcoes", options);
    if (request) {
      ctx->setContextProperty("chooser", request);
      ctx->setContextProperty("pickerOptions", request->options());
    }
    const QString prefix = "qrc:/qml/views/";
    QQmlComponent backend(&engine, QUrl(prefix + "App.qml"));
    controller = backend.create();
    if (!controller) {
      qCritical() << backend.errors();
      return nullptr;
    }
    controller->setParent(&engine);
    ctx->setContextProperty("arquivos", controller);
    engine.load(QUrl(prefix + (request ? "Picker.qml" : "Main.qml")));
    if (engine.rootObjects().isEmpty())
      return nullptr;
    return qobject_cast<QQuickWindow *>(engine.rootObjects().first());
  }
};

int launch(rust::Str input) {
  int argc = 1;
  char name[] = "fyzen-explorer";
  char *argv[] = {name, nullptr};
  auto options = QJsonDocument::fromJson(QByteArray(input.data(), input.size()))
                     .object()
                     .toVariantMap();
  if (options["hyprlandService"].toBool()) {
    QCoreApplication service(argc, argv);
    return hyprlandService(service);
  }
  QLocale::setDefault(QLocale(QLocale::English, QLocale::UnitedStates));
  QGuiApplication app(argc, argv);
  options["hyprland"] = hyprlandWindow();
  QGuiApplication::setApplicationName(name);
  QGuiApplication::setApplicationDisplayName("Fyzen Explorer");
  const bool portal = options["portal"].toBool();
  QGuiApplication::setDesktopFileName(portal ? "org.furarchy.FyzenExplorer.Picker"
                                              : "org.furarchy.FyzenExplorer");
  Q_INIT_RESOURCE(assets);
  Q_INIT_RESOURCE(fyzen);
  Instance instance;
  if (!portal && !options["standalone"].toBool() &&
      instance.forwarded(options["paths"].toStringList(),
                         options["service"].toBool(), options["select"].toBool(),
                         options["properties"].toBool(), options["settings"].toBool()))
    return 0;
  for (auto f : QDir(":/assets/fonts").entryList({"*.ttf"}, QDir::Files))
    QFontDatabase::addApplicationFont(":/assets/fonts/" + f);
  QIcon::setFallbackThemeName("breeze-dark");
  if (QIcon::themeName().isEmpty() || QIcon::themeName() == "hicolor" ||
      app.platformName() == "offscreen" || app.platformName() == "minimal") {
    for (auto theme : {"CyberKDE", "breeze-dark", "breeze", "Adwaita"}) {
      bool found = false;
      for (auto dir : QIcon::themeSearchPaths())
        if (QFile::exists(dir + "/" + theme + "/index.theme")) {
          found = true;
          break;
        }
      if (found) {
        QIcon::setThemeName(theme);
        break;
      }
    }
  }
  app.setWindowIcon(QIcon(":/assets/org.furarchy.FyzenExplorer.svg"));
  qmlRegisterType<FileModel>("Fyzen.Explorer", 1, 0, "FileModel");
  qmlRegisterType<Terminal>("Fyzen.Explorer", 1, 0, "Terminal");
  if (portal) {
    app.setQuitOnLastWindowClosed(false);
    return runPortal(app, [options](ChooserRequest *request) {
      auto ui = new WindowContext(request);
      auto window = ui->load(options, request);
      if (!window) {
        request->cancel();
        return;
      }
      QObject::connect(request, &ChooserRequest::finished, window, &QWindow::hide);
#ifdef FYZEN_WINDOWSYSTEM
      const auto parent = request->options().value("parentWindow").toString();
      if (parent.startsWith("wayland:") && KWindowSystem::isPlatformWayland())
        KWindowSystem::setMainWindow(window, parent.mid(8));
      else if (parent.startsWith("x11:") && KWindowSystem::isPlatformX11())
        KWindowSystem::setMainWindow(window, WId(parent.mid(4).toULongLong(nullptr, 16)));
#endif
      window->show();
      window->requestActivate();
    });
  }
  WindowContext ui;
  auto window = ui.load(options);
  if (!window)
    return 1;
  instance.controller = ui.controller;
  instance.window = window;
  auto script = options["script"].toString();
  if (!script.isEmpty())
    QTimer::singleShot(1200, window, [window, script] {
      window->setProperty("roteiroJs", script);
    });
  auto capture = options["capture"].toString();
  if (!capture.isEmpty())
    QTimer::singleShot(options["wait"].toInt(), window, [window, capture] {
      auto image = window->grabWindow();
      if (!image.save(capture, "PNG")) {
        qCritical() << "Could not save" << capture;
        QCoreApplication::exit(1);
      } else
        QCoreApplication::quit();
    });
  return app.exec();
}
