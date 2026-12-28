#include "terminal.hpp"
#include <QClipboard>
#include <QCursor>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QGuiApplication>
#include <QInputMethodEvent>
#include <QKeyEvent>
#include <QMouseEvent>
#include <QPainter>
#include <QWheelEvent>
#include <algorithm>
#include <cerrno>
#include <csignal>
#include <fcntl.h>
#include <sys/ioctl.h>
#include <sys/prctl.h>
#include <sys/syscall.h>
#include <unistd.h>

namespace {
VTermModifier modifiers(Qt::KeyboardModifiers key) {
  return VTermModifier(
      (key.testFlag(Qt::ControlModifier) ? VTERM_MOD_CTRL : 0) |
      (key.testFlag(Qt::ShiftModifier) ? VTERM_MOD_SHIFT : 0) |
      (key.testFlag(Qt::AltModifier) ? VTERM_MOD_ALT : 0));
}
VTermKey special(int k) {
  switch (k) {
  case Qt::Key_Enter:
  case Qt::Key_Return:
    return VTERM_KEY_ENTER;
  case Qt::Key_Backtab:
  case Qt::Key_Tab:
    return VTERM_KEY_TAB;
  case Qt::Key_Backspace:
    return VTERM_KEY_BACKSPACE;
  case Qt::Key_Escape:
    return VTERM_KEY_ESCAPE;
  case Qt::Key_Up:
    return VTERM_KEY_UP;
  case Qt::Key_Down:
    return VTERM_KEY_DOWN;
  case Qt::Key_Left:
    return VTERM_KEY_LEFT;
  case Qt::Key_Right:
    return VTERM_KEY_RIGHT;
  case Qt::Key_Insert:
    return VTERM_KEY_INS;
  case Qt::Key_Delete:
    return VTERM_KEY_DEL;
  case Qt::Key_Home:
    return VTERM_KEY_HOME;
  case Qt::Key_End:
    return VTERM_KEY_END;
  case Qt::Key_PageUp:
    return VTERM_KEY_PAGEUP;
  case Qt::Key_PageDown:
    return VTERM_KEY_PAGEDOWN;
  default:
    if (k >= Qt::Key_F1 && k <= Qt::Key_F35)
      return VTermKey(VTERM_KEY_FUNCTION(1 + k - Qt::Key_F1));
    return VTERM_KEY_NONE;
  }
}
QString glyph(const VTermScreenCell &cell) {
  if (cell.chars[0] == UINT32_MAX)
    return {};
  if (!cell.chars[0] || cell.attrs.conceal)
    return QStringLiteral(" ");
  QString s;
  for (auto c : cell.chars) {
    if (!c)
      break;
    s += QChar::fromUcs4(c);
  }
  return s;
}
} // namespace

Terminal::Terminal(QQuickItem *parent) : QQuickPaintedItem(parent) {
  setAcceptedMouseButtons(Qt::LeftButton | Qt::MiddleButton | Qt::RightButton);
  setCursor(Qt::IBeamCursor);
  setFlag(ItemAcceptsInputMethod);
  setClip(true);
  face = QFont("monospace");
  face.setPixelSize(14);
  configure();
  connect(this, &Terminal::colorsChanged, this, [this] { update(); });
  connect(this, &QQuickItem::activeFocusChanged, this, [this] {
    if (hasActiveFocus())
      vterm_state_focus_in(vterm_obtain_state(vt));
    else
      vterm_state_focus_out(vterm_obtain_state(vt));
    update();
  });
  monitor.setInterval(300);
  connect(&monitor, &QTimer::timeout, this, &Terminal::refresh);
  connect(&shell, &QProcess::started, this, [this] {
    session = shell.processId();
    reader = new QSocketNotifier(fd, QSocketNotifier::Read, this);
    writer = new QSocketNotifier(fd, QSocketNotifier::Write, this);
    writer->setEnabled(false);
    connect(reader, &QSocketNotifier::activated, this, &Terminal::readReady);
    connect(writer, &QSocketNotifier::activated, this, &Terminal::writeReady);
    writeReady();
    monitor.start();
    refresh();
    emit stateChanged();
  });
  connect(&shell, &QProcess::errorOccurred, this,
          [this](QProcess::ProcessError e) {
            if (e == QProcess::FailedToStart)
              finish(shell.errorString());
          });
  connect(&shell, &QProcess::finished, this,
          [this](int code, QProcess::ExitStatus status) {
            if (reader)
              readReady();
            finish(status == QProcess::NormalExit ? tr("Exited (%1)").arg(code)
                                                  : tr("Shell stopped"));
          });
}

