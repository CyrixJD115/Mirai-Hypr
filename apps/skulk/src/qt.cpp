#include "qt.hpp"
#include "skulk/src/qt.rs.h"
#include <QClipboard>
#include <QDir>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QIcon>
#include <QJsonDocument>
#include <QJsonObject>
#include <QPointer>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQmlExpression>
#include <QQuickWindow>
#include <QTimer>

// Between QML and Rust: lines of JSON, both ways.
class Native : public QObject {
  Q_OBJECT
public:
  Q_INVOKABLE void say(const QString &line) {
    const auto b = line.toUtf8();
    ::say(rust::Str(b.constData(), size_t(b.size())));
  }
  Q_INVOKABLE void begin() { ::begin(); }
  Q_INVOKABLE void copy(const QString &text) {
    QGuiApplication::clipboard()->setText(text);
  }
signals:
  void line(QString line);
};
#include "qt.cpp.moc"

static QPointer<Native> native;

// Called on Rust's thread. The event is queued on the application, which
// outlives that thread's use of it, and looks for the receiver only there.
void deliver(rust::Str text) {
  const auto copy = QString::fromUtf8(text.data(), qsizetype(text.size()));
  if (auto app = QCoreApplication::instance())
    QMetaObject::invokeMethod(
        app, [copy] { if (native) emit native->line(copy); },
        Qt::QueuedConnection);
}

int launch(rust::Str input) {
  int argc = 1;
  char name[] = "skulk";
  char *argv[] = {name, nullptr};
  const auto options =
      QJsonDocument::fromJson(QByteArray(input.data(), qsizetype(input.size()))).object();
  QLocale::setDefault(QLocale(QLocale::English, QLocale::UnitedStates));
  QGuiApplication app(argc, argv);
  app.setApplicationName(name);
  app.setApplicationDisplayName("Skulk");
  app.setDesktopFileName("org.furarchy.Skulk");
  Q_INIT_RESOURCE(assets);
  Q_INIT_RESOURCE(skulk);
  for (const auto &f : QDir(":/fonts").entryList({"*.ttf"}, QDir::Files))
    QFontDatabase::addApplicationFont(":/fonts/" + f);
  app.setWindowIcon(QIcon(":/assets/org.furarchy.Skulk.svg"));
  Native bridge;
  native = &bridge;
  int code = 1;
  {
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty("Native", &bridge);
    engine.rootContext()->setContextProperty("options", options.toVariantMap());
    engine.load(QUrl("qrc:/qml/Main.qml"));
    if (engine.rootObjects().isEmpty())
      return 1;
    auto window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    // For tests: run a line of script in the window, then save a picture.
    const auto script = options["script"].toString();
    if (!script.isEmpty())
      QTimer::singleShot(options["wait"].toInt() / 2, window, [&engine, window, script] {
        QQmlExpression e(engine.contextForObject(window), window, script);
        e.evaluate();
        if (e.hasError())
          qCritical() << e.error();
      });
    const auto capture = options["capture"].toString();
    if (!capture.isEmpty())
      QTimer::singleShot(options["wait"].toInt(), window, [window, capture] {
        const bool good = window->grabWindow().save(capture, "PNG");
        if (!good)
          qCritical() << "Could not save" << capture;
        QCoreApplication::exit(good ? 0 : 1);
      });
    code = app.exec();
  }
  native = nullptr;
  return code;
}
