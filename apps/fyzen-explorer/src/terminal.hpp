#pragma once
#include <QColor>
#include <QFont>
#include <QProcess>
#include <QQuickPaintedItem>
#include <QSocketNotifier>
#include <QTimer>
#include <deque>
#include <vector>
#include <vterm.h>

// A single terminal session. The shell owns the controlling TTY and libvterm
// owns the screen. Hiding the item neither changes directory nor sends input.
class Terminal : public QQuickPaintedItem {
  Q_OBJECT
  Q_PROPERTY(bool running READ running NOTIFY stateChanged)
  Q_PROPERTY(bool busy READ busy NOTIFY stateChanged)
  Q_PROPERTY(QString directory READ directory NOTIFY stateChanged)
  Q_PROPERTY(QString status READ status NOTIFY stateChanged)
  Q_PROPERTY(int rows READ rows NOTIFY gridChanged)
  Q_PROPERTY(int columns READ columns NOTIFY gridChanged)
  Q_PROPERTY(int scrollback READ scrollback NOTIFY scrollChanged)
  Q_PROPERTY(int offset READ offset NOTIFY scrollChanged)
  Q_PROPERTY(bool hasSelection READ hasSelection NOTIFY selectionChanged)
  Q_PROPERTY(QColor foreground MEMBER fg NOTIFY colorsChanged)
  Q_PROPERTY(QColor background MEMBER bg NOTIFY colorsChanged)
  Q_PROPERTY(QColor accent MEMBER highlight NOTIFY colorsChanged)
  Q_PROPERTY(QFont font READ font WRITE setFont NOTIFY fontChanged)
  Q_PROPERTY(QStringList shortcuts MEMBER shortcuts NOTIFY shortcutsChanged)
  Q_PROPERTY(qreal wheelSpeed MEMBER wheelSpeed NOTIFY wheelSpeedChanged)

public:
  explicit Terminal(QQuickItem *parent = nullptr);
  ~Terminal() override;
  void paint(QPainter *) override;
  bool running() const { return shell.state() != QProcess::NotRunning; }
  bool busy() const { return hasJob; }
  QString directory() const { return cwd; }
  QString status() const { return message; }
  int rows() const { return lines; }
  int columns() const { return cols; }
  int scrollback() const { return int(history.size()); }
  int offset() const { return back; }
  bool hasSelection() const { return anchor >= 0 && end >= 0; }
  QFont font() const { return face; }
  void setFont(const QFont &);
  Q_INVOKABLE bool openAt(const QString &directory);
  Q_INVOKABLE void scroll(int lines);
  Q_INVOKABLE void clear();
  Q_INVOKABLE void copy();
  Q_INVOKABLE void paste();
  Q_INVOKABLE void selectAll();
  Q_INVOKABLE QString text() const;
  Q_INVOKABLE QString selectedText() const;

signals:
  void stateChanged();
  void scrollChanged();
  void selectionChanged();
  void gridChanged();
  void fontChanged();
  void colorsChanged();
  void shortcutsChanged();
  void zoomRequested(int amount);
  void wheelSpeedChanged();
  void bell();

protected:
  void geometryChange(const QRectF &, const QRectF &) override;
  bool event(QEvent *) override;
  void keyPressEvent(QKeyEvent *) override;
  void inputMethodEvent(QInputMethodEvent *) override;
  QVariant inputMethodQuery(Qt::InputMethodQuery) const override;
  void mousePressEvent(QMouseEvent *) override;
  void mouseMoveEvent(QMouseEvent *) override;
  void mouseReleaseEvent(QMouseEvent *) override;
  void mouseDoubleClickEvent(QMouseEvent *) override;
  void wheelEvent(QWheelEvent *) override;

private:
  using Cell = VTermScreenCell;
  using Row = std::vector<Cell>;
  VTerm *vt = nullptr;
  VTermScreen *screen = nullptr;
  QProcess shell;
  QTimer monitor;
  int fd = -1;
  qint64 session = 0;
  QSocketNotifier *reader = nullptr, *writer = nullptr;
  QByteArray output;
  QString cwd, message, preedit;
  bool hasJob = false;
  QStringList shortcuts{"F4", "Ctrl+Shift+F4"};
  int lines = 24, cols = 80, cellWidth = 8, cellHeight = 16, ascent = 12;
  QFont face;
  QColor fg{"#e8f4fc"}, bg{"#081020"}, highlight{"#00e0f0"};
  std::deque<Row> history;
  int back = 0, anchor = -1, end = -1, click = -1;
  qreal wheelSpeed = 1.0;
  qreal scrollRemainder = 0, zoomRemainder = 0, appRemainder = 0;
  bool alternate = false, cursorVisible = true;
  int mouseMode = 0, pointerButton = 0;
  int cursorShape = VTERM_PROP_CURSORSHAPE_BLOCK;

  void configure();
  void resizeGrid();
  void readReady();
  void writeReady();
  void enqueue(const char *, size_t);
  void refresh();
  void closePty();
  void finish(const QString &);
  void signalJobs(int signal);
  void resetSelection();
  int pointIndex(QPointF) const;
  void sendPointer(QPointF, Qt::KeyboardModifiers);
  Cell cell(int row, int col) const;
  QString range(int first, int last) const;
  QColor color(VTermColor) const;
  static int push(int cols, const Cell *, void *);
  static int pop(int cols, Cell *, void *);
  static int terminalProperty(VTermProp, VTermValue *, void *);
};
