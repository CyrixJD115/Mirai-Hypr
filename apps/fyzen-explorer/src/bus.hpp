#pragma once
#include <QCoreApplication>
#include <QFileInfo>
#include <QJSValue>
#include <QJsonArray>
#include <QJsonDocument>
#include <QProcess>
#include <QQuickWindow>
#include <QtDBus>

inline const QString fmName = "org.freedesktop.FileManager1";
inline const QString fmPath = "/org/freedesktop/FileManager1";

// Keep the single-instance endpoint separate from the opt-in FileManager1
// service. Registering a name never replaces an existing desktop owner.
class FileManager : public QObject {
  Q_OBJECT
  Q_CLASSINFO("D-Bus Interface", "org.freedesktop.FileManager1")
public:
  std::function<void(QStringList, QString, bool, bool)> open;
public slots:
  void ShowFolders(QStringList urls, QString token) {
    open(urls, token, false, false);
  }
  void ShowItems(QStringList urls, QString token) {
    open(urls, token, false, true);
  }
  void ShowItemProperties(QStringList urls, QString token) {
    open(urls, token, true, true);
  }
};

// Run under hyprland-session.target. Keep just the bus connection alive when
// all windows close. Never install a user-wide D-Bus activation override.
inline int hyprlandService(QCoreApplication &app) {
  const auto desktops = qEnvironmentVariable("XDG_CURRENT_DESKTOP").split(':');
  const auto signature = qEnvironmentVariable("HYPRLAND_INSTANCE_SIGNATURE");
  if (!desktops.contains("Hyprland", Qt::CaseInsensitive) ||
      signature.isEmpty() ||
      !QFileInfo::exists(qEnvironmentVariable("XDG_RUNTIME_DIR") + "/hypr/" +
                         signature + "/.socket.sock"))
    return 0;

  FileManager manager;
  manager.open = [exe = app.applicationFilePath()](
                     QStringList urls, QString token, bool properties,
                     bool selectItems) {
    QProcess child;
    child.setProgram(exe);
    if (!token.isEmpty()) {
      auto env = QProcessEnvironment::systemEnvironment();
      env.insert("XDG_ACTIVATION_TOKEN", token);
      child.setProcessEnvironment(env);
    }
    QStringList args;
    if (selectItems)
      args << (properties ? "--properties" : "--select");
    args << "--" << urls;
    child.setArguments(args);
    if (!child.startDetached())
      qWarning() << "Could not launch Fyzen Explorer:" << child.errorString();
  };
  auto bus = QDBusConnection::sessionBus();
  if (!bus.registerObject(fmPath, &manager, QDBusConnection::ExportAllSlots))
    return 1;
  using Bus = QDBusConnectionInterface;
  auto reply = bus.interface()->registerService(fmName, Bus::QueueService);
  if (!reply.isValid() || reply.value() == Bus::ServiceNotRegistered)
    return 1;
  if (reply.value() == Bus::ServiceQueued)
    qInfo("Waiting for the current FileManager1 owner to exit");
  return app.exec();
}

class Instance : public QObject {
  Q_OBJECT
  Q_CLASSINFO("D-Bus Interface", "org.furarchy.FyzenExplorer")
  const QString name = "org.furarchy.FyzenExplorer",
                path = "/org/furarchy/FyzenExplorer";
  QDBusConnection bus = QDBusConnection::sessionBus();
  FileManager manager;
  bool serving = false;

public:
  QQuickWindow *window = nullptr;
  QObject *controller = nullptr;

  bool forwarded(const QStringList &paths, bool service, bool selectItems,
                 bool properties, bool settings) {
    if (!bus.isConnected())
      return false;
    if (!bus.registerService(name)) {
      auto request = [&](QString method, QVariantList args) {
        auto msg = QDBusMessage::createMethodCall(name, path, name, method);
        msg.setArguments(args);
        return bus.call(msg, QDBus::Block, 5000);
      };
      if (service &&
          QDBusReply<bool>(request("ServeFileManager", {})).value() &&
          paths.isEmpty())
        return true;
      const auto token = qEnvironmentVariable(
          "XDG_ACTIVATION_TOKEN", qEnvironmentVariable("DESKTOP_STARTUP_ID"));
      if (selectItems) {
        auto msg = QDBusMessage::createMethodCall(
            name, fmPath, fmName, properties ? "ShowItemProperties" : "ShowItems");
        msg << paths << token;
        return bus.call(msg, QDBus::Block, 5000).type() ==
               QDBusMessage::ReplyMessage;
      }
      auto data = QJsonDocument(QJsonArray::fromStringList(paths))
                      .toJson(QJsonDocument::Compact);
      auto opened = request("Open", {QString::fromUtf8(data), token});
      if (settings && opened.type() == QDBusMessage::ReplyMessage)
        return request("Preferences", {}).type() == QDBusMessage::ReplyMessage;
      return opened.type() == QDBusMessage::ReplyMessage;
    }
    manager.open = [this, reuse = service && paths.isEmpty()](
                       QStringList urls, QString token, bool properties,
                       bool selectItems) mutable {
      if (!window || !controller)
        return;
      QMetaObject::invokeMethod(controller, "receive", Q_ARG(QVariant, urls),
                                Q_ARG(QVariant, properties),
                                Q_ARG(QVariant, reuse),
                                Q_ARG(QVariant, selectItems));
      reuse = false;
      if (!token.isEmpty())
        qputenv("XDG_ACTIVATION_TOKEN", token.toUtf8());
      if (window->visibility() == QWindow::Minimized)
        window->showNormal();
      window->show();
      window->raise();
      window->requestActivate();
    };
    bus.registerObject(path, this, QDBusConnection::ExportAllSlots);
    // The private name accepts selection requests even when another process
    // owns the public FileManager1 name.
    bus.registerObject(fmPath, &manager, QDBusConnection::ExportAllSlots);
    if (service && !ServeFileManager())
      qWarning("FileManager1 is already in use");
    return false;
  }
public slots:
  void Preferences() {
    if (window)
      QMetaObject::invokeMethod(window, "openSettings");
  }
  bool ServeFileManager() {
    if (serving)
      return true;
    serving = bus.registerService(fmName);
    return serving;
  }
  void Open(QString json, QString token) {
    manager.open(
        QJsonDocument::fromJson(json.toUtf8()).toVariant().toStringList(),
        token, false, false);
  }
  QString State() {
    QVariant result;
    if (controller)
      QMetaObject::invokeMethod(controller, "stateSnapshot",
                                Q_RETURN_ARG(QVariant, result));
    return result.toString();
  }
};
#include "bus.hpp.moc"
