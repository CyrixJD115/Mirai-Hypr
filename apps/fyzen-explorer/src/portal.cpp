#include "portal.hpp"

#include <QDBusArgument>
#include <QDBusConnectionInterface>
#include <QDBusMetaType>
#include <QDBusServiceWatcher>
#include <QDir>
#include <QFileInfo>
#include <QRegularExpression>
#include <QSet>
#include <QTimer>
#include <QUrl>
#include <unistd.h>

namespace {
const QString service = "org.freedesktop.impl.portal.desktop.fyzen";
const QString desktop = "/org/freedesktop/portal/desktop";
const QString broker = "org.freedesktop.portal.Desktop";
const QString requestPrefix = desktop + "/request/";

// Use typed D-Bus structures, not QVariantLists on the wire. In particular,
// filter glob/MIME rules must round-trip in their original order.
using Rule = std::pair<uint, QString>;
using Filter = std::pair<QString, QList<Rule>>;
using Choice = std::pair<QString, QString>;

bool fromBroker(const QDBusConnection &bus, const QString &sender) {
  if (!sender.startsWith(':') || !bus.interface())
    return false;
  auto owner = bus.interface()->serviceOwner(broker);
  return owner.isValid() && owner.value() == sender;
}

QString decoded(QByteArray bytes) {
  if (bytes.endsWith('\0'))
    bytes.chop(1);
  const auto name = QFile::decodeName(bytes);
  if (bytes.contains('\0') || QFile::encodeName(name) != bytes)
    return {};
  return name;
}

bool localPath(const QString &value) {
  return value.startsWith('/') && !value.contains(QChar::Null) &&
         value.isValidUtf16() && !value.split('/').contains("..");
}

bool basenameOnly(const QString &name) {
  return !name.isEmpty() && name != "." && name != ".." &&
         !name.contains('/') && !name.contains(QChar::Null) &&
         name.isValidUtf16();
}

QString mnemonicText(const QString &s) {
  QString label;
  for (qsizetype i = 0; i < s.size(); ++i) {
    if (s[i] == '_' && i + 1 < s.size()) {
      if (s[i + 1] != '_')
        continue;
      ++i;
    }
    label += s[i];
  }
  return label;
}

template <typename T>
bool readOption(const QVariantMap &map, const QString &key,
                const QString &signature, T &out) {
  if (!map.contains(key))
    return true;
  const auto value = map.value(key);
  if (value.metaType() == QMetaType::fromType<QDBusArgument>()) {
    const auto arg = value.value<QDBusArgument>();
    if (arg.currentSignature() != signature)
      return false;
    arg >> out;
  } else if (value.metaType() == QMetaType::fromType<T>()) {
    out = value.value<T>();
  } else {
    return false;
  }
  return true;
}

bool readChoices(const QVariant &value, QVariantList &out) {
  if (!value.isValid())
    return true;
  const auto arg = value.value<QDBusArgument>();
  if (value.metaType() != QMetaType::fromType<QDBusArgument>() ||
      arg.currentSignature() != "a(ssa(ss)s)")
    return false;
  QSet<QString> ids;
  arg.beginArray();
  while (!arg.atEnd()) {
    QString id, label, selected;
    QList<Choice> options;
    arg.beginStructure();
    arg >> id >> label >> options >> selected;
    arg.endStructure();
    if (id.isEmpty() || label.isEmpty() || ids.contains(id))
      return false;
    ids.insert(id);
    QSet<QString> allowed;
    QVariantList items;
    for (const auto &[key, caption] : std::as_const(options)) {
      if (key.isEmpty() || caption.isEmpty() || allowed.contains(key))
        return false;
      allowed.insert(key);
      items << QVariantMap{{"id", key}, {"label", caption}};
    }
    if (items.isEmpty()) {
      if (selected != "true")
        selected = "false";
    } else if (!allowed.contains(selected)) {
      selected = options.first().first;
    }
    out << QVariantMap{{"id", id},
                       {"label", label},
                       {"options", items},
                       {"selected", selected}};
  }
  arg.endArray();
  return true;
}

bool validChoice(const QVariantMap &choice, const QString &value) {
  const auto options = choice.value("options").toList();
  if (options.isEmpty())
    return value == "true" || value == "false";
  for (const auto &option : options)
    if (option.toMap().value("id").toString() == value)
      return true;
  return false;
}

bool occupied(const QString &path) {
  const QFileInfo info(path);
  return info.exists() || info.isSymLink();
}

long nameLimit(const QString &folder) {
  const long limit =
      ::pathconf(QFile::encodeName(folder).constData(), _PC_NAME_MAX);
  return limit < 0 ? 255 : limit;
}

// SaveFiles returns suggestions only. Include earlier suggestions in the
// collision check even though no output has been created on disk.
QStringList availableNames(const QDir &folder, const QStringList &files) {
  QStringList paths;
  QSet<QString> used;
  QHash<QString, int> next;
  const auto limit = nameLimit(folder.absolutePath());
  for (const auto &name : files) {
    if (!basenameOnly(name) || QFile::encodeName(name).size() > limit)
      return {};
    auto split = name.lastIndexOf('.');
    if (split > 4 && name.mid(split - 4, 4) == ".tar")
      split -= 4;
    const auto suffix = split > 0 ? name.mid(split) : QString();
    const auto stem = split > 0 ? name.left(split) : name;
    QString candidate = name;
    int number = next.value(name, 2);
    while (used.contains(candidate) || occupied(folder.filePath(candidate))) {
      candidate = stem + " (" + QString::number(number++) + ")" + suffix;
      if (QFile::encodeName(candidate).size() > limit)
        return {};
    }
    next.insert(name, number);
    used.insert(candidate);
    paths << folder.filePath(candidate);
  }
  return paths;
}
} // namespace

