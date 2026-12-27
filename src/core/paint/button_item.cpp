#include "button_item.h"

#include "platform/input_activity.h"
#include "scene_paint.h"
#include "platform/theme_manager.h"

#include <QSGNode>

namespace Zalos::Core::Paint {

using Platform::ThemeManager;
using Platform::InputActivity;

namespace {

constexpr int kIconButtonSide = 32;
constexpr int kTouchSide = 44;
constexpr int kPressMs = 100;
constexpr int kGrowMs = 120;
constexpr int kTintMs = 120;
constexpr int kButtonHeight = 34;
constexpr int kButtonMinWidth = 72;
constexpr int kButtonPadding = 24;
constexpr int kButtonIcon = 16;
constexpr int kButtonSpacing = 6;
constexpr int kButtonRadius = 6;
constexpr int kChipHeight = 28;
constexpr int kChipPadding = 20;

}

IconButtonItem::IconButtonItem(QQuickItem* parent) : PressableItem(parent) {
    setActiveFocusOnTab(true);
}

QColor IconButtonItem::iconColor() const {
    if (m_iconColor.isValid() || !ThemeManager::s_instance) return m_iconColor;
    return ThemeManager::s_instance->textColor();
}

QColor IconButtonItem::color() const {
    if (m_hoverColor.isValid()) {
        QColor idle = m_color;
        if (!idle.isValid()) {
            idle = m_hoverColor;
            idle.setAlpha(0);
        }
        return ScenePaint::blend(idle, m_hoverColor, (pressed() ? 1.0 : hoverProgress()) * (1.0 - m_muting.value()));
    }
    const auto* theme = ThemeManager::s_instance;
    if (m_color.isValid() || !theme) return m_color;
    if (m_pressTint && pressed()) return theme->selectedColor();
    if (m_highlighted) return theme->hoverColor();
    return ScenePaint::blend(theme->hoverClearColor(), theme->hoverColor(), hoverProgress());
}

void IconButtonItem::setFadeDuration(int duration) {
    if (m_fadeDuration == duration) return;
    m_fadeDuration = duration;
    setHoverFade(duration);
    emit fadeDurationChanged();
}

void IconButtonItem::setHoverMuted(bool muted) {
    if (m_hoverMuted == muted) return;
    m_hoverMuted = muted;
    run(m_muting, muted ? 1.0 : 0.0, m_fadeDuration);
    update();
    emit hoverMutedChanged();
}

qreal IconButtonItem::touchMargin() const {
    if (!InputActivity::s_instance || !InputActivity::s_instance->touchActive()) return 0.0;
    return qMax(0.0, ScenePaint::dp(kTouchSide) - width()) / 2.0;
}

void IconButtonItem::measure() {
    const int side = ScenePaint::dp(kIconButtonSide);
    setImplicitSize(side, side);
}

void IconButtonItem::stateChanged() {
    run(m_scale, pressed() ? m_pressedScale : (hovered() ? m_hoverScale : 1.0), m_hoverScale > 1.0 ? kGrowMs : kPressMs);
    setScale(m_scale.value());
    if (m_hoverColor.isValid() || (!m_color.isValid() && !m_highlighted && !(m_pressTint && pressed()))) update();
    else repaintBack();
}

void IconButtonItem::frame() {
    setScale(m_scale.value());
    if (PressableItem::animating() || m_fadeDuration > 0) update();
}

qreal IconButtonItem::overlayOpacity() const {
    if (m_hoverColor.isValid()) return (pressed() ? 1.0 : hoverProgress()) * (1.0 - m_muting.value());
    const auto* theme = ThemeManager::s_instance;
    if (!m_color.isValid() && theme && !(m_pressTint && pressed()) && !m_highlighted) return hoverProgress();
    return 0.0;
}

void IconButtonItem::paintBack(QSGNode* parent, qreal dpr) const {
    const auto* theme = ThemeManager::s_instance;
    const bool focused = hasActiveFocus();
    const QColor border = focused && theme ? theme->accentColor() : m_borderColor;
    const qreal borderWidth = focused ? 2.0 : m_borderWidth;
    const qreal r = radius();

    QColor idle;
    QColor overlay;
    if (m_hoverColor.isValid()) {
        idle = m_color;
        overlay = m_hoverColor;
    } else if (!m_color.isValid() && theme) {
        if (m_pressTint && pressed()) idle = theme->selectedColor();
        else if (m_highlighted) idle = theme->hoverColor();
        else {
            idle = theme->hoverClearColor();
            overlay = theme->hoverColor();
        }
    } else {
        idle = m_color;
    }

    if (idle.isValid() && idle.alpha() > 0) {
        ScenePaint::addBox(parent, window(), boundingRect(), {.fill = idle, .radius = r}, dpr);
    }
    if (overlay.isValid() && overlay.alpha() > 0) {
        auto* fade = new QSGOpacityNode;
        fade->setOpacity(overlayOpacity());
        ScenePaint::addBox(fade, window(), boundingRect(), {.fill = overlay, .radius = r}, dpr);
        parent->appendChildNode(fade);
    }
    if (borderWidth > 0.0 && border.alpha() > 0) {
        ScenePaint::addBox(parent, window(), boundingRect(),
                           {.fill = Qt::transparent, .radius = r, .border = border, .borderWidth = borderWidth}, dpr);
    }
}

void IconButtonItem::patchBack(QSGNode* back) const {
    for (QSGNode* child = back->firstChild(); child; child = child->nextSibling()) {
        if (child->type() == QSGNode::OpacityNodeType) {
            static_cast<QSGOpacityNode*>(child)->setOpacity(overlayOpacity());
            return;
        }
    }
}

void IconButtonItem::paintFront(QSGNode* parent, qreal dpr) const {
    const int side = ScenePaint::dp(m_iconSize);
    const QSizeF size(side, side);
    ScenePaint::addIcon(parent, window(), m_iconName, iconColor(), QRectF(ScenePaint::centered(boundingRect(), size), size), dpr, m_iconFilled);
}

ButtonItem::ButtonItem(QQuickItem* parent) : PressableItem(parent) {
    setActiveFocusOnTab(true);
    setFocusOnPress(true);
}

void ButtonItem::setVariant(const QString& variant) {
    const bool wasChip = isChip();
    if (!assign(m_variant, variant, &ButtonItem::variantChanged) || wasChip == isChip()) return;
    setActiveFocusOnTab(wasChip);
    setFocusOnPress(wasChip);
}

QFont ButtonItem::labelFont() const {
    if (isChip()) return ScenePaint::uiFont(ScenePaint::fontPx(12, 9), m_active ? QFont::DemiBold : QFont::Normal);
    return ScenePaint::uiFont(ScenePaint::fontPx(13, 10));
}

ButtonItem::Colors ButtonItem::colors() const {
    const auto* theme = ThemeManager::s_instance;
    if (!theme) return {};
    const bool danger = m_variant == QLatin1String("danger");
    const bool secondary = m_variant == QLatin1String("secondary");
    Colors colors;
    if (m_variant == QLatin1String("tonal")) {
        colors = {theme->tonalButtonFillColor(), theme->tonalButtonHoverColor(), theme->tonalButtonTextColor(),
                  m_active ? theme->accentColor() : QColor(Qt::transparent)};
    } else if (isChip()) {
        const bool flat = m_variant == QLatin1String("chipFlat");
        const bool accentText = m_active || m_variant == QLatin1String("chipAccent");
        colors.fill = m_active ? theme->accentTonalColor() : flat ? theme->hoverColor() : theme->inputFillColor();
        colors.hover = m_active || flat ? colors.fill : theme->inputFillHoverColor();
        colors.text = accentText ? theme->accentTonalTextColor() : theme->textColor();
        colors.border = Qt::transparent;
    } else if (danger) {
        colors = {theme->badgeColor(), theme->dangerHoverColor(), Qt::white, Qt::transparent};
    } else if (m_variant == QLatin1String("accent")) {
        colors = {theme->accentColor(), theme->accentHoverColor(), Qt::white, Qt::transparent};
    } else if (m_variant == QLatin1String("primary")) {
        colors = {theme->buttonFillColor(), theme->buttonHoverColor(), theme->buttonTextColor(), Qt::transparent};
    } else {
        colors = {secondary ? theme->secondaryButtonFillColor() : theme->buttonFillColor(),
                  secondary ? theme->secondaryButtonHoverColor() : theme->buttonHoverColor(), theme->secondaryButtonTextColor(),
                  secondary ? theme->secondaryButtonBorderColor() : QColor(Qt::transparent)};
    }
    if (!isEnabled() && theme->hasSystemButtonColor() && !danger) {
        colors.fill = theme->disabledButtonFillColor();
        colors.hover = colors.fill;
        colors.text = theme->disabledButtonTextColor();
    }
    return colors;
}

void ButtonItem::measure() {
    qreal content = ScenePaint::TextLine(m_text, labelFont()).width();
    if (!m_iconName.isEmpty()) content += ScenePaint::dp(kButtonIcon) + ScenePaint::dp(kButtonSpacing);
    if (isChip()) {
        setImplicitSize(content + ScenePaint::dp(kChipPadding), ScenePaint::dp(kChipHeight));
        return;
    }
    setImplicitSize(qMax<qreal>(ScenePaint::dp(kButtonMinWidth), content + ScenePaint::dp(kButtonPadding)), ScenePaint::dp(kButtonHeight));
}

void ButtonItem::stateChanged() {
    run(m_tint, hovered() || pressed() ? 1.0 : 0.0, isChip() ? 0 : kTintMs);
    update();
}

void ButtonItem::frame() {
    update();
}

void ButtonItem::paintBack(QSGNode* parent, qreal dpr) const {
    const Colors look = colors();
    const qreal radius = isChip() ? height() / 2.0 : qreal(ScenePaint::dp(kButtonRadius));
    const qreal borderWidth = look.border.alpha() > 0 ? 1.0 : 0.0;
    ScenePaint::addBox(parent, window(), boundingRect(), {.fill = look.fill, .radius = radius}, dpr);
    if (look.hover != look.fill) {
        auto* fade = new QSGOpacityNode;
        fade->setOpacity(m_tint.value());
        ScenePaint::addBox(fade, window(), boundingRect(), {.fill = look.hover, .radius = radius}, dpr);
        parent->appendChildNode(fade);
    }
    if (borderWidth > 0.0) {
        ScenePaint::addBox(parent, window(), boundingRect(),
                           {.fill = Qt::transparent, .radius = radius, .border = look.border, .borderWidth = borderWidth}, dpr);
    }
}

void ButtonItem::patchBack(QSGNode* back) const {
    for (QSGNode* child = back->firstChild(); child; child = child->nextSibling()) {
        if (child->type() == QSGNode::OpacityNodeType) {
            static_cast<QSGOpacityNode*>(child)->setOpacity(m_tint.value());
            return;
        }
    }
}

void ButtonItem::paintFront(QSGNode* parent, qreal dpr) const {
    const QColor ink = colors().text;
    const qreal side = m_iconName.isEmpty() ? 0.0 : ScenePaint::dp(kButtonIcon);
    const qreal lead = m_iconName.isEmpty() ? 0.0 : side + ScenePaint::dp(kButtonSpacing);
    const ScenePaint::TextLine line(m_text, labelFont(), qMax(0.0, width() - lead));
    const QSizeF size(lead + line.width(), qMax(side, line.height()));
    const QRectF row(ScenePaint::centered(boundingRect(), size), size);
    if (side > 0.0) {
        const QRectF slot(row.x(), row.y(), side, row.height());
        ScenePaint::addIcon(parent, window(), m_iconName, ink, QRectF(ScenePaint::centered(slot, QSizeF(side, side)), QSizeF(side, side)), dpr);
    }
    if (m_text.isEmpty()) return;
    const QRectF slot(row.x() + lead, row.y(), line.width(), row.height());
    ScenePaint::addText(parent, window(), line, ScenePaint::centered(slot, QSizeF(line.width(), line.height())), ink);
}

}
