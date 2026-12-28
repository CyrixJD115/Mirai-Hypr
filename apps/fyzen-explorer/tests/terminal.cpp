#include "terminal.hpp"
#include <QClipboard>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFontMetrics>
#include <QGuiApplication>
#include <QWheelEvent>
#include <QInputMethodEvent>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QQuickWindow>
#include <QShortcut>
#include <QTest>
#include <memory>

namespace {
bool until(const std::function<bool()> &ready) {
  QElapsedTimer timer;
  timer.start();
  while (!ready()) {
    if (timer.elapsed() > 4000)
      return false;
    QTest::qWait(15);
  }
  return true;
}
QString read(const QString &path) {
  QFile file(path);
  return file.open(QIODevice::ReadOnly)
             ? QString::fromUtf8(file.readAll()).trimmed()
             : QString();
}
bool stopped(int pid) {
  auto status = read(QStringLiteral("/proc/%1/status").arg(pid));
  return status.isEmpty() || status.contains("State:\tZ");
}
} // namespace

#define CHECK(cond)                                                            \
  do {                                                                         \
    if (!(cond)) {                                                             \
      qCritical() << "Failed at" << __LINE__ << #cond;                         \
      if (term)                                                                \
        qCritical().noquote() << term->status() << term->text();               \
      return 1;                                                                \
    }                                                                          \
  } while (false)

