#pragma once
#include <QAbstractListModel>
#include <QSet>
#include <QVariantMap>

// Each open pane owns one model. Keep surviving rows alive across inotify
// refreshes so Qt can preserve scroll position, editors and transitions.
class FileModel : public QAbstractListModel {
  Q_OBJECT
  Q_PROPERTY(int count READ count NOTIFY countChanged)
  QList<QVariantMap> rows;
  QSet<QString> selected;
  QHash<int, QByteArray> roles;
  static QString path(const QVariantMap &row) {
    return row.value("caminho").toString();
  }

public:
  FileModel() {
    const auto names =
        QByteArray("nome caminho url ehPasta ehLink alvoLink oculto tamanho "
                   "tamanhoTexto modificado modificadoTexto mime tipo grupo "
                   "icone iconeUrl miniatura filhos filhosLimite codigo "
                   "permissoes legivel gravavel selecionado pastaPai local "
                   "origem apagadoEm subpastas subpastasTotal arquivosTotal "
                   "subpastasEstado tags avaliacao comentario secao")
            .split(' ');
    for (const auto &name : names)
      roles.insert(Qt::UserRole + 1 + roles.size(), name);
  }
  QHash<int, QByteArray> roleNames() const override { return roles; }
  int count() const { return rows.size(); }
  int rowCount(const QModelIndex &p = {}) const override {
    return p.isValid() ? 0 : count();
  }
  QVariant data(const QModelIndex &idx, int role) const override {
    if (!idx.isValid() || idx.row() >= count())
      return {};
    const auto &row = rows.at(idx.row());
    if (role == Qt::DisplayRole)
      return row.value("nome");
    auto name = roles.value(role);
    if (name == "selecionado")
      return selected.contains(path(row));
    return row.value(QString::fromLatin1(name));
  }
  Q_INVOKABLE void append(const QVariantList &items) {
    if (items.isEmpty())
      return;
    beginInsertRows({}, count(), count() + items.size() - 1);
    for (const auto &row : items)
      rows.append(row.toMap());
    endInsertRows();
    emit countChanged();
  }
  Q_INVOKABLE void reset(const QVariantList &items) {
    auto replace = [&] {
      beginResetModel();
      rows.clear();
      for (const auto &v : items)
        rows.append(v.toMap());
      endResetModel();
      emit countChanged();
    };
    // Large insertions before the viewport can cause GridView to construct
    // every intervening delegate. Reset those projections as one change;
    // preserve incremental notifications for small edits and file watches.
    constexpr int maxDelta = 128;
    if (rows.isEmpty() || items.isEmpty() ||
        std::abs(rows.size() - items.size()) > maxDelta)
      return replace();
    QHash<QString, int> positions;
    for (int i = 0; i < items.size(); ++i)
      positions.insert(path(items.at(i).toMap()), i);
    int last = -1, retained = 0;
    QList<bool> keep;
    for (const auto &row : std::as_const(rows)) {
      int pos = positions.value(path(row), -1);
      keep.append(pos > last);
      retained += pos > last;
      last = std::max(last, pos);
    }
    if (rows.size() + items.size() - 2 * retained > maxDelta)
      return replace();
    for (int i = count() - 1; i >= 0;) {
      if (keep.at(i)) {
        --i;
        continue;
      }
      int end = i;
      while (i >= 0 && !keep.at(i))
        --i;
      beginRemoveRows({}, i + 1, end);
      rows.remove(i + 1, end - i);
      endRemoveRows();
    }
    // Section toggles change thousands of rows in place. Notify the view
    // once after the edits, so it only evaluates visible delegates once.
    int firstChanged = -1, lastChanged = -1;
    for (int i = 0; i < items.size();) {
      auto next = items.at(i).toMap();
      if (i < count() && path(rows.at(i)) == path(next)) {
        if (rows.at(i) != next) {
          rows[i] = next;
          if (firstChanged < 0)
            firstChanged = i;
          lastChanged = i;
        }
        ++i;
        continue;
      }
      int end = i < count() ? positions.value(path(rows.at(i))) : items.size();
      if (end <= i)
        end = i + 1;
      beginInsertRows({}, i, end - 1);
      rows.insert(i, end - i, QVariantMap{});
      while (i < end) {
        rows[i] = items.at(i).toMap();
        ++i;
      }
      endInsertRows();
    }
    if (firstChanged >= 0)
      emit dataChanged(index(firstChanged), index(lastChanged));
    emit countChanged();
  }
  Q_INVOKABLE void update(int i, const QString &field, const QVariant &value) {
    if (i < 0 || i >= count())
      return;
    rows[i].insert(field, value);
    emit dataChanged(index(i), index(i), {roles.key(field.toUtf8())});
  }
  Q_INVOKABLE void select(const QStringList &paths) {
    QSet<QString> old = std::move(selected);
    selected = QSet<QString>(paths.begin(), paths.end());
    const int role = roles.key("selecionado");
    int first = -1;
    for (int i = 0; i < count(); ++i) {
      const auto p = path(rows.at(i));
      if (old.contains(p) != selected.contains(p)) {
        if (first < 0)
          first = i;
      } else if (first >= 0) {
        emit dataChanged(index(first), index(i - 1), {role});
        first = -1;
      }
    }
    if (first >= 0)
      emit dataChanged(index(first), index(count() - 1), {role});
  }
signals:
  void countChanged();
};
#include "model.hpp.moc"