ChooserRequest::ChooserRequest(QDBusConnection connection, QDBusMessage message,
                               QString handle, QObject *parent)
    : QObject(parent), bus(std::move(connection)), call(std::move(message)),
      path(std::move(handle)) {}

bool ChooserRequest::setup(const QString &mode, const QString &appId,
                           const QString &window, const QString &title,
                           const QVariantMap &input) {
  const bool open = mode == "open";
  const bool batch = mode == "saveFiles";
  const bool directory = batch || (open && input.value("directory").toBool());
  const bool multiple = open && input.value("multiple").toBool();

  auto folder = decoded(input.value("current_folder").toByteArray());
  QString current, name;
  if (mode == "save") {
    current = decoded(input.value("current_file").toByteArray());
    name = input.value("current_name").toString();
    if (!basenameOnly(name))
      name.clear();
    const QFileInfo info(current);
    if (localPath(current) && !info.isDir() && info.dir().exists() &&
        basenameOnly(info.fileName())) {
      current = QDir::cleanPath(current);
      folder = info.absolutePath();
      if (name.isEmpty())
        name = info.fileName();
    } else {
      current.clear();
    }
  }
  if (!localPath(folder) || !QFileInfo(folder).isDir())
    folder = QDir::homePath();

  QStringList files;
  if (batch) {
    QByteArrayList names;
    if (!readOption(input, "files", "aay", names) || names.isEmpty())
      return false;
    for (const auto &encoded : std::as_const(names)) {
      const auto item = decoded(encoded);
      if (!basenameOnly(item))
        return false;
      files << item;
    }
  }

  QList<Filter> filters;
  Filter selected;
  QVariantList normalized;
  if (!batch && (!readOption(input, "filters", "a(sa(us))", filters) ||
                 !readOption(input, "current_filter", "(sa(us))", selected)))
    return false;
  if (filters.isEmpty() && !selected.first.isEmpty())
    filters << selected;
  int filterIndex = filters.isEmpty() ? -1 : 0;
  for (const auto &filter : std::as_const(filters)) {
    QStringList patterns, types;
    for (const auto &[kind, text] : filter.second) {
      if (kind > 1)
        return false;
      (kind == 0 ? patterns : types).append(text);
    }
    if (filter == selected)
      filterIndex = int(normalized.size());
    normalized << QVariantMap{
        {"name", filter.first}, {"patterns", patterns}, {"mimeTypes", types}};
    wireFilters << QVariant::fromValue(filter);
  }

  QVariantList choices;
  if (!readChoices(input.value("choices"), choices))
    return false;
  QString label = mnemonicText(input.value("accept_label").toString());
  if (label.trimmed().isEmpty())
    label = directory ? "Select" : open ? "Open" : "Save";
  const QString fallback = batch   ? "Save files"
                           : !open ? "Save file"
                           : directory
                               ? (multiple ? "Select folders" : "Select folder")
                               : (multiple ? "Open files" : "Open file");
  data = {{"title", title.isEmpty() ? fallback : title},
          {"mode", mode},
          {"appId", appId},
          {"parentWindow", window},
          {"modal", input.value("modal", true).toBool()},
          {"acceptLabel", label},
          {"directory", directory},
          {"multiple", multiple},
          {"currentFolder", QDir::cleanPath(folder)},
          {"currentName", name},
          {"currentFile", current},
          {"files", files},
          {"filters", normalized},
          {"filterIndex", filterIndex},
          {"choices", choices}};

  auto *watcher = new QDBusServiceWatcher(
      broker, bus, QDBusServiceWatcher::WatchForOwnerChange, this);
  connect(watcher, &QDBusServiceWatcher::serviceOwnerChanged, this,
          [this](const QString &name, const QString &old, const QString &now) {
            if ((name == broker && now != call.service()) ||
                (name != broker && !old.isEmpty() && now.isEmpty()))
              cancel();
          });
  // Desktop portal request handles encode the original caller's unique bus
  // name, e.g. :1.34 becomes /request/1_34/token.
  const auto sender = path.mid(requestPrefix.size()).section('/', 0, 0);
  static const QRegularExpression encodedSender("^[0-9]+_[0-9]+$");
  if (encodedSender.match(sender).hasMatch()) {
    auto owner = ":" + QString(sender).replace('_', '.');
    watcher->addWatchedService(owner);
    auto active = bus.interface()->isServiceRegistered(owner);
    if (!active.isValid() || !active.value())
      return false;
  }
  return fromBroker(bus, call.service());
}

