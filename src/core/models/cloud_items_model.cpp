#include "models/cloud_items_model.h"
#include "base/text_fold.h"

#include <QDateTime>

#include <algorithm>
#include <utility>

namespace Zalos::Core::Models {

namespace {

const QStringList kTabKeys{QStringLiteral("all"), QStringLiteral("media"), QStringLiteral("video"),
                           QStringLiteral("file"), QStringLiteral("link"), QStringLiteral("voice"),
                           QStringLiteral("map"), QStringLiteral("bank")};

constexpr double kEpochFloorMs = 946684800000.0;

QVector<QVariantMap> toMaps(const QVariantList& list) {
    QVector<QVariantMap> out;
    out.reserve(list.size());
    for (const QVariant& item : list) out.append(item.toMap());
    return out;
}

QString timeTextOf(const QString& timeStr, double ts) {
    if (!timeStr.isEmpty()) return timeStr;
    if (ts <= 0.0 || ts < kEpochFloorMs) return {};
    return QDateTime::fromMSecsSinceEpoch(qint64(ts)).toString(QStringLiteral("dd/MM/yyyy HH:mm"));
}

}

CloudItemsModel::CloudItemsModel(Provider provider, QObject* parent)
    : QAbstractListModel(parent), m_provider(std::move(provider)) {}

int CloudItemsModel::rowCount(const QModelIndex& parent) const {
    return parent.isValid() ? 0 : int(m_view.size());
}

QVariant CloudItemsModel::data(const QModelIndex& index, int role) const {
    if (!index.isValid() || index.row() >= m_view.size()) return {};
    const Item& item = m_source.at(m_view.at(index.row()));
    switch (role) {
    case MsgIdRole: return item.msgId;
    case ItemTypeRole: return item.itemType;
    case TitleRole: return item.title;
    case UrlRole: return item.url;
    case ThumbRole: return item.thumb;
    case IsVideoRole: return item.isVideo;
    case FileSizeRole: return item.fileSize;
    case BinBankRole: return item.binBank;
    case LabelRole: return item.title.isEmpty() ? item.url : item.title;
    case TimeTextRole: return timeTextOf(item.timeStr, item.ts);
    case DayKeyRole: return groupedByDay() ? item.dayKey : QString();
    case PickedRole: return m_selected.contains(item.msgId);
    default: return {};
    }
}

QHash<int, QByteArray> CloudItemsModel::roleNames() const {
    static const QHash<int, QByteArray> kRoles{
        {MsgIdRole, "msgId"},
        {ItemTypeRole, "itemType"},
        {TitleRole, "title"},
        {UrlRole, "url"},
        {ThumbRole, "thumb"},
        {IsVideoRole, "isVideo"},
        {FileSizeRole, "fileSize"},
        {BinBankRole, "binBank"},
        {LabelRole, "label"},
        {TimeTextRole, "timeText"},
        {DayKeyRole, "dayKey"},
        {PickedRole, "picked"}
    };
    return kRoles;
}

void CloudItemsModel::setActiveTab(int tab) {
    const int clamped = std::clamp(tab, 0, int(kTabKeys.size()) - 1);
    if (clamped == m_activeTab) return;
    m_activeTab = clamped;
    refresh();
}

void CloudItemsModel::setSortMode(int mode) {
    if (mode == m_sortMode) return;
    m_sortMode = mode;
    rebuildView();
}

void CloudItemsModel::setSearchText(const QString& text) {
    if (text == m_searchText) return;
    m_searchText = text;
    rebuildView();
}

void CloudItemsModel::refresh() {
    const auto parseMaps = [](const QVector<QVariantMap>& maps) {
        QVector<Item> out;
        out.reserve(maps.size());
        for (const QVariantMap& m : maps) {
            Item item;
            item.msgId = m.value(QStringLiteral("msgId")).toString();
            item.itemType = m.value(QStringLiteral("itemType")).toString();
            item.title = m.value(QStringLiteral("title")).toString();
            item.url = m.value(QStringLiteral("url")).toString();
            item.thumb = m.value(QStringLiteral("thumb")).toString();
            item.timeStr = m.value(QStringLiteral("timeStr")).toString();
            item.dayKey = m.value(QStringLiteral("dayKey")).toString();
            item.foldedTitle = foldForSearch(item.title);
            item.foldedUrl = foldForSearch(item.url);
            item.ts = m.value(QStringLiteral("ts")).toDouble();
            item.fileSize = m.value(QStringLiteral("fileSize")).toDouble();
            item.binBank = m.value(QStringLiteral("binBank")).toInt();
            item.isVideo = m.value(QStringLiteral("isVideo")).toBool();
            out.append(std::move(item));
        }
        return out;
    };

    const QVector<QVariantMap> allMaps = toMaps(m_provider(QStringLiteral("all")));
    QList<int> counts(kTabKeys.size(), 0);
    counts[0] = int(allMaps.size());
    for (const QVariantMap& m : allMaps) {
        const int idx = kTabKeys.indexOf(m.value(QStringLiteral("itemType")).toString());
        if (idx > 0) ++counts[idx];
    }
    m_tabCounts = counts;
    emit countsChanged();

    setSource(parseMaps(m_activeTab == 0 ? allMaps : toMaps(m_provider(kTabKeys.at(m_activeTab)))));

    QStringList kept;
    for (const Item& item : std::as_const(m_source)) {
        if (m_selected.contains(item.msgId)) kept.append(item.msgId);
    }
    m_selected = kept;
    emit selectionChanged();

    rebuildView();
}

void CloudItemsModel::reset() {
    m_activeTab = 0;
    m_sortMode = 0;
    m_searchText.clear();
    m_selected.clear();
    m_menuTargets.clear();
    emit menuChanged();
    refresh();
}

void CloudItemsModel::toggleSelected(const QString& msgId) {
    if (msgId.isEmpty()) return;
    if (m_selected.contains(msgId)) m_selected.removeAll(msgId);
    else m_selected.append(msgId);
    notifySelectionChanged();
}

void CloudItemsModel::prepareMenu(const QString& msgId) {
    m_menuTargets = m_selected.contains(msgId) ? m_selected : QStringList{msgId};
    emit menuChanged();
}

QVariantMap CloudItemsModel::rowAt(int row) const {
    if (row < 0 || row >= m_view.size()) return {};
    const Item& item = m_source.at(m_view.at(row));
    return {
        {QStringLiteral("msgId"), item.msgId},
        {QStringLiteral("itemType"), item.itemType},
        {QStringLiteral("title"), item.title},
        {QStringLiteral("url"), item.url}
    };
}

void CloudItemsModel::clearSelection() {
    if (m_selected.isEmpty()) return;
    m_selected.clear();
    notifySelectionChanged();
}

void CloudItemsModel::dropItems(const QStringList& msgIds) {
    if (msgIds.isEmpty()) return;
    QVector<Item> kept;
    kept.reserve(m_source.size());
    bool removed = false;
    for (const Item& item : std::as_const(m_source)) {
        if (!msgIds.contains(item.msgId)) {
            kept.append(item);
            continue;
        }
        removed = true;
        m_tabCounts[0] = std::max(0, m_tabCounts.at(0) - 1);
        const int idx = kTabKeys.indexOf(item.itemType);
        if (idx > 0) m_tabCounts[idx] = std::max(0, m_tabCounts.at(idx) - 1);
    }
    const qsizetype selectedBefore = m_selected.size();
    const qsizetype menuBefore = m_menuTargets.size();
    for (const QString& id : msgIds) {
        m_selected.removeAll(id);
        m_menuTargets.removeAll(id);
    }
    if (m_menuTargets.size() != menuBefore) emit menuChanged();
    if (!removed) {
        if (m_selected.size() != selectedBefore) notifySelectionChanged();
        return;
    }
    emit countsChanged();
    setSource(std::move(kept));
    if (m_selected.size() != selectedBefore) emit selectionChanged();
    rebuildView();
}

void CloudItemsModel::setSource(QVector<Item> source) {
    m_source = std::move(source);
    m_titleRank.clear();
}

const QVector<int>& CloudItemsModel::titleRanks() {
    if (m_titleRank.size() == m_source.size()) return m_titleRank;
    QVector<int> order(m_source.size());
    for (int i = 0; i < order.size(); ++i) order[i] = i;
    const QVector<Item>& source = m_source;
    std::stable_sort(order.begin(), order.end(),
                     [&source](int a, int b) { return QString::localeAwareCompare(source.at(a).title, source.at(b).title) < 0; });
    m_titleRank.resize(m_source.size());
    for (int pos = 0; pos < order.size(); ++pos) m_titleRank[order.at(pos)] = pos;
    return m_titleRank;
}

void CloudItemsModel::rebuildView() {
    const QString needle = foldForSearch(m_searchText.trimmed());
    QVector<int> next;
    next.reserve(m_source.size());
    for (int i = 0; i < m_source.size(); ++i) {
        const Item& item = m_source.at(i);
        if (!needle.isEmpty() && !item.foldedTitle.contains(needle) && !item.foldedUrl.contains(needle)) continue;
        next.append(i);
    }

    const QVector<Item>& source = m_source;
    switch (m_sortMode) {
    case 0:
        std::stable_sort(next.begin(), next.end(), [&source](int a, int b) { return source.at(a).ts > source.at(b).ts; });
        break;
    case 1:
        std::stable_sort(next.begin(), next.end(), [&source](int a, int b) { return source.at(a).ts < source.at(b).ts; });
        break;
    case 2: {
        const QVector<int>& rank = titleRanks();
        std::sort(next.begin(), next.end(), [&rank](int a, int b) { return rank.at(a) < rank.at(b); });
        break;
    }
    case 4:
        std::stable_sort(next.begin(), next.end(),
                         [&source](int a, int b) { return source.at(a).fileSize < source.at(b).fileSize; });
        break;
    default:
        std::stable_sort(next.begin(), next.end(),
                         [&source](int a, int b) { return source.at(a).fileSize > source.at(b).fileSize; });
        break;
    }

    beginResetModel();
    m_view = std::move(next);
    endResetModel();
    emit viewChanged();
}

void CloudItemsModel::notifySelectionChanged() {
    if (rowCount() > 0) emit dataChanged(index(0), index(rowCount() - 1), {PickedRole});
    emit selectionChanged();
}

}
