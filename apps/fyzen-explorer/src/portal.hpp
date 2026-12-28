#pragma once

#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QGuiApplication>
#include <QVariantMap>
#include <functional>

// Only Close is exported on D-Bus. accept and cancel are callable exclusively
// by the local chooser UI. One object owns one pending backend method reply.
class ChooserRequest : public QObject, public QDBusContext {
  Q_OBJECT
  Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.Request")
  Q_PROPERTY(QVariantMap options READ options CONSTANT)
public:
  QVariantMap options() const { return data; }
  Q_INVOKABLE QString accept(QStringList paths, int filterIndex,
                             QVariantMap choices, bool overwrite);
  Q_INVOKABLE void cancel();

public slots:
  Q_SCRIPTABLE void Close();

signals:
  void finished();

private:
  friend class FyzenPortal;
  ChooserRequest(QDBusConnection connection, QDBusMessage call, QString path,
                 QObject *parent);
  bool setup(const QString &mode, const QString &appId, const QString &window,
             const QString &title, const QVariantMap &input);
  void complete(uint response, const QVariantMap &results = {});

  QDBusConnection bus;
  QDBusMessage call;
  QString path;
  QVariantMap data;
  QVariantList wireFilters;
  bool done = false;
};

class FyzenPortal : public QObject, public QDBusContext {
  Q_OBJECT
  Q_CLASSINFO("D-Bus Interface", "org.freedesktop.impl.portal.FileChooser")
public:
  std::function<void(ChooserRequest *)> show;

public slots:
  uint OpenFile(QDBusObjectPath handle, QString app_id, QString parent_window,
                QString title, QVariantMap options, QVariantMap &results);
  uint SaveFile(QDBusObjectPath handle, QString app_id, QString parent_window,
                QString title, QVariantMap options, QVariantMap &results);
  uint SaveFiles(QDBusObjectPath handle, QString app_id, QString parent_window,
                 QString title, QVariantMap options, QVariantMap &results);

private:
  uint begin(const QString &mode, const QDBusObjectPath &handle,
             const QString &appId, const QString &parentWindow,
             const QString &title, const QVariantMap &options);
};

int runPortal(QGuiApplication &app, std::function<void(ChooserRequest *)> show);