Terminal::~Terminal() {
  disconnect(&shell, nullptr, this, nullptr);
  if (shell.state() == QProcess::Starting)
    shell.waitForStarted(300);
  if (running())
    session = shell.processId();
  // A shell may be waiting on a foreground process, or may have suspended
  // and background jobs. Signal only members of this PTY's private session.
  signalJobs(SIGHUP);
  closePty();
  if (running() && !shell.waitForFinished(120)) {
    shell.terminate();
    if (!shell.waitForFinished(120)) {
      shell.kill();
      shell.waitForFinished(500);
    }
  }
  signalJobs(SIGKILL);
  vterm_free(vt);
}

void Terminal::signalJobs(int sig) {
  if (session <= 1)
    return;
  const auto pids = QDir("/proc").entryList(QDir::Dirs | QDir::NoDotAndDotDot,
                                            QDir::Unsorted);
  for (const auto &entry : pids) {
    const int pid = entry.toInt();
    if (pid <= 1 || pid == session || getsid(pid) != session)
      continue;
    // Pin the process before the second session check to avoid signaling an
    // unrelated process if the kernel reuses a PID during shutdown.
    const int handle = int(syscall(SYS_pidfd_open, pid, 0));
    if (handle < 0)
      continue;
    if (getsid(pid) == session)
      syscall(SYS_pidfd_send_signal, handle, sig, nullptr, 0);
    ::close(handle);
  }
}

void Terminal::closePty() {
  monitor.stop();
  for (auto notifier : {reader, writer})
    if (notifier) {
      notifier->setEnabled(false);
      notifier->deleteLater();
    }
  reader = writer = nullptr;
  if (fd >= 0)
    ::close(fd);
  fd = -1;
  output.clear();
}

void Terminal::finish(const QString &why) {
  closePty();
  signalJobs(SIGHUP);
  signalJobs(SIGKILL);
  session = 0;
  hasJob = false;
  message = why;
  emit stateChanged();
  update();
}

bool Terminal::openAt(const QString &path) {
  if (running())
    return false;
  const QString dir = path.isEmpty() ? QDir::homePath() : path;
  if (!QDir::isAbsolutePath(dir) || !QFileInfo(dir).isDir()) {
    finish(tr("Folder unavailable"));
    return false;
  }
  cwd = dir;
  message.clear();
  configure();
  resizeGrid();
  fd = posix_openpt(O_RDWR | O_NOCTTY | O_CLOEXEC | O_NONBLOCK);
  if (fd < 0 || grantpt(fd) < 0 || unlockpt(fd) < 0) {
    finish(QString::fromLocal8Bit(strerror(errno)));
    return false;
  }
  winsize ws{};
  ws.ws_row = lines;
  ws.ws_col = cols;
  ioctl(fd, TIOCSWINSZ, &ws);
  auto env = QProcessEnvironment::systemEnvironment();
  QString command = env.value("SHELL");
  if (!QDir::isAbsolutePath(command) || !QFileInfo(command).isExecutable() ||
      !QFileInfo(command).isFile())
    command = QStringLiteral("/bin/sh");
  env.insert("TERM", "xterm-256color");
  env.insert("COLORTERM", "truecolor");
  env.insert("TERM_PROGRAM", "Fyzen Explorer");
  env.insert("PWD", dir);
  env.remove("LINES");
  env.remove("COLUMNS");
  shell.setProcessEnvironment(env);
  shell.setWorkingDirectory(dir);
  shell.setProcessChannelMode(QProcess::ForwardedChannels);
  shell.setInputChannelMode(QProcess::ForwardedInputChannel);
  shell.setUnixProcessParameters(
      QProcess::UnixProcessFlag::ResetSignalHandlers |
      QProcess::UnixProcessFlag::CloseFileDescriptors);
  // This runs after fork. Only async-signal-safe operations are allowed
  // here. The working directory is never interpolated into shell input.
  shell.setChildProcessModifier([this, master = fd] {
    if (setsid() < 0)
      shell.failChildProcessModifier("setsid", errno);
    const int slave = ioctl(master, TIOCGPTPEER, O_RDWR | O_NOCTTY);
    if (slave < 0 || ioctl(slave, TIOCSCTTY, 0) < 0)
      shell.failChildProcessModifier("terminal", errno);
    for (int target = 0; target <= 2; ++target)
      if (dup2(slave, target) < 0)
        shell.failChildProcessModifier("dup2", errno);
    if (slave > 2)
      ::close(slave);
    if (master > 2)
      ::close(master);
    prctl(PR_SET_PDEATHSIG, SIGHUP);
  });
  shell.start(command, {QStringLiteral("-i")});
  emit stateChanged();
  return running();
}