QString ChooserRequest::accept(QStringList paths, int filterIndex,
                               QVariantMap choices, bool overwrite) {
  if (done)
    return "The file chooser request has ended.";
  if (paths.isEmpty())
    return "Select a location first.";
  if (!data.value("multiple").toBool() && paths.size() != 1)
    return "Select only one location.";

  QVariantMap results;
  if (!wireFilters.isEmpty()) {
    if (filterIndex < 0 || filterIndex >= wireFilters.size())
      return "Choose a valid file filter.";
    results.insert("current_filter", wireFilters.at(filterIndex));
  }
  QList<Choice> returned;
  const auto definitions = data.value("choices").toList();
  for (const auto &item : definitions) {
    const auto choice = item.toMap();
    const QString id = choice.value("id").toString();
    const QString selected =
        choices.value(id, choice.value("selected")).toString();
    if (!validChoice(choice, selected))
      return "Choose a valid option for " + choice.value("label").toString() +
             ".";
    returned << Choice{id, selected};
  }
  if (!returned.isEmpty())
    results.insert("choices", QVariant::fromValue(returned));

  const auto mode = data.value("mode").toString();
  const bool directory = data.value("directory").toBool();
  for (QString &path : paths) {
    if (!localPath(path))
      return "Select an absolute local path.";
    if (mode == "save" && !basenameOnly(path.section('/', -1)))
      return "Enter a valid file name.";
    path = QDir::cleanPath(path);
    const QFileInfo info(path);
    if (directory) {
      if (!info.isDir() || !info.isReadable() || !info.isExecutable())
        return "Choose a folder you can access.";
      if (mode == "saveFiles" && !info.isWritable())
        return "Choose a writable folder.";
    } else if (mode == "open") {
      if (!info.isFile() || !info.isReadable())
        return "Choose a readable file.";
    } else {
      const QFileInfo parent(info.absolutePath());
      if (!parent.isDir() || !parent.isWritable() || !parent.isExecutable())
        return "Choose a writable folder.";
      if (QFile::encodeName(info.fileName()).size() >
          nameLimit(parent.filePath()))
        return "The file name is too long.";
      if (info.exists() || info.isSymLink()) {
        if (!info.isFile() || !info.isWritable())
          return "Choose a different name or a writable file.";
        if (!overwrite)
          return "overwrite";
      }
    }
  }
  if (mode == "saveFiles") {
    paths =
        availableNames(QDir(paths.first()), data.value("files").toStringList());
    if (paths.isEmpty())
      return "A file name is too long for this folder.";
  }
  QStringList uris;
  for (const auto &target : std::as_const(paths)) {
    const auto url = QUrl::fromLocalFile(target);
    if (!url.isValid() || !url.isLocalFile() || !url.host().isEmpty())
      return "Invalid local file path.";
    uris << url.toString(QUrl::FullyEncoded);
  }
  results.insert("uris", uris);
  if (mode == "open")
    results.insert("writable", false);
  complete(0, results);
  return {};
}