int main(int argc, char *argv[]) {
  QGuiApplication app(argc, argv);
  qmlRegisterType<Terminal>("Fyzen.Explorer", 1, 0, "Terminal");
  QQmlEngine engine;
  bool warnings = false;
  QObject::connect(&engine, &QQmlEngine::warnings,
                   [&warnings] { warnings = true; });
  QQmlComponent component(&engine, QUrl::fromLocalFile(argv[1]));
  if (component.isError()) {
    qCritical() << component.errors();
    return 1;
  }
  QQuickWindow window;
  window.resize(1050, 320);
  window.show();
  std::unique_ptr<QObject> object(component.create());
  auto panel = qobject_cast<QQuickItem *>(object.get());
  Terminal *term = nullptr;
  CHECK(panel);
  auto expandButton = panel->findChild<QQuickItem *>("terminalMaximize");
  CHECK(expandButton && expandButton->property("label").toString() == "↕");
  CHECK(expandButton->property("hint").toString() ==
        "Maximize terminal · Ctrl+Shift+F4");
  panel->setProperty("maximized", true);
  CHECK(expandButton->property("label").toString() == "↕");
  CHECK(expandButton->property("hint").toString() ==
        "Restore terminal · Ctrl+Shift+F4");
  panel->setProperty("maximizeShortcut", "Ctrl+Alt+M");
  CHECK(expandButton->property("hint").toString() ==
        "Restore terminal · Ctrl+Alt+M");
  panel->setProperty("maximizeShortcut", "Ctrl+Shift+F4");
  panel->setProperty("maximized", false);
  panel->setParentItem(window.contentItem());
  panel->setWidth(window.width());
  panel->setHeight(window.height());
  panel->setY(32);
  CHECK(until([&] { return window.isExposed() && expandButton->x() > 0; }));
  CHECK(expandButton->width() <= 32);
  QTest::mouseMove(&window, expandButton->mapToScene(
                               expandButton->boundingRect().center()).toPoint());
  QQuickItem *tip = nullptr;
  for (auto child : expandButton->childItems())
    if (child->property("texto").isValid())
      tip = child;
  CHECK(tip && until([&] { return tip->isVisible() && tip->opacity() == 1; }));
  CHECK(tip->property("texto") == expandButton->property("hint"));
  auto popup = tip->mapRectToScene(tip->boundingRect());
  CHECK(popup.left() >= 0 && popup.right() <= panel->width());
  auto button = expandButton->mapRectToScene(expandButton->boundingRect());
  CHECK(popup.top() >= 0 && popup.bottom() < button.top());
  panel->setProperty("maximized", true);
  popup = tip->mapRectToScene(tip->boundingRect());
  CHECK(popup.top() > button.bottom() && popup.right() <= panel->width());
  CHECK(tip->property("texto").toString() == "Restore terminal · Ctrl+Shift+F4");
  panel->setProperty("maximized", false);
  QTest::mouseMove(&window, {100, 100});
  CHECK(until([&] { return !tip->isVisible(); }));
  panel->setY(0);
  const QString here = QDir::homePath() + "/猫 ' space ; echo bad > pwned ; #";
  CHECK(QDir().mkpath(here));
  panel->setProperty("expanded", true);
  auto open = [&](QString path) {
    return QMetaObject::invokeMethod(panel, "openAt",
                                     Q_ARG(QVariant, QVariant(path)));
  };
  auto current = [&] {
    return panel->property("terminal").value<Terminal *>();
  };
  CHECK(open(here));
  term = current();
  CHECK(term);
  CHECK(until([&] { return term->text().contains("fy>"); }));
  CHECK(term->running() && panel->property("running").toBool());
  CHECK(panel->property("terminalFocused").toBool());
  auto key = [&](Qt::Key k, Qt::KeyboardModifiers m = {}) {
    QTest::keyClick(&window, k, m);
  };
  auto type = [&](const QString &s) {
    QInputMethodEvent event;
    event.setCommitString(s);
    QCoreApplication::sendEvent(term, &event);
  };
  auto run = [&](const QString &s) {
    type(s);
    key(Qt::Key_Return);
  };
  auto file = [&](QString name) { return read(here + "/" + name); };
  run("test -t 0 && test -t 1 && test -t 2 && pwd -P > cwd; stty size > dims");
  CHECK(until([&] { return !file("dims").isEmpty(); }));
  CHECK(file("cwd") == here && term->directory() == here);
  CHECK(!QFileInfo::exists("pwned") && !QFileInfo::exists(here + "/pwned"));
  auto dimensions = [&] {
    return QString("%1 %2").arg(term->rows()).arg(term->columns());
  };
  CHECK(file("dims") == dimensions());
  panel->setWidth(900);
  panel->setHeight(260);
  CHECK(file("dims") != dimensions());
  run("stty size > after");
  CHECK(until([&] { return file("after") == dimensions(); }));

  // Cursor movement, rendition, UTF-8 and actual readline key translation.
  run("printf '\\033[31mred\\033[0m:猫-λ\\n'");
  CHECK(until([&] { return term->text().contains("red:猫-λ"); }));
  type("printf hello > edix");
  key(Qt::Key_Backspace);
  key(Qt::Key_T);
  key(Qt::Key_Return);
  CHECK(until([&] { return file("edit") == "hello"; }));
  type("printf '%s' edi");
  key(Qt::Key_Tab);
  type("> tab-completed");
  key(Qt::Key_Return);
  CHECK(until([&] { return file("tab-completed") == "edit"; }));
  bool f4 = false, maximize = false, stolen = false;
  QShortcut hide(QKeySequence("F4"), &window, [&] { f4 = true; });
  QShortcut expand(QKeySequence("Ctrl+Shift+F4"), &window,
                   [&] { maximize = true; });
  QShortcut copy(QKeySequence("Ctrl+C"), &window, [&] { stolen = true; });
  key(Qt::Key_F4);
  key(Qt::Key_F4, Qt::ControlModifier | Qt::ShiftModifier);
  CHECK(f4 && maximize);
  f4 = false;
  panel->setProperty("toggleShortcut", "Ctrl+F2");
  hide.setKey(QKeySequence("Ctrl+F2"));
  key(Qt::Key_F2, Qt::ControlModifier);
  CHECK(f4);

  // Switch to a full-screen buffer, paint a word, select it with the mouse
  // and restore the original screen without leaving the alternate text behind.
  run("printf '\\033[?1049h\\033[2J\\033[H\\033[48;2;17;51;153mWORD   "
      "\\033[0m\\n'");
  CHECK(until([&] { return term->text().startsWith("WORD"); }));
  QTest::mouseDClick(&window, Qt::LeftButton, {},
                     term->mapToScene(QPointF(7, 7)).toPoint());
  CHECK(term->selectedText() == "WORD");
  run("printf '\\033[?1049l'");
  CHECK(until([&] { return !term->text().startsWith("WORD"); }));

  run("seq 1 100");
  CHECK(until([&] { return term->text().contains("\n100\n"); }));
  CHECK(term->scrollback() > 90);
  auto wheel = [&](int pixels, int angle, Qt::ScrollPhase phase = Qt::ScrollUpdate) {
    QWheelEvent event({10, 10}, {10, 10}, {0, pixels}, {0, angle},
                      Qt::NoButton, Qt::NoModifier, phase, false);
    QGuiApplication::sendEvent(term, &event);
  };
  wheel(1, 120);
  CHECK(term->offset() == 0);
  wheel(0, 120);
  CHECK(term->offset() == 5);
  panel->setProperty("wheelSpeed", 2.0);
  wheel(0, 60);
  CHECK(term->offset() == 10);
  wheel(0, -120);
  CHECK(term->offset() == 0);
  wheel(15, 120, Qt::NoScrollPhase);
  CHECK(term->offset() == 10);
  const int rowHeight = QFontMetrics(term->font()).lineSpacing() + 2;
  wheel(rowHeight, 180, Qt::ScrollUpdate);
  CHECK(term->offset() == 12);
  panel->setProperty("wheelSpeed", 0.5);
  wheel(-rowHeight, -180, Qt::ScrollUpdate);
  CHECK(term->offset() == 12);
  wheel(-rowHeight, -180, Qt::ScrollMomentum);
  CHECK(term->offset() == 11);
  term->scroll(-11);
  CHECK(term->offset() == 0);
  key(Qt::Key_PageUp, Qt::ShiftModifier);
  CHECK(term->offset() > 0);
  key(Qt::Key_End, Qt::ShiftModifier);
  CHECK(term->offset() == 0);
  const auto chord = Qt::ControlModifier | Qt::ShiftModifier;
  key(Qt::Key_A, chord);
  key(Qt::Key_C, chord);
  CHECK(term->hasSelection());
  CHECK(QGuiApplication::clipboard()->text().contains("\n33\n34\n"));
  key(Qt::Key_K, chord);
  CHECK(term->scrollback() == 0 && !term->hasSelection());
  QGuiApplication::clipboard()->setText("printf 'œÆ猫' > pasted");
  key(Qt::Key_V, chord);
  key(Qt::Key_Return);
  CHECK(until([&] { return file("pasted") == "œÆ猫"; }));

  run("sleep 60");
  CHECK(until([&] { return term->busy(); }));
  CHECK(panel->property("busy").toBool());
  CHECK(!term->openAt(QDir::homePath()));
  panel->setProperty("expanded", false);
  CHECK(term->running() && term->busy());
  panel->setProperty("expanded", true);
  CHECK(open(QDir::homePath()));
  auto second = current();
  CHECK(second && second != term);
  CHECK(until([&] { return second->text().contains("fy>"); }));
  CHECK(second->directory() == QDir::homePath());
  CHECK(term->busy() && !second->busy());
  CHECK(QMetaObject::invokeMethod(panel, "activate",
                                  Q_ARG(QVariant, QVariant(0))));
  CHECK(current() == term && term->hasActiveFocus());
  key(Qt::Key_C, Qt::ControlModifier);
  CHECK(until([&] { return !term->busy(); }));
  CHECK(!stolen);
  run("printf alive > interrupted");
  CHECK(until([&] { return file("interrupted") == "alive"; }));

  run("exit 7");
  CHECK(until([&] { return !term->running(); }));
  CHECK(term->status().contains("7"));
  CHECK(panel->property("running").toBool());
  CHECK(!term->openAt("/does/not/exist/fyzen"));
  CHECK(!term->running());
  CHECK(open(here));
  CHECK(until([&] { return term->text().contains("fy>"); }));
  run("sleep 60 & echo $! > bg; echo $$ > shell");
  CHECK(until([&] { return term->busy() && !file("bg").isEmpty(); }));
  run("bash -c 'echo $$ > fg; exec sleep 60'");
  CHECK(until([&] { return term->busy() && !file("fg").isEmpty(); }));
  const int fg = file("fg").toInt(), bg = file("bg").toInt();
  const int shell = file("shell").toInt();
  CHECK(fg > 1 && bg > 1 && shell > 1);
  CHECK(!stopped(fg) && !stopped(bg) && !stopped(shell));
  CHECK(QMetaObject::invokeMethod(panel, "closeSession"));
  CHECK(term->running());
  CHECK(QMetaObject::invokeMethod(panel, "closeSession"));
  term = current();
  CHECK(term == second);
  CHECK(until([&] { return stopped(fg) && stopped(bg) && stopped(shell); }));
  term = nullptr;
  object.reset();
  CHECK(!warnings);
  qInfo() << "Terminal passed: PTY, shell I/O, UTF-8, readline, shortcuts, "
             "clipboard, scrollback, job control, sessions, cleanup";
  return 0;
}