void Terminal::refresh() {
  if (fd < 0 || session <= 1)
    return;
  const pid_t group = tcgetpgrp(fd);
  bool job = group > 0 && group != session;
  // A shell at the prompt can still have background or suspended jobs.
  // Inspect its children without walking the system-wide process table.
  if (!job) {
    QFile children(QStringLiteral("/proc/%1/task/%1/children").arg(session));
    if (children.open(QIODevice::ReadOnly)) {
      const auto ids = children.readAll().split(' ');
      for (const auto &id : ids) {
        const auto pid = id.toInt();
        if (pid > 1 && getsid(pid) == session) {
          job = true;
          break;
        }
      }
    }
  }
  QString path =
      QFileInfo(QStringLiteral("/proc/%1/cwd").arg(session)).symLinkTarget();
  if (path.isEmpty())
    path = cwd;
  if (hasJob != job || cwd != path) {
    hasJob = job;
    cwd = path;
    emit stateChanged();
  }
}

void Terminal::configure() {
  if (vt)
    vterm_free(vt);
  history.clear();
  back = mouseMode = pointerButton = 0;
  resetSelection();
  alternate = false;
  cursorVisible = true;
  cursorShape = VTERM_PROP_CURSORSHAPE_BLOCK;
  vt = vterm_new(lines, cols);
  vterm_set_utf8(vt, 1);
  screen = vterm_obtain_screen(vt);
  vterm_screen_enable_altscreen(screen, 1);
  vterm_screen_enable_reflow(screen, true);
  static const VTermScreenCallbacks callbacks = [] {
    VTermScreenCallbacks cb{};
    cb.sb_pushline = push;
    cb.sb_popline = pop;
    cb.sb_clear = [](void *u) {
      auto *t = static_cast<Terminal *>(u);
      t->history.clear();
      t->back = 0;
      return 1;
    };
    cb.settermprop = terminalProperty;
    cb.bell = [](void *u) {
      emit static_cast<Terminal *>(u)->bell();
      return 1;
    };
    return cb;
  }();
  vterm_screen_set_callbacks(screen, &callbacks, this);
  vterm_screen_set_damage_merge(screen, VTERM_DAMAGE_SCREEN);
  vterm_output_set_callback(
      vt,
      [](const char *p, size_t n, void *u) {
        static_cast<Terminal *>(u)->enqueue(p, n);
      },
      this);
  vterm_screen_reset(screen, 1);
  emit scrollChanged();
  update();
}

int Terminal::terminalProperty(VTermProp p, VTermValue *value, void *user) {
  auto *t = static_cast<Terminal *>(user);
  switch (p) {
  case VTERM_PROP_CURSORVISIBLE:
    t->cursorVisible = value->boolean;
    break;
  case VTERM_PROP_CURSORSHAPE:
    t->cursorShape = value->number;
    break;
  case VTERM_PROP_MOUSE:
    t->mouseMode = value->number;
    break;
  case VTERM_PROP_ALTSCREEN:
    t->alternate = value->boolean;
    t->back = 0;
    break;
  default:
    break;
  }
  return 1;
}

int Terminal::push(int count, const Cell *data, void *user) {
  auto *t = static_cast<Terminal *>(user);
  if (t->alternate)
    return 1;
  t->history.emplace_back(data, data + count);
  // Bound memory even when changing from a wide window to a narrow one.
  if (t->history.size() > 2000)
    t->history.pop_front();
  if (t->back)
    t->back = std::min(t->back + 1, t->scrollback());
  return 1;
}