void ChooserRequest::complete(uint response, const QVariantMap &results) {
  if (done)
    return;
  done = true;
  bus.unregisterObject(path);
  bus.send(call.createReply(QVariantList{response, results}));
  emit finished();
  deleteLater();
}

void ChooserRequest::cancel() { complete(1); }

void ChooserRequest::Close() {
  if (!calledFromDBus() || message().service() != call.service() ||
      !fromBroker(connection(), message().service())) {
    if (calledFromDBus())
      sendErrorReply(QDBusError::AccessDenied,
                     "Only the portal can close this request");
    return;
  }
  cancel();
}

uint FyzenPortal::begin(const QString &mode, const QDBusObjectPath &handle,
                        const QString &appId, const QString &parentWindow,
                        const QString &title, const QVariantMap &options) {
  if (!calledFromDBus())
    return 2;
  if (!fromBroker(connection(), message().service())) {
    sendErrorReply(QDBusError::AccessDenied,
                   "Only the desktop portal can open a file chooser");
    return 2;
  }
  const auto path = handle.path();
  if (!path.startsWith(requestPrefix) || path.size() <= requestPrefix.size())
    return 2;
  auto *request = new ChooserRequest(connection(), message(), path, this);
  if (!request->setup(mode, appId, parentWindow, title, options) ||
      !connection().registerObject(path, request,
                                   QDBusConnection::ExportScriptableSlots)) {
    delete request;
    return 2;
  }
  setDelayedReply(true);
  QTimer::singleShot(0, request, [this, request] {
    if (!request->done)
      show(request);
  });
  return 0;
}

uint FyzenPortal::OpenFile(QDBusObjectPath handle, QString appId,
                           QString parent, QString title, QVariantMap options,
                           QVariantMap &) {
  return begin("open", handle, appId, parent, title, options);
}

uint FyzenPortal::SaveFile(QDBusObjectPath handle, QString appId,
                           QString parent, QString title, QVariantMap options,
                           QVariantMap &) {
  return begin("save", handle, appId, parent, title, options);
}

uint FyzenPortal::SaveFiles(QDBusObjectPath handle, QString appId,
                            QString parent, QString title, QVariantMap options,
                            QVariantMap &) {
  return begin("saveFiles", handle, appId, parent, title, options);
}

int runPortal(QGuiApplication &app,
              std::function<void(ChooserRequest *)> show) {
  qDBusRegisterMetaType<Rule>();
  qDBusRegisterMetaType<QList<Rule>>();
  qDBusRegisterMetaType<Filter>();
  qDBusRegisterMetaType<QList<Filter>>();
  qDBusRegisterMetaType<Choice>();
  qDBusRegisterMetaType<QList<Choice>>();
  qDBusRegisterMetaType<QByteArrayList>();
  auto bus = QDBusConnection::sessionBus();
  FyzenPortal portal;
  portal.show = std::move(show);
  if (!bus.isConnected() ||
      !bus.registerObject(desktop, &portal, QDBusConnection::ExportAllSlots) ||
      !bus.registerService(service)) {
    qWarning() << "Could not register Fyzen file chooser:"
               << bus.lastError().message();
    return 1;
  }
  app.setQuitOnLastWindowClosed(false);
  return app.exec();
}

#include "portal.hpp.moc"