int Terminal::pop(int count, Cell *data, void *user) {
  auto *t = static_cast<Terminal *>(user);
  if (t->alternate || t->history.empty())
    return 0;
  const auto &last = t->history.back();
  int n = std::min(count, int(last.size()));
  std::copy_n(last.begin(), n, data);
  for (int k = n; k < count; ++k) {
    data[k] = {};
    data[k].width = 1;
    data[k].fg.type = VTERM_COLOR_DEFAULT_FG;
    data[k].bg.type = VTERM_COLOR_DEFAULT_BG;
  }
  t->history.pop_back();
  t->back = std::min(t->back, t->scrollback());
  return 1;
}
void Terminal::readReady() {
  if (fd < 0)
    return;
  const int before = scrollback(), previous = back;
  // Return to Qt frequently under sustained output so input remains live.
  char bytes[8192];
  for (int i = 0; i < 16; i++) {
    const auto n = ::read(fd, bytes, sizeof(bytes));
    if (n > 0)
      vterm_input_write(vt, bytes, size_t(n));
    else if (n < 0 && errno == EINTR)
      continue;
    else {
      if ((n == 0 || (errno != EAGAIN && errno != EWOULDBLOCK)) && reader)
        reader->setEnabled(false);
      break;
    }
  }
  vterm_screen_flush_damage(screen);
  if (before != scrollback() || previous != back) {
    resetSelection();
    emit scrollChanged();
  }
  update();
}
void Terminal::enqueue(const char *bytes, size_t n) {
  if (fd < 0 || !n)
    return;
  if (size_t(output.size()) + n > 8 * 1024 * 1024) {
    message = tr("Terminal input queue full");
    emit stateChanged();
    return;
  }
  output.append(bytes, qsizetype(n));
  writeReady();
}
void Terminal::writeReady() {
  if (!writer || fd < 0)
    return;
  while (!output.isEmpty()) {
    const auto n = ::write(fd, output.constData(), size_t(output.size()));
    if (n > 0)
      output.remove(0, n);
    else if (n < 0 && errno == EINTR)
      continue;
    else {
      if (errno != EAGAIN && errno != EWOULDBLOCK)
        output.clear();
      break;
    }
  }
  writer->setEnabled(!output.isEmpty());
}

void Terminal::setFont(const QFont &font) {
  if (face == font)
    return;
  face = font;
  resizeGrid();
  emit fontChanged();
  update();
}
void Terminal::geometryChange(const QRectF &g, const QRectF &old) {
  QQuickPaintedItem::geometryChange(g, old);
  if (g.size() != old.size())
    resizeGrid();
}
void Terminal::resizeGrid() {
  if (!vt || width() < 16 || height() < 16)
    return;
  QFontMetrics fm(face);
  cellWidth = std::max(1, fm.horizontalAdvance('M'));
  cellHeight = std::max(1, fm.lineSpacing() + 2);
  ascent = fm.ascent() + 1;
  const int r = std::clamp(int(height()) / cellHeight, 2, 300);
  const int c = std::clamp(int(width()) / cellWidth, 2, 600);
  if (r == lines && c == cols)
    return;
  lines = r;
  cols = c;
  resetSelection();
  vterm_set_size(vt, lines, cols);
  if (fd >= 0) {
    winsize ws{};
    ws.ws_row = lines;
    ws.ws_col = cols;
    ioctl(fd, TIOCSWINSZ, &ws);
  }
  emit gridChanged();
  emit scrollChanged();
  update();
}

Terminal::Cell Terminal::cell(int row, int col) const {
  Cell value{};
  if (row < 0 || col < 0 || col >= cols)
    return value;
  if (row < scrollback()) {
    const auto &line = history[size_t(row)];
    if (col < int(line.size()))
      return line[size_t(col)];
  } else if (row < scrollback() + lines) {
    vterm_screen_get_cell(screen, {row - scrollback(), col}, &value);
    return value;
  }
  value.width = 1;
  value.fg.type = VTERM_COLOR_DEFAULT_FG;
  value.bg.type = VTERM_COLOR_DEFAULT_BG;
  return value;
}

QColor Terminal::color(VTermColor c) const {
  if (VTERM_COLOR_IS_DEFAULT_FG(&c))
    return fg;
  if (VTERM_COLOR_IS_DEFAULT_BG(&c))
    return bg;
  vterm_screen_convert_color_to_rgb(screen, &c);
  return QColor(c.rgb.red, c.rgb.green, c.rgb.blue);
}

void Terminal::paint(QPainter *p) {
  p->fillRect(boundingRect(), bg);
  VTermPos cursor{};
  vterm_state_get_cursorpos(vterm_obtain_state(vt), &cursor);
  const auto start = std::min(anchor, end);
  const auto finish = std::max(anchor, end);
  for (int y = 0; y < lines; y++) {
    int row = scrollback() - back + y;
    for (int x = 0; x < cols; ++x) {
      auto c = cell(row, x);
      if (c.chars[0] == UINT32_MAX)
        continue;
      int index = row * cols + x;
      bool selected = hasSelection() && start <= index && index <= finish;
      bool underCursor =
          !back && cursorVisible && cursor.row == y && cursor.col == x;
      bool block = underCursor && hasActiveFocus() &&
                   cursorShape == VTERM_PROP_CURSORSHAPE_BLOCK;
      QColor ink = color(c.fg), paper = color(c.bg);
      if (c.attrs.reverse)
        std::swap(ink, paper);
      if (selected || block) {
        paper = selected ? highlight.darker(135) : highlight;
        ink = bg;
      }
      QRect rect(x * cellWidth, y * cellHeight,
                 std::max(1, int(c.width)) * cellWidth, cellHeight);
      if (paper != bg)
        p->fillRect(rect, paper);
      if (underCursor && !block) {
        p->setPen(highlight);
        if (!hasActiveFocus())
          p->drawRect(rect.adjusted(0, 0, -1, -1));
        else if (cursorShape == VTERM_PROP_CURSORSHAPE_BAR_LEFT)
          p->fillRect(rect.left(), rect.top(), 2, cellHeight, highlight);
        else
          p->fillRect(rect.left(), rect.bottom() - 1, cellWidth, 2, highlight);
      }
      if (c.attrs.conceal || !c.chars[0] ||
          (c.chars[0] == ' ' && !c.attrs.underline && !c.attrs.strike))
        continue;
      QFont f = face;
      f.setBold(c.attrs.bold);
      f.setItalic(c.attrs.italic);
      f.setUnderline(c.attrs.underline);
      f.setStrikeOut(c.attrs.strike);
      p->setPen(ink);
      p->setFont(f);
      p->drawText(rect.x(), rect.y() + ascent, glyph(c));
    }
  }
  if (!preedit.isEmpty() && !back) {
    p->setPen(highlight);
    p->setFont(face);
    p->drawText(cursor.col * cellWidth, cursor.row * cellHeight + ascent,
                preedit);
  }
}

void Terminal::scroll(int delta) {
  auto target = alternate ? 0
                          : int(std::clamp(qint64(back) + delta, qint64(0),
                                           qint64(scrollback())));
  if (target == back)
    return;
  back = target;
  emit scrollChanged();
  update();
}
void Terminal::clear() {
  history.clear();
  back = 0;
  resetSelection();
  if (!alternate) {
    // Erase the visible screen, retaining the shell's current input line and
    // cursor position. Do not send Ctrl+L to an arbitrary foreground job.
    VTermPos cursor{};
    vterm_state_get_cursorpos(vterm_obtain_state(vt), &cursor);
    if (cursor.row > 0) {
      const QByteArray erase = "\0337\033[" + QByteArray::number(cursor.row) +
                               ";1H\033[2K\033[1J\0338";
      vterm_input_write(vt, erase.constData(), size_t(erase.size()));
      vterm_screen_flush_damage(screen);
    }
  }
  emit scrollChanged();
  update();
}
QString Terminal::range(int first, int last) const {
  QString result;
  for (int q = first; q <= last;) {
    const int row = q / cols;
    QString line;
    while (q <= last && q / cols == row) {
      line += glyph(cell(row, q % cols));
      q++;
    }
    while (line.endsWith(' '))
      line.chop(1);
    result += line;
    if (q <= last)
      result += '\n';
  }
  return result;
}
QString Terminal::text() const {
  const int start = (scrollback() - back) * cols;
  return range(start, start + lines * cols - 1);
}
QString Terminal::selectedText() const {
  return hasSelection() ? range(std::min(anchor, end), std::max(anchor, end))
                        : QString();
}
void Terminal::selectAll() {
  anchor = alternate ? scrollback() * cols : 0;
  end = (scrollback() + lines) * cols - 1;
  emit selectionChanged();
  update();
}
void Terminal::resetSelection() {
  click = -1;
  if (!hasSelection())
    return;
  anchor = end = -1;
  emit selectionChanged();
  update();
}
void Terminal::copy() {
  if (hasSelection())
    QGuiApplication::clipboard()->setText(selectedText());
}
void Terminal::paste() {
  if (!running())
    return;
  auto value = QGuiApplication::clipboard()->text();
  value.replace("\r\n", "\n").replace('\r', '\n');
  // Reject embedded terminal controls and bracketed-paste terminators.
  value.removeIf([](QChar c) {
    return c.category() == QChar::Other_Control && c != '\n' && c != '\t';
  });
  auto bytes = value.toUtf8();
  if (bytes.isEmpty())
    return;
  if (output.size() + bytes.size() > 8 * 1024 * 1024 - 32) {
    message = tr("Paste exceeds 8 MiB");
    emit stateChanged();
    return;
  }
  scroll(-back);
  resetSelection();
  vterm_keyboard_start_paste(vt);
  enqueue(bytes.constData(), size_t(bytes.size()));
  vterm_keyboard_end_paste(vt);
}

bool Terminal::event(QEvent *event) {
  if (event->type() == QEvent::ShortcutOverride) {
    const auto *e = static_cast<QKeyEvent *>(event);
    const QKeySequence pressed(e->keyCombination());
    for (const auto &shortcut : shortcuts)
      if (pressed.matches(QKeySequence(shortcut)) != QKeySequence::NoMatch)
        return QQuickPaintedItem::event(event);
    event->accept();
    return true;
  }
  return QQuickPaintedItem::event(event);
}

void Terminal::keyPressEvent(QKeyEvent *e) {
  const auto mods = e->modifiers();
  const int k = e->key();
  e->accept();
  if (mods == (Qt::ControlModifier | Qt::ShiftModifier)) {
    switch (k) {
    case Qt::Key_C:
      copy();
      return;
    case Qt::Key_V:
      paste();
      return;
    case Qt::Key_A:
      selectAll();
      return;
    case Qt::Key_K:
      clear();
      return;
    }
  }
  if (mods == Qt::ShiftModifier) {
    switch (k) {
    case Qt::Key_Insert:
      paste();
      return;
    case Qt::Key_PageUp:
      scroll(lines - 1);
      return;
    case Qt::Key_PageDown:
      scroll(1 - lines);
      return;
    case Qt::Key_Home:
      scroll(scrollback());
      return;
    case Qt::Key_End:
      scroll(-back);
      return;
    }
  }
  if (!running())
    return;
  auto key = special(k);
  const bool controlCharacter =
      (mods & Qt::ControlModifier) &&
      ((k >= Qt::Key_A && k <= Qt::Key_Z) || k == Qt::Key_Space ||
       (k >= Qt::Key_BracketLeft && k <= Qt::Key_Underscore));
  // Pressing a modifier on its own must not clear a selection. In particular,
  // Ctrl and Shift arrive before the C in a copy chord.
  if (key == VTERM_KEY_NONE && e->text().isEmpty() && !controlCharacter)
    return;
  resetSelection();
  scroll(-back);
  if (key != VTERM_KEY_NONE) {
    vterm_keyboard_key(vt, key, modifiers(mods));
    return;
  }
  if (controlCharacter) {
    if (mods & Qt::AltModifier)
      enqueue("\033", 1);
    const char c = char(k & 0x1f);
    enqueue(&c, 1);
    return;
  }
  // Qt's text already reflects Shift, AltGr, compose keys and keyboard layout.
  for (auto cp : e->text().toUcs4())
    vterm_keyboard_unichar(vt, cp, modifiers(mods & Qt::AltModifier));
}
void Terminal::inputMethodEvent(QInputMethodEvent *e) {
  preedit = e->preeditString();
  for (auto cp : e->commitString().toUcs4())
    vterm_keyboard_unichar(vt, cp, VTERM_MOD_NONE);
  e->accept();
  update();
}
QVariant Terminal::inputMethodQuery(Qt::InputMethodQuery q) const {
  if (q == Qt::ImCursorRectangle) {
    VTermPos c{};
    vterm_state_get_cursorpos(vterm_obtain_state(vt), &c);
    return QRect(c.col * cellWidth, c.row * cellHeight, cellWidth, cellHeight);
  }
  if (q == Qt::ImFont)
    return face;
  return QQuickPaintedItem::inputMethodQuery(q);
}

int Terminal::pointIndex(QPointF p) const {
  return std::clamp(int(p.x()) / cellWidth, 0, cols - 1) +
         (scrollback() - back +
          std::clamp(int(p.y()) / cellHeight, 0, lines - 1)) *
             cols;
}
void Terminal::sendPointer(QPointF p, Qt::KeyboardModifiers mods) {
  auto index = pointIndex(p);
  vterm_mouse_move(vt, index / cols - scrollback() + back, index % cols,
                   modifiers(mods));
}
void Terminal::mousePressEvent(QMouseEvent *e) {
  forceActiveFocus(Qt::MouseFocusReason);
  if (mouseMode && !(e->modifiers() & Qt::ShiftModifier)) {
    pointerButton = e->button() == Qt::LeftButton     ? 1
                    : e->button() == Qt::MiddleButton ? 2
                                                      : 3;
    sendPointer(e->position(), e->modifiers());
    vterm_mouse_button(vt, pointerButton, true, modifiers(e->modifiers()));
    return;
  }
  if (e->button() == Qt::LeftButton) {
    resetSelection();
    click = pointIndex(e->position());
  }
  if (e->button() == Qt::RightButton && hasSelection())
    copy();
}
void Terminal::mouseMoveEvent(QMouseEvent *e) {
  if (pointerButton) {
    sendPointer(e->position(), e->modifiers());
    return;
  }
  if (click < 0)
    return;
  if (e->position().y() < 0)
    scroll(1);
  if (e->position().y() > height())
    scroll(-1);
  anchor = click;
  end = pointIndex(e->position());
  emit selectionChanged();
  update();
}
void Terminal::mouseReleaseEvent(QMouseEvent *e) {
  if (pointerButton) {
    sendPointer(e->position(), e->modifiers());
    vterm_mouse_button(vt, pointerButton, false, modifiers(e->modifiers()));
    pointerButton = 0;
  }
  click = -1;
}
void Terminal::mouseDoubleClickEvent(QMouseEvent *e) {
  if (mouseMode && !(e->modifiers() & Qt::ShiftModifier)) {
    mousePressEvent(e);
    return;
  }
  anchor = end = pointIndex(e->position());
  auto word = [this](int i) {
    return !glyph(cell(i / cols, i % cols)).trimmed().isEmpty();
  };
  while (anchor % cols && word(anchor - 1))
    anchor--;
  while (end % cols < cols - 1 && word(end + 1))
    end++;
  emit selectionChanged();
  update();
}
void Terminal::wheelEvent(QWheelEvent *e) {
  // Match Ds.usePixelDelta. Qt Wayland reports pixels as well as angles
  // for ordinary wheel notches. Never count the same movement twice.
  const bool precise = !e->pixelDelta().isNull() &&
                       (e->phase() != Qt::NoScrollPhase || e->angleDelta().isNull());
  const int pixels = precise ? e->pixelDelta().y() : 0;
  const qreal notches = precise ? 0 : e->angleDelta().y() / 120.0;
  if (e->phase() == Qt::ScrollBegin)
    scrollRemainder = zoomRemainder = appRemainder = 0;
  if ((!pixels && !notches) || !vt)
    return;
  e->accept();
  // A touchpad can deliver a single pixel and both types of delta at once.
  // Retain fractions until we have moved a full row, including momentum.
  auto steps = [](qreal &remainder, qreal delta) {
    if (remainder * delta < 0)
      remainder = 0;
    remainder += delta;
    const int count = int(remainder);
    remainder -= count;
    return count;
  };
  if (e->modifiers() & Qt::ControlModifier) {
    if (int zoom = steps(zoomRemainder, pixels ? pixels / 64.0 : notches))
      emit zoomRequested(zoom);
    return;
  }
  const qreal rows = qreal(pixels) / cellHeight;
  const bool report = mouseMode && !(e->modifiers() & Qt::ShiftModifier);
  if (!report && !alternate) {
    if (int count = steps(scrollRemainder, (pixels ? rows : notches * 5) * wheelSpeed))
      scroll(count);
    return;
  }
  // Interactive terminal programs handle their own wheel speed.
  const int ticks = std::clamp(steps(appRemainder, pixels ? rows : notches), -64, 64);
  if (report && ticks)
    sendPointer(e->position(), e->modifiers());
  for (int i = 0; i < std::abs(ticks); ++i) {
    if (report) {
      int button = ticks > 0 ? 4 : 5;
      vterm_mouse_button(vt, button, true, modifiers(e->modifiers()));
      vterm_mouse_button(vt, button, false, modifiers(e->modifiers()));
    } else {
      vterm_keyboard_key(vt, ticks > 0 ? VTERM_KEY_UP : VTERM_KEY_DOWN,
                         VTERM_MOD_NONE);
    }
  }
}

#include "terminal.hpp.moc"
